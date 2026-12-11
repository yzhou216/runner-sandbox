// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Lazy rasters sample exactly as the rasters of their images decoded whole.

use std::{
    env,
    fmt::Display,
    fs,
    fs::File,
    path::{Path, PathBuf},
    process, thread,
};

use anyhow::Result;
use tiff::{
    encoder::{
        TiffEncoder,
        compression::{CompressionAlgorithm, Deflate},
    },
    tags::CompressionMethod,
};

use super::*;
use crate::{format::geotiff::read::read_layer_within, pixelwise::Pixelwise, raster::Raster};

/// Sample type of the test files.
trait Written: LazySample + Default + Display {
    /// SampleFormat of the type: 1 unsigned, and 3 floating-point.
    const FORMAT: u16;

    /// Bytes of the sample in the native order, which the encoder writes in.
    fn bytes(self) -> Vec<u8>;

    /// Difference from the `previous` sample, which the horizontal predictor
    /// stores, for integers.
    fn minus(self, previous: Self) -> Self;

    /// Sample made from the pseudorandom `bits`.
    fn from_bits(bits: u64) -> Self;
}

macro_rules! written {
    ($($type:ty => $format:expr, $minus:expr, $from_bits:expr);* $(;)?) => {$(
        impl Written for $type {
            const FORMAT: u16 = $format;

            fn bytes(self) -> Vec<u8> {
                self.to_ne_bytes().to_vec()
            }

            fn minus(self, previous: Self) -> Self {
                $minus(self, previous)
            }

            fn from_bits(bits: u64) -> Self {
                $from_bits(bits)
            }
        }
    )*};
}

written!(
    u8 => 1, u8::wrapping_sub, |bits| bits as u8;
    u16 => 1, u16::wrapping_sub, |bits| bits as u16;
    f32 => 3, |_: f32, _: f32| -> f32 { unreachable!("floats are written without a predictor") },
        |bits: u64| match bits % 64 {
            0 => f32::NAN,
            1 => f32::INFINITY,
            _ => (bits >> 8) as i32 as f32 / 1024.0,
        };
);

/// How a test file is cut into chunks.
#[derive(Clone, Copy, Debug)]
enum Chunks {
    /// Strips of this many rows.
    Strips(u32),
    /// Tiles of this many pixels across and down.
    Tiles(u32, u32),
}

/// Every way the tests cut a file of 37 x 23 pixels: strips that do and do
/// not divide its height, a single strip that claims more rows than it has,
/// and tiles that cross its right and bottom edges.
const CHUNKS: [Chunks; 5] = [
    Chunks::Strips(1),
    Chunks::Strips(5),
    Chunks::Strips(100),
    Chunks::Tiles(16, 16),
    Chunks::Tiles(32, 16),
];

/// Compression of the chunks of a test file.
#[derive(Clone, Copy, Debug)]
enum Method {
    None,
    Deflate,
    Zstd,
}

/// Test file to write.
struct Spec<'a> {
    width: u32,
    height: u32,
    chunks: Chunks,
    method: Method,
    /// Whether the samples are stored as differences along their rows.
    predictor: bool,
    nodata: Option<&'a str>,
}

impl Spec<'_> {
    /// File of 37 x 23 pixels in uncompressed tiles crossing its edges.
    fn new() -> Self {
        Self {
            width: 37,
            height: 23,
            chunks: Chunks::Tiles(16, 16),
            method: Method::None,
            predictor: false,
            nodata: None,
        }
    }
}

/// Temporary file of this process named `name`.
fn path(name: &str) -> PathBuf {
    env::temp_dir().join(format!("geoai-lazy-{}-{name}.tif", process::id()))
}

/// Pseudorandom number at `index`, from SplitMix64.
fn bits(index: u64) -> u64 {
    let mut bits = index.wrapping_add(1).wrapping_mul(0x9e37_79b9_7f4a_7c15);
    bits = (bits ^ (bits >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
    bits = (bits ^ (bits >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
    bits ^ (bits >> 31)
}

/// `count` pseudorandom samples.
fn samples<T: Written>(count: u32) -> Vec<T> {
    (0..u64::from(count))
        .map(|index| T::from_bits(bits(index)))
        .collect()
}

/// Write a GeoTIFF at `path` of `samples` as `spec` describes, on pixels of
/// 0.5 x 0.25 whose first is tied at (10, 50), returning the offset of each
/// chunk in the file.
fn write<T: Written>(path: &Path, spec: &Spec, samples: &[T]) -> Result<Vec<u32>> {
    let mut encoder = TiffEncoder::new(File::create(path)?)?;
    let mut tags = encoder.image_directory()?;
    let (mut offsets, mut counts) = (Vec::new(), Vec::new());
    for chunk in chunks(spec, samples) {
        let chunk = match spec.method {
            Method::None => chunk,
            Method::Deflate => {
                let mut compressed = Vec::new();
                Deflate::default().write_to(&mut compressed, &chunk)?;
                compressed
            }
            Method::Zstd => zstd::encode_all(&chunk[..], 0)?,
        };
        offsets.push(u32::try_from(tags.write_data(&chunk[..])?)?);
        counts.push(u32::try_from(chunk.len())?);
    }
    tags.write_tag(Tag::ImageWidth, spec.width)?;
    tags.write_tag(Tag::ImageLength, spec.height)?;
    tags.write_tag(Tag::BitsPerSample, (mem::size_of::<T>() * 8) as u16)?;
    tags.write_tag(Tag::SampleFormat, T::FORMAT)?;
    tags.write_tag(Tag::SamplesPerPixel, 1_u16)?;
    tags.write_tag(Tag::PhotometricInterpretation, 1_u16)?;
    let method = match spec.method {
        Method::None => CompressionMethod::None,
        Method::Deflate => CompressionMethod::Deflate,
        Method::Zstd => CompressionMethod::ZSTD,
    };
    tags.write_tag(Tag::Compression, method.to_u16())?;
    if spec.predictor {
        tags.write_tag(Tag::Predictor, 2_u16)?;
    }
    match spec.chunks {
        Chunks::Strips(rows) => {
            tags.write_tag(Tag::RowsPerStrip, rows)?;
            tags.write_tag(Tag::StripOffsets, &offsets[..])?;
            tags.write_tag(Tag::StripByteCounts, &counts[..])?;
        }
        Chunks::Tiles(width, height) => {
            tags.write_tag(Tag::TileWidth, width)?;
            tags.write_tag(Tag::TileLength, height)?;
            tags.write_tag(Tag::TileOffsets, &offsets[..])?;
            tags.write_tag(Tag::TileByteCounts, &counts[..])?;
        }
    }
    tags.write_tag(Tag::ModelPixelScaleTag, &[0.5, 0.25, 0.0][..])?;
    tags.write_tag(Tag::ModelTiepointTag, &[0.0, 0.0, 0.0, 10.0, 50.0, 0.0][..])?;
    tags.write_tag(Tag::GeoKeyDirectoryTag, &[1_u16, 1, 0, 0][..])?;
    if let Some(nodata) = spec.nodata {
        tags.write_tag(Tag::GdalNodata, nodata)?;
    }
    tags.finish()?;
    Ok(offsets)
}

/// Bytes of each chunk of `samples` as `spec` cuts them, before compression:
/// tiles padded with zeros beyond the edges of the image, and strips not.
fn chunks<T: Written>(spec: &Spec, samples: &[T]) -> Vec<Vec<u8>> {
    let (width, height) = (spec.width as usize, spec.height as usize);
    let (chunk_width, chunk_height, padded) = match spec.chunks {
        Chunks::Strips(rows) => (width, rows as usize, false),
        Chunks::Tiles(across, down) => (across as usize, down as usize, true),
    };
    let mut chunks = Vec::new();
    for top in (0..height).step_by(chunk_height) {
        for left in (0..width).step_by(chunk_width) {
            let rows = if padded {
                chunk_height
            } else {
                chunk_height.min(height - top)
            };
            let mut chunk = vec![T::default(); chunk_width * rows];
            for (y, row) in chunk.chunks_mut(chunk_width).enumerate() {
                for (x, sample) in row.iter_mut().enumerate() {
                    if top + y < height && left + x < width {
                        *sample = samples[(top + y) * width + left + x];
                    }
                }
                if spec.predictor {
                    for x in (1..row.len()).rev() {
                        row[x] = row[x].minus(row[x - 1]);
                    }
                }
            }
            chunks.push(chunk.into_iter().flat_map(T::bytes).collect());
        }
    }
    chunks
}

/// Grid of the GeoTIFF at `path` and its image as a layer, as
/// [`read_layer_within`] reads it within `budget`.
fn within(path: &Path, budget: &Budget) -> Result<(Grid, Arc<dyn Layer>)> {
    read_layer_within(&Location::File(path.to_owned()), File::open(path)?, budget)
}

/// Grid of the GeoTIFF at `path` and its image decoded whole.
fn eager(path: &Path) -> Result<(Grid, Arc<dyn Layer>)> {
    within(path, &Budget::of(u64::MAX))
}

/// Image of the GeoTIFF at `path` decoded lazily, keeping its chunks in a
/// cache of its own of `capacity` bytes.
fn lazy(path: &Path, capacity: u64) -> Result<(Arc<dyn Layer>, &'static Cache)> {
    let cache: &'static Cache = Box::leak(Box::new(Cache::new(capacity)));
    let file = Arc::new(File::open(path)?);
    let mut decoder = read::open(&file)?;
    let grid = read::grid(&mut decoder)?;
    let nodata = read::nodata(&mut decoder)?;
    let budget = Budget::of(u64::MAX);
    let location = Location::File(path.to_owned());
    let layer = open_in(
        &location,
        file,
        decoder,
        grid,
        nodata.as_deref(),
        &budget,
        cache,
    )?;
    Ok((layer, cache))
}

/// Ensure that `lazy` gives the samples of `eager`, whose grid is `grid`:
/// at the center of every pixel, at points on and beyond its edges, and in
/// rasters computed from them on grids finer and coarser than it.
fn assert_same(grid: Grid, eager: &dyn Layer, lazy: &dyn Layer, context: &str) -> Result<()> {
    let bounds = grid.bounds();
    let (west, south, east, north) = (bounds.west, bounds.south, bounds.east, bounds.north);
    let edges = [
        (west, north),
        (east, south),
        (west - 0.1, north - 0.1),
        (f64::NAN, north - 0.1),
    ];
    for (x, y) in (0..grid.len())
        .map(|index| grid.pixel_center(index))
        .chain(edges)
    {
        let (lazy, eager) = (lazy.sample(x, y), eager.sample(x, y));
        assert_eq!(lazy, eager, "{context} at ({x}, {y})");
    }
    let (pixel_width, pixel_height) = grid.pixel_size();
    let (width, height) = (grid.width(), grid.height());
    for other in [
        // Finer, and three pixels beyond each edge
        Grid::new(width * 2 + 6, height * 2 + 6)
            .with_origin(west - 0.75 * pixel_width, north + 0.75 * pixel_height)
            .with_pixel_size(pixel_width / 2.0, pixel_height / 2.0),
        // Coarser, shifted by a third of a pixel
        Grid::new(width / 3 + 1, height / 3 + 1)
            .with_origin(west + pixel_width / 3.0, north - pixel_height / 3.0)
            .with_pixel_size(pixel_width * 3.0, pixel_height * 3.0),
    ] {
        let expected = Raster::<f64>::from_layer(other, eager, Some(-0.5))?;
        let computed = Raster::<f64>::from_layer(other, lazy, Some(-0.5))?;
        let same = |(a, b): (&f64, &f64)| a.to_bits() == b.to_bits();
        let all_same = computed.data().iter().zip(expected.data()).all(same);
        assert!(all_same, "{context} on {other:?}");
    }
    Ok(())
}

/// Write files of samples of type `T` cut and compressed in every way the
/// tests know, and ensure that each samples lazily as decoded whole.
fn check_every_layout<T: Written>(name: &str, predictors: &[bool]) -> Result<()> {
    let mut samples = samples::<T>(37 * 23);
    // The nodata value, which a few samples hold
    let nodata = samples[3];
    samples[100] = nodata;
    let nodata = nodata.to_string();
    for chunks in CHUNKS {
        for method in [Method::None, Method::Deflate, Method::Zstd] {
            for &predictor in predictors {
                let context = format!("{name} {chunks:?} {method:?} predictor {predictor}");
                let spec = Spec {
                    chunks,
                    method,
                    predictor,
                    nodata: Some(&nodata),
                    ..Spec::new()
                };
                let path = path(name);
                write(&path, &spec, &samples)?;
                let (grid, eager) = eager(&path).context(context.clone())?;
                let (lazy, _) = lazy(&path, 1 << 30)?;
                fs::remove_file(&path)?;
                assert_same(grid, eager.as_ref(), lazy.as_ref(), &context)?;
            }
        }
    }
    Ok(())
}

#[test]
fn every_layout_samples_as_decoded_whole() -> Result<()> {
    check_every_layout::<u16>("u16", &[false, true])?;
    check_every_layout::<f32>("f32", &[false])
}

/// Write a row of `samples` with the nodata text `nodata`, and ensure that
/// it samples lazily as decoded whole, missing exactly at `missing`.
fn check_nodata<T: Written>(nodata: &str, samples: &[T], missing: &[usize]) -> Result<()> {
    let spec = Spec {
        width: samples.len() as u32,
        height: 1,
        nodata: Some(nodata),
        ..Spec::new()
    };
    let path = path("nodata");
    write(&path, &spec, samples)?;
    let (grid, eager) = eager(&path)?;
    let (lazy, _) = lazy(&path, 1 << 30)?;
    fs::remove_file(&path)?;
    assert_same(grid, eager.as_ref(), lazy.as_ref(), nodata)?;
    for index in 0..samples.len() {
        let (x, y) = grid.pixel_center(index);
        let is_missing = lazy.sample(x, y).is_none();
        assert_eq!(
            is_missing,
            missing.contains(&index),
            "{nodata:?} at {index}"
        );
    }
    Ok(())
}

/// The nodata value of integer samples may be written as a decimal, or as a
/// value that no sample can hold.
#[test]
fn nodata_values_are_read_as_decoded_whole() -> Result<()> {
    check_nodata::<u8>("255.0", &[7, 255, 0], &[1])?;
    check_nodata::<u8>("-9999", &[7, 255, 0], &[])?;
    check_nodata::<u16>("1e3", &[1000, 999, 1001], &[0])?;
    check_nodata::<f32>("-3.4028234663852886e+38", &[f32::MIN, 1.5, 0.0], &[0])?;
    check_nodata::<f32>("nan", &[f32::NAN, 1.5, f32::INFINITY], &[0, 2])
}

/// Threads sampling one lazy raster at once, with a cache too small for its
/// chunks, get the samples one thread would, within the cache's capacity.
#[test]
fn threads_sample_as_one_within_the_cache() -> Result<()> {
    let spec = Spec {
        width: 300,
        height: 200,
        method: Method::Deflate,
        predictor: true,
        ..Spec::new()
    };
    let path = path("threads");
    write(&path, &spec, &samples::<u16>(300 * 200))?;
    // Six tiles of 16 x 16 two-byte samples, of the 247 in the file
    let capacity = 6 * 16 * 16 * 2;
    let (grid, eager) = eager(&path)?;
    let (lazy, cache) = lazy(&path, capacity)?;
    fs::remove_file(&path)?;
    let bounds = grid.bounds();
    // Uniform in [0, 1)
    let random = |seed: u64| (bits(seed) >> 11) as f64 / (1_u64 << 53) as f64;
    thread::scope(|scope| {
        for thread in 0..8 {
            let (eager, lazy) = (&eager, &lazy);
            scope.spawn(move || {
                for index in 0..20_000 {
                    let seed = (thread << 32) + index * 2;
                    let x = bounds.west - 1.0 + random(seed) * (bounds.east - bounds.west + 2.0);
                    let y =
                        bounds.south - 1.0 + random(seed + 1) * (bounds.north - bounds.south + 2.0);
                    assert_eq!(lazy.sample(x, y), eager.sample(x, y), "at ({x}, {y})");
                    if index % 64 == 0 {
                        assert!(cache.bytes() <= capacity);
                    }
                }
            });
        }
    });
    Ok(())
}

/// A chunk that cannot be decoded leaves its samples missing, and computing
/// a raster from the layer, or from a layer computed from it, fails with its
/// error, as decoding the image whole fails.
#[test]
fn chunks_that_cannot_be_decoded_fail_computations() -> Result<()> {
    let spec = Spec {
        method: Method::Deflate,
        ..Spec::new()
    };
    let path = path("corrupt");
    let offsets = write(&path, &spec, &samples::<u16>(37 * 23))?;
    let mut bytes = fs::read(&path)?;
    let first = offsets[0] as usize;
    bytes[first..first + 8].fill(0xff);
    fs::write(&path, &bytes)?;
    let whole = eager(&path);
    let (lazy, _) = lazy(&path, 1 << 30)?;
    fs::remove_file(&path)?;
    assert!(whole.is_err());
    // In the second tile, and then the first
    assert!(lazy.sample(18.25, 49.875).is_some());
    assert!(lazy.check().is_ok());
    assert_eq!(lazy.sample(10.25, 49.875), None);
    let failure = lazy.check().unwrap_err().to_string();
    let start = format!("cannot read {}: cannot decode tile 0", path.display());
    assert!(failure.starts_with(&start), "{failure}");
    let sum = Pixelwise::new(
        &"(+ a 1)".parse()?,
        vec![("a".into(), Some(Arc::clone(&lazy)))],
    )?;
    let grid = Grid::new(37, 23)
        .with_origin(10.0, 50.0)
        .with_pixel_size(0.5, 0.25);
    for layer in [lazy.as_ref(), &sum] {
        let error = Raster::<f32>::from_layer(grid, layer, Some(-1.0)).unwrap_err();
        assert_eq!(error.to_string(), failure);
    }
    Ok(())
}

fn chunk(bytes: u64) -> impl FnOnce() -> (Decoded, u64) {
    move || (Arc::new(()), bytes)
}

fn cached() -> (Decoded, u64) {
    panic!("a cached chunk was decoded again")
}

/// The cache drops the chunk used least recently to make room for another,
/// never holds more than its capacity, and drops the chunks of a raster that
/// is dropped.
#[test]
fn the_cache_drops_the_least_recently_used_chunks() {
    let cache = Cache::new(100);
    cache.grow(1000);
    cache.get((0, 0), chunk(40));
    cache.get((0, 1), chunk(40));
    cache.get((0, 0), cached);
    cache.get((1, 0), chunk(40));
    assert_eq!(cache.bytes(), 80);
    cache.get((0, 0), cached);
    cache.get((1, 0), cached);
    let mut decoded = false;
    cache.get((0, 1), || {
        decoded = true;
        chunk(40)()
    });
    assert!(decoded, "the least recently used chunk was kept");
    cache.forget(1, 0);
    assert_eq!(cache.bytes(), 40);
    cache.set_limit(30);
    assert_eq!(cache.bytes(), 0);
}

/// The cache holds no more than the open rasters need, however large its
/// limit, and less once a raster is dropped.
#[test]
fn the_cache_holds_what_open_rasters_need() {
    let cache = Cache::new(1000);
    cache.grow(60);
    cache.grow(40);
    for index in 0..5 {
        cache.get((0, index), chunk(20));
    }
    assert_eq!(cache.bytes(), 100);
    cache.get((0, 5), chunk(20));
    assert_eq!(cache.bytes(), 80);
    cache.get((0, 5), cached);
    cache.forget(1, 40);
    assert!(cache.bytes() <= 60);
    cache.get((0, 5), cached);
}

/// Dropping a lazy raster drops its chunks from the cache.
#[test]
fn dropped_rasters_leave_the_cache() -> Result<()> {
    let path = path("dropped");
    write(&path, &Spec::new(), &samples::<f32>(37 * 23))?;
    let (grid, _) = eager(&path)?;
    let (lazy, cache) = lazy(&path, 1 << 30)?;
    fs::remove_file(&path)?;
    Raster::<f64>::from_layer(grid, lazy.as_ref(), Some(-0.5))?;
    // Six tiles, less their padding beyond the edges of the image
    assert_eq!(cache.bytes(), 37 * 23 * 4);
    drop(lazy);
    assert_eq!(cache.bytes(), 0);
    Ok(())
}

/// Images that take at most an eighth of the budget are decoded whole, so a
/// corrupt one fails as it is read, and larger ones as they are sampled.
#[test]
fn only_images_over_an_eighth_of_the_budget_are_read_lazily() -> Result<()> {
    let spec = Spec {
        method: Method::Deflate,
        ..Spec::new()
    };
    let path = path("eighth");
    let offsets = write(&path, &spec, &samples::<u16>(37 * 23))?;
    let mut bytes = fs::read(&path)?;
    bytes[offsets[0] as usize..][..8].fill(0xff);
    fs::write(&path, &bytes)?;
    let image = 37 * 23 * 2;
    let whole = within(&path, &Budget::of(image * 8));
    let lazily = within(&path, &Budget::of(image * 8 - 1));
    fs::remove_file(&path)?;
    assert!(whole.is_err());
    assert!(lazily.is_ok());
    Ok(())
}

/// A tile or strip larger than the budget is never decoded.
#[test]
fn chunks_over_the_budget_are_not_decoded() -> Result<()> {
    let path = path("chunks-over");
    write(&path, &Spec::new(), &samples::<u16>(37 * 23))?;
    let error = within(&path, &Budget::of(511)).err();
    let spec = Spec {
        chunks: Chunks::Strips(5),
        ..Spec::new()
    };
    write(&path, &spec, &samples::<u16>(37 * 23))?;
    let fits = within(&path, &Budget::of(370));
    let strip_error = within(&path, &Budget::of(369)).err();
    fs::remove_file(&path)?;
    assert_eq!(
        error.unwrap().to_string(),
        "a tile of the decoded image needs 512 bytes, but geoai may use about 511 bytes \
         (GEOAI_MAX_MEMORY=511)"
    );
    assert!(fits.is_ok());
    assert!(strip_error.is_some());
    Ok(())
}

/// The tiled, LZW-compressed test data, with tiles crossing its right and
/// bottom edges, samples lazily as decoded whole.
#[test]
fn real_tiled_files_sample_as_decoded_whole() -> Result<()> {
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/PGA_250y.tif");
    // Skipped if Git LFS has not fetched the test data
    if fs::read(&path)?.starts_with(b"version https://git-lfs") {
        return Ok(());
    }
    let (grid, eager) = eager(&path)?;
    let (lazy, _) = lazy(&path, 16 << 20)?;
    let bounds = grid.bounds();
    let (pixel_width, pixel_height) = grid.pixel_size();
    for other in [
        Grid::new(grid.width() / 7 + 1, grid.height() / 7 + 1)
            .with_origin(bounds.west + pixel_width / 3.0, bounds.north)
            .with_pixel_size(pixel_width * 7.0, pixel_height * 7.0),
        // The bottom right corner and beyond, at full resolution
        Grid::new(400, 300)
            .with_origin(
                bounds.east - 300.0 * pixel_width,
                bounds.south + 200.0 * pixel_height,
            )
            .with_pixel_size(pixel_width, pixel_height),
    ] {
        let expected = Raster::<f32>::from_layer(other, eager.as_ref(), Some(-1.0))?;
        let computed = Raster::<f32>::from_layer(other, lazy.as_ref(), Some(-1.0))?;
        assert_eq!(computed.data(), expected.data(), "on {other:?}");
    }
    Ok(())
}
