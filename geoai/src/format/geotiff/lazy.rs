// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! GeoTIFF images too large to decode whole, decoded a chunk at a time where
//! they are sampled.
//!
//! A [`LazyRaster`] decodes each chunk of its image, a tile or a strip, when a
//! sample first falls in it.  Decoded chunks are kept in a [`Cache`] that all
//! lazy rasters share, which drops the chunks used least recently first.  It
//! holds the rows of chunks that the threads of a computation are sampling,
//! two for each thread and open raster, but no more than half the memory
//! budget.  A larger cache would only help a computation that samples the
//! same chunks again much later, such as a second pass over the file, and
//! decoding them again takes little time beside sampling them: a reduced
//! view decodes a whole national file in about a second.  Each thread also
//! remembers the last few chunks it
//! sampled, so that most samples, which fall in the chunk of the sample
//! before, take no lock.

#[cfg(test)]
mod tests;

use std::{
    any::Any,
    cell::RefCell,
    collections::HashMap,
    fs::File,
    mem,
    str::FromStr,
    sync::{
        Arc, LazyLock, Mutex, MutexGuard, OnceLock, PoisonError,
        atomic::{AtomicU64, Ordering},
    },
};

use anyhow::{Context, Result, bail, ensure};
use itertools::Itertools;
use num_traits::FromPrimitive;
use tiff::{
    decoder::{ChunkType, DecodingResult},
    tags::Tag,
};

use super::read::{self, TiffDecoder, UNSUPPORTED, limits_for, nodata_value};
use crate::{
    geo::{Crs, Grid, Layer},
    memory::Budget,
    storage::Location,
};

/// Cache of the chunks of every lazy raster.
static CACHE: LazyLock<Cache> = LazyLock::new(|| Cache::new(0));

/// Identifier of the next lazy raster, which tells its chunks from those of
/// others.
static NEXT_ID: AtomicU64 = AtomicU64::new(0);

/// Chunks that each thread remembers, at most: enough for a row of a grid to
/// cross a row of tiles of a few rasters without taking the cache's lock.
const MEMO_SLOTS: usize = 16;

thread_local! {
    /// Chunks that this thread sampled last.
    static MEMO: RefCell<Memo> = const { RefCell::new(Memo::new()) };
}

/// Layer of the first image of the GeoTIFF at `location`, open as `file` and
/// `decoder`, whose `grid` and `nodata` text the decoder has read, decoded a
/// chunk at a time.  Decoders for other threads read `file`, so the layer
/// goes on reading it should `location` come to name another file.
/// The cache of decoded chunks holds at most half of `budget` from now on,
/// and each chunk must fit in the budget.
pub(super) fn open(
    location: &Location,
    file: Arc<File>,
    decoder: TiffDecoder,
    grid: Grid,
    nodata: Option<&str>,
    budget: &Budget,
) -> Result<Arc<dyn Layer>> {
    CACHE.set_limit(budget.bytes / 2);
    open_in(location, file, decoder, grid, nodata, budget, &CACHE)
}

/// Lazy raster of whichever sample type the image holds, keeping its chunks
/// in `cache`.
fn open_in(
    location: &Location,
    file: Arc<File>,
    mut decoder: TiffDecoder,
    grid: Grid,
    nodata: Option<&str>,
    budget: &Budget,
    cache: &'static Cache,
) -> Result<Arc<dyn Layer>> {
    // SampleFormat holds one value per sample, all of them the same here
    let format = decoder
        .find_tag_unsigned_vec::<u16>(Tag::SampleFormat)?
        .and_then(|formats| formats.first().copied())
        .unwrap_or(1);
    let bits = read::sample_bits(&mut decoder)?;
    macro_rules! open {
        ($type:ty) => {
            Arc::new(LazyRaster::<$type>::new(
                location, file, decoder, grid, nodata, budget, cache,
            )?)
        };
    }
    Ok(match (format, bits) {
        (1, 8) => open!(u8),
        (2, 8) => open!(i8),
        (1, 16) => open!(u16),
        (2, 16) => open!(i16),
        (1, 32) => open!(u32),
        (2, 32) => open!(i32),
        (3, 32) => open!(f32),
        (3, 64) => open!(f64),
        (1 | 2, 64) | (3, 16) => bail!("{UNSUPPORTED}"),
        _ => bail!("{bits}-bit samples of SampleFormat {format} are not supported"),
    })
}

/// Single-band raster of a GeoTIFF file, decoded a chunk at a time where it
/// is sampled.  It samples exactly as the [`Raster`](crate::raster::Raster)
/// of the decoded image would.
struct LazyRaster<T> {
    id: u64,
    location: Location,
    grid: Grid,
    nodata: Option<T>,
    layout: Layout,
    /// The file, which decoders that the pool lacks are opened on.
    file: Arc<File>,
    /// Bytes of a whole decoded chunk.
    chunk_bytes: usize,
    /// Bytes of the chunks that a sweep over the raster reuses, for which
    /// the cache makes room.
    sweep_bytes: u64,
    /// Bytes of the chunks that each thread may remember beyond the one it
    /// is sampling, which the cache may have dropped: together an eighth of
    /// the budget.
    memo_bytes: u64,
    /// Decoders not in use, since a decoder serves one thread at a time.
    decoders: Mutex<Vec<TiffDecoder>>,
    cache: &'static Cache,
    /// Error of the first chunk that could not be decoded, whose samples are
    /// then missing, for [`Layer::check`] to report.
    failure: OnceLock<String>,
}

impl<T: LazySample> LazyRaster<T> {
    fn new(
        location: &Location,
        file: Arc<File>,
        mut decoder: TiffDecoder,
        grid: Grid,
        nodata: Option<&str>,
        budget: &Budget,
        cache: &'static Cache,
    ) -> Result<Self> {
        let nodata = nodata.map(nodata_value::<T>).transpose()?.flatten();
        let layout = Layout::of(&mut decoder)?;
        let chunk_bytes = usize::try_from(layout.chunk_pixels())? * mem::size_of::<T>();
        let what = format!("a {} of the decoded image", layout.kind());
        budget.ensure_fits(chunk_bytes as u64, &what)?;
        let threads = rayon::current_num_threads() as u64;
        // Threads sample rows of a grid far apart, each its own row of
        // chunks, and room for as many again keeps them while the next rows
        // are decoded
        let sweep_bytes = 2 * threads * u64::from(layout.across) * chunk_bytes as u64;
        cache.grow(sweep_bytes);
        Ok(Self {
            id: NEXT_ID.fetch_add(1, Ordering::Relaxed),
            location: location.clone(),
            grid,
            nodata,
            layout,
            file,
            chunk_bytes,
            sweep_bytes,
            memo_bytes: budget.bytes / 8 / threads,
            decoders: Mutex::new(vec![decoder.with_limits(limits_for(chunk_bytes))]),
            cache,
            failure: OnceLock::new(),
        })
    }

    /// Samples of chunk `index`, from the cache, or else decoded and cached.
    /// A chunk that cannot be decoded has no samples, and its error is kept
    /// for [`Layer::check`].
    fn chunk(&self, index: u32) -> Decoded {
        self.cache.get((self.id, index), || {
            let samples = self.decode(index).unwrap_or_else(|error| {
                self.failure.get_or_init(|| {
                    // Without the causes that only repeat the end of the one
                    // before, as those of the tiff crate do
                    let causes = error
                        .chain()
                        .map(ToString::to_string)
                        .dedup_by(|previous, cause| previous.ends_with(cause.as_str()))
                        .join(": ");
                    format!("cannot read {}: {causes}", self.location)
                });
                Vec::new()
            });
            let bytes = (samples.len() * mem::size_of::<T>()) as u64;
            (Arc::new(samples), bytes)
        })
    }

    /// Decode chunk `index` with a decoder that no other thread is using.
    fn decode(&self, index: u32) -> Result<Vec<T>> {
        let idle = lock(&self.decoders).pop();
        let mut decoder = match idle {
            Some(decoder) => decoder,
            None => read::open(&self.file)?.with_limits(limits_for(self.chunk_bytes)),
        };
        let kind = self.layout.kind();
        let result = decoder
            .read_chunk(index)
            .with_context(|| format!("cannot decode {kind} {index}"))?;
        // A decoder that failed is dropped, in case it was left in a bad state
        lock(&self.decoders).push(decoder);
        let samples = T::from_result(result)
            .with_context(|| format!("{kind} {index} holds samples of another type"))?;
        let (width, height) = self.layout.data_size(index);
        let expected = width as usize * height as usize;
        ensure!(
            samples.len() == expected,
            "{kind} {index} holds {} samples instead of {expected}",
            samples.len()
        );
        Ok(samples)
    }
}

impl<T: LazySample> Layer for LazyRaster<T> {
    fn sample(&self, x: f64, y: f64) -> Option<f64> {
        let (column, row) = self.grid.cell_of(x, y)?;
        let (index, offset) = self.layout.locate(column, row);
        let key = (self.id, index);
        let samples_of = |chunk: &Decoded| {
            chunk
                .downcast_ref::<Vec<T>>()
                .expect("the chunks of a raster hold its sample type")
                .get(offset)
                .copied()
        };
        // A chunk that cannot be decoded has no samples
        let value = MEMO.with_borrow_mut(|memo| {
            if let Some(chunk) = memo.get(key) {
                return samples_of(chunk);
            }
            let chunk = self.chunk(index);
            let value = samples_of(&chunk);
            memo.insert(key, chunk, self.chunk_bytes as u64, self.memo_bytes);
            value
        })?;
        // As Raster::get decides
        let number: f64 = value.into();
        (self.nodata != Some(value) && number.is_finite()).then_some(number)
    }

    fn crs(&self) -> Option<Crs> {
        self.grid.crs()
    }

    fn check(&self) -> Result<()> {
        match self.failure.get() {
            Some(failure) => bail!("{failure}"),
            None => Ok(()),
        }
    }
}

/// The chunks of a dropped raster leave the cache, and so does the room made
/// for them.  The few that threads remember are dropped as they sample
/// others.
impl<T> Drop for LazyRaster<T> {
    fn drop(&mut self) {
        self.cache.forget(self.id, self.sweep_bytes);
    }
}

/// How an image is cut into chunks, tiles or strips.  The decoder returns
/// the chunks on the right and bottom edges without the padding beyond the
/// image.
#[derive(Clone, Copy, Debug)]
struct Layout {
    width: u32,
    height: u32,
    /// Pixels across and down a whole chunk; a strip is as wide as the image.
    chunk_width: u32,
    chunk_height: u32,
    /// Chunks in each row of chunks.
    across: u32,
    tiled: bool,
}

impl Layout {
    fn of(decoder: &mut TiffDecoder) -> Result<Self> {
        let (width, height) = decoder.dimensions()?;
        let (chunk_width, chunk_height) = decoder.chunk_dimensions();
        ensure!(
            chunk_width > 0 && chunk_height > 0,
            "expected chunks of at least one pixel, found {chunk_width} x {chunk_height}"
        );
        Ok(Self {
            width,
            height,
            chunk_width,
            // A strip may claim more rows than the image has
            chunk_height: chunk_height.min(height.max(1)),
            across: width.div_ceil(chunk_width),
            tiled: matches!(decoder.get_chunk_type(), ChunkType::Tile),
        })
    }

    /// Kind of chunk, for messages.
    fn kind(&self) -> &'static str {
        if self.tiled { "tile" } else { "strip" }
    }

    /// Pixels in a whole chunk.
    fn chunk_pixels(&self) -> u64 {
        u64::from(self.chunk_width) * u64::from(self.chunk_height)
    }

    /// Index of the chunk holding the pixel at `column` and `row`, and the
    /// offset of the pixel in the decoded chunk.
    fn locate(&self, column: u32, row: u32) -> (u32, usize) {
        let (across, down) = (column / self.chunk_width, row / self.chunk_height);
        let (x, y) = (column % self.chunk_width, row % self.chunk_height);
        let width = self.chunk_width.min(self.width - across * self.chunk_width);
        (
            down * self.across + across,
            y as usize * width as usize + x as usize,
        )
    }

    /// Pixels across and down chunk `index`, without padding.
    fn data_size(&self, index: u32) -> (u32, u32) {
        let (across, down) = (index % self.across, index / self.across);
        (
            self.chunk_width
                .min(self.width.saturating_sub(across * self.chunk_width)),
            self.chunk_height
                .min(self.height.saturating_sub(down * self.chunk_height)),
        )
    }
}

/// Sample type of a lazy raster.
trait LazySample:
    Copy + PartialEq + FromStr + FromPrimitive + Into<f64> + Send + Sync + 'static
{
    /// Samples of `result`, if it holds this type.
    fn from_result(result: DecodingResult) -> Option<Vec<Self>>;
}

macro_rules! lazy_samples {
    ($($type:ty => $variant:ident),* $(,)?) => {$(
        impl LazySample for $type {
            fn from_result(result: DecodingResult) -> Option<Vec<Self>> {
                match result {
                    DecodingResult::$variant(samples) => Some(samples),
                    _ => None,
                }
            }
        }
    )*};
}

lazy_samples!(
    u8 => U8,
    i8 => I8,
    u16 => U16,
    i16 => I16,
    u32 => U32,
    i32 => I32,
    f32 => F32,
    f64 => F64,
);

/// Chunk of a lazy raster: the identifier of the raster and the index of the
/// chunk.
type Key = (u64, u32);

/// Decoded chunk, a `Vec` of the raster's sample type.
type Decoded = Arc<dyn Any + Send + Sync>;

/// Chunks that a thread sampled last, with their bytes, most recent first.
struct Memo {
    slots: [Option<(Key, Decoded, u64)>; MEMO_SLOTS],
}

impl Memo {
    const fn new() -> Self {
        Self {
            slots: [const { None }; MEMO_SLOTS],
        }
    }

    /// Chunk `key`, if remembered, which becomes the most recent.
    fn get(&mut self, key: Key) -> Option<&Decoded> {
        let position = self
            .slots
            .iter()
            .position(|slot| slot.as_ref().is_some_and(|(slot, ..)| *slot == key))?;
        self.slots[..=position].rotate_right(1);
        self.slots[0].as_ref().map(|(_, chunk, _)| chunk)
    }

    /// Remember `chunk` of `bytes` as the most recent, forgetting the least
    /// recent chunks beyond `limit` bytes of those before it.
    fn insert(&mut self, key: Key, chunk: Decoded, bytes: u64, limit: u64) {
        self.slots.rotate_right(1);
        self.slots[0] = Some((key, chunk, bytes));
        let mut held = 0;
        for slot in &mut self.slots[1..] {
            if let Some((.., bytes)) = slot {
                held += *bytes;
                if held > limit {
                    *slot = None;
                }
            }
        }
    }
}

/// Decoded chunks of lazy rasters, of at most a capacity in bytes, which
/// drops the chunks used least recently first.  Its capacity is the room
/// that the open rasters need, within a limit.
///
/// Threads take its lock each time they sample a chunk other than the few
/// they remember.  Chunks are dropped in batches, each down to nine tenths of
/// the capacity, so that dropping seldom runs.
struct Cache {
    state: Mutex<State>,
}

struct State {
    /// Bytes that the cache may hold, whatever the rasters need.
    limit: u64,
    /// Bytes that sweeps over the open rasters reuse.
    needed: u64,
    /// Bytes of the decoded chunks held.
    bytes: u64,
    /// Uses of chunks so far, which number each use.
    uses: u64,
    entries: HashMap<Key, Entry>,
}

/// Chunk in the cache, decoded or being decoded.
#[derive(Default)]
struct Entry {
    /// The chunk and its bytes, once a thread has decoded it.  Other threads
    /// that need it meanwhile wait for it.
    chunk: Arc<OnceLock<(Decoded, u64)>>,
    /// Number of the last use of the chunk, once it is decoded and counted.
    used: Option<u64>,
    bytes: u64,
}

impl Cache {
    fn new(limit: u64) -> Self {
        Self {
            state: Mutex::new(State {
                limit,
                needed: 0,
                bytes: 0,
                uses: 0,
                entries: HashMap::new(),
            }),
        }
    }

    /// Hold at most `limit` bytes from now on.
    fn set_limit(&self, limit: u64) {
        let mut state = self.lock();
        state.limit = limit;
        state.evict();
    }

    /// Make room for `bytes` more, which a raster just opened needs.
    fn grow(&self, bytes: u64) {
        self.lock().needed += bytes;
    }

    /// Bytes of the decoded chunks held.
    #[cfg(test)]
    fn bytes(&self) -> u64 {
        self.lock().bytes
    }

    /// Chunk `key`, which `decode` decodes and returns with its bytes unless
    /// the cache holds it.  If another thread is decoding it, this one waits
    /// for it instead.
    fn get(&self, key: Key, decode: impl FnOnce() -> (Decoded, u64)) -> Decoded {
        let cell = {
            let mut state = self.lock();
            if let Some(chunk) = state.reuse(key) {
                return chunk;
            }
            Arc::clone(&state.entries.entry(key).or_default().chunk)
        };
        let (chunk, bytes) = cell.get_or_init(decode).clone();
        self.lock().count(key, &cell, bytes);
        chunk
    }

    /// Drop the chunks of the raster `id`, and the room of `needed` bytes
    /// made for them.
    fn forget(&self, id: u64, needed: u64) {
        let mut state = self.lock();
        let State { bytes, entries, .. } = &mut *state;
        entries.retain(|key, entry| {
            if key.0 == id && entry.used.is_some() {
                *bytes -= entry.bytes;
            }
            key.0 != id
        });
        state.needed -= needed;
        state.evict();
    }

    fn lock(&self) -> MutexGuard<'_, State> {
        lock(&self.state)
    }
}

impl State {
    /// Chunk `key`, if it is decoded and counted, as the most recent.
    fn reuse(&mut self, key: Key) -> Option<Decoded> {
        let entry = self.entries.get_mut(&key)?;
        entry.used?;
        self.uses += 1;
        entry.used = Some(self.uses);
        entry.chunk.get().map(|(chunk, _)| Arc::clone(chunk))
    }

    /// Count `bytes` of chunk `key`, decoded in `cell`, unless the cache has
    /// counted or dropped it since, and drop chunks if it no longer fits in
    /// its capacity.
    fn count(&mut self, key: Key, cell: &Arc<OnceLock<(Decoded, u64)>>, bytes: u64) {
        let Some(entry) = self.entries.get_mut(&key) else {
            return;
        };
        if entry.used.is_some() || !Arc::ptr_eq(&entry.chunk, cell) {
            return;
        }
        self.uses += 1;
        entry.used = Some(self.uses);
        entry.bytes = bytes;
        self.bytes += bytes;
        self.evict();
    }

    /// If the cache holds more than its capacity, drop the chunks used least
    /// recently until it holds at most nine tenths of it.
    fn evict(&mut self) {
        let capacity = self.limit.min(self.needed);
        if self.bytes <= capacity {
            return;
        }
        let target = capacity - capacity / 10;
        let mut decoded: Vec<_> = self
            .entries
            .iter()
            .filter_map(|(&key, entry)| Some((entry.used?, key, entry.bytes)))
            .collect();
        decoded.sort_unstable_by_key(|&(used, ..)| used);
        for (_, key, bytes) in decoded {
            if self.bytes <= target {
                break;
            }
            self.entries.remove(&key);
            self.bytes -= bytes;
        }
    }
}

/// Lock `mutex`, even if a thread panicked while holding it, since its data
/// is never left inconsistent.
fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}
