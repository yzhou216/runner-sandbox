// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::{
    any,
    fs::File,
    io::{self, BufReader, Read, Seek, SeekFrom},
    mem,
    str::FromStr,
    sync::Arc,
};

use anyhow::{Context, Result, bail, ensure};
use num_traits::FromPrimitive;
use tiff::{
    ColorType,
    decoder::{Decoder, DecodingResult, Limits},
    tags::Tag,
};

use super::{Sample, geokeys, lazy};
use crate::{
    geo::{Grid, Layer},
    memory::Budget,
    raster::Raster,
    storage::Location,
};

pub(super) type TiffDecoder = Decoder<BufReader<SharedFile>>;

/// Error of an image whose samples no layer holds.
pub(super) const UNSUPPORTED: &str =
    "64-bit integer and 16-bit floating-point samples are not supported";

/// Decode the first image of the GeoTIFF open as `file`, ignoring overviews.
///
/// The image must have a single band whose samples convert to `T` without
/// loss.  The decoded image, and its samples converted to `T` if they are of
/// another size, must fit in the memory [`Budget`].
pub fn read<T: Sample>(file: File) -> Result<Raster<T>> {
    let (grid, nodata, image) = decode::<T>(file, &Budget::current()?)?;
    let data = T::from_decoded(image).with_context(|| {
        format!(
            "samples do not convert to {} without loss",
            any::type_name::<T>()
        )
    })?;
    raster(grid, nodata.as_deref(), data)
}

/// Read the first image of the GeoTIFF at `location`, open as `file`, as a
/// layer of whichever sample type it holds: an integer of up to 32 bits, or a floating-point
/// number of 32 or 64 bits.
///
/// An image that takes at most an eighth of the memory [`Budget`] is decoded
/// whole.  A larger one is decoded a tile or strip at a time, wherever the
/// layer is sampled, keeping the decoded chunks in a cache of half the
/// budget.
pub fn read_layer(location: &Location, file: File) -> Result<Arc<dyn Layer>> {
    read_layer_with_grid(location, file).map(|(_, layer)| layer)
}

/// Grid of the GeoTIFF at `location`, open as `file`, and its first image as
/// a layer, as [`read_layer`] reads it.
pub fn read_layer_with_grid(location: &Location, file: File) -> Result<(Grid, Arc<dyn Layer>)> {
    read_layer_within(location, file, &Budget::current()?)
}

/// Grid of the GeoTIFF at `location`, open as `file`, and its first image as
/// a layer, decoded whole if it takes at most an eighth of `budget`, and
/// otherwise as it is sampled.
pub(super) fn read_layer_within(
    location: &Location,
    file: File,
    budget: &Budget,
) -> Result<(Grid, Arc<dyn Layer>)> {
    let file = Arc::new(file);
    let mut decoder = open(&file)?;
    let grid = grid(&mut decoder)?;
    let nodata = nodata(&mut decoder)?;
    let bytes = image_bytes(&grid, sample_bits(&mut decoder)?)?;
    if bytes as u64 > budget.bytes / 8 {
        let layer = lazy::open(location, file, decoder, grid, nodata.as_deref(), budget)?;
        return Ok((grid, layer));
    }
    let image = decoder.with_limits(limits_for(bytes)).read_image()?;
    let nodata = nodata.as_deref();
    let layer: Arc<dyn Layer> = match image {
        DecodingResult::U8(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::I8(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::U16(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::I16(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::U32(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::I32(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::F32(data) => Arc::new(raster(grid, nodata, data)?),
        DecodingResult::F64(data) => Arc::new(raster(grid, nodata, data)?),
        _ => bail!("{UNSUPPORTED}"),
    };
    Ok((grid, layer))
}

/// Grid of the GeoTIFF open as `file`, read without decoding any pixels.
pub fn read_grid(file: File) -> Result<Grid> {
    grid(&mut open(&Arc::new(file))?)
}

/// GDAL nodata value of the GeoTIFF open as `file`, if it has one, read
/// without decoding any pixels.
pub fn read_nodata(file: File) -> Result<Option<f64>> {
    let text = nodata(&mut open(&Arc::new(file))?)?;
    Ok(text.as_deref().map(nodata_value).transpose()?.flatten())
}

/// Decoder of the GeoTIFF open as `file`, at its first image.
pub(super) fn open(file: &Arc<File>) -> Result<TiffDecoder> {
    Ok(Decoder::new(BufReader::new(SharedFile::new(Arc::clone(
        file,
    ))?))?)
}

/// Grid, nodata text, and pixels of the first image of the GeoTIFF open as
/// `file`, which must fit in `budget`, together with its samples converted
/// to `T` unless they take as many bytes, and are then moved instead.
fn decode<T>(file: File, budget: &Budget) -> Result<(Grid, Option<String>, DecodingResult)> {
    let mut decoder = open(&Arc::new(file))?;
    let grid = grid(&mut decoder)?;
    let nodata = nodata(&mut decoder)?;
    let bits = sample_bits(&mut decoder)?;
    let bytes = image_bytes(&grid, bits)?;
    // Converted samples of another size are made while the image is held
    let converted = if bits / 8 == mem::size_of::<T>() {
        0
    } else {
        grid.len() * mem::size_of::<T>()
    };
    budget.ensure_fits((bytes + converted) as u64, "the decoded image")?;
    let image = decoder.with_limits(limits_for(bytes)).read_image()?;
    Ok((grid, nodata, image))
}

/// Bits in each sample of the image, which must be a single grayscale band
/// of samples of whole bytes.
pub(super) fn sample_bits(decoder: &mut TiffDecoder) -> Result<usize> {
    let bits = match decoder.colortype()? {
        ColorType::Gray(bits) => usize::from(bits),
        other => bail!("expected a single grayscale band, found {other:?}"),
    };
    // Smaller samples arrive packed several to a byte
    ensure!(bits % 8 == 0, "{bits}-bit samples are not supported");
    Ok(bits)
}

/// Bytes of the decoded image on `grid` of samples of `bits` bits.
fn image_bytes(grid: &Grid, bits: usize) -> Result<usize> {
    grid.len()
        .checked_mul(bits / 8)
        .context("image is too large")
}

pub(super) fn grid(decoder: &mut TiffDecoder) -> Result<Grid> {
    let (width, height) = decoder.dimensions()?;
    let (&[pixel_width, pixel_height, ..], &[column, row, _, x, y, ..]) = (
        decoder.get_tag_f64_vec(Tag::ModelPixelScaleTag)?.as_slice(),
        decoder.get_tag_f64_vec(Tag::ModelTiepointTag)?.as_slice(),
    ) else {
        bail!("malformed ModelPixelScaleTag or ModelTiepointTag");
    };
    let positive = |size: f64| size > 0.0 && size.is_finite();
    ensure!(
        positive(pixel_width) && positive(pixel_height),
        "expected a positive pixel size, found {pixel_width} x {pixel_height}"
    );
    ensure!(
        [column, row, x, y].iter().all(|value| value.is_finite()),
        "expected a finite tie point, found ({column}, {row}) at ({x}, {y})"
    );
    let keys = decoder
        .find_tag_unsigned_vec::<u16>(Tag::GeoKeyDirectoryTag)?
        .unwrap_or_default();
    let offset = if geokeys::pixel_is_point(&keys) {
        0.5
    } else {
        0.0
    };
    Ok(Grid::new(width, height)
        .with_origin(
            x - (column + offset) * pixel_width,
            y + (row + offset) * pixel_height,
        )
        .with_pixel_size(pixel_width, pixel_height)
        .with_crs(geokeys::decode(&keys)))
}

/// GDAL nodata value as text, without the padding GDAL may append.
pub(super) fn nodata(decoder: &mut TiffDecoder) -> Result<Option<String>> {
    let Some(value) = decoder.find_tag(Tag::GdalNodata)? else {
        return Ok(None);
    };
    let text = value.into_string()?;
    Ok(Some(text.trim_end_matches('\0').trim().to_owned()))
}

fn raster<T>(grid: Grid, nodata: Option<&str>, data: Vec<T>) -> Result<Raster<T>>
where
    T: Copy + PartialEq + FromStr + FromPrimitive + Into<f64>,
{
    let nodata = nodata.map(nodata_value).transpose()?.flatten();
    Ok(Raster::new(grid, data)?.with_nodata(nodata))
}

/// Nodata value written as `text`, which may not parse as `T`, as with 255.0
/// for u8 samples.  A value that no sample can equal, such as -9999 for u8,
/// marks no sample as nodata.
pub(super) fn nodata_value<T>(text: &str) -> Result<Option<T>>
where
    T: Copy + FromStr + FromPrimitive + Into<f64>,
{
    if let Ok(value) = text.parse() {
        return Ok(Some(value));
    }
    let value: f64 = text
        .parse()
        .ok()
        .with_context(|| format!("invalid GDAL nodata value {text:?}"))?;
    Ok(T::from_f64(value).filter(|&sample| sample.into() == value))
}

/// Default limits with the caps on the decoded image, 256 MiB, and on each
/// strip or tile, 128 MiB, raised to `bytes`.
pub(super) fn limits_for(bytes: usize) -> Limits {
    let mut limits = Limits::default();
    limits.decoding_buffer_size = limits.decoding_buffer_size.max(bytes);
    limits.intermediate_buffer_size = limits.intermediate_buffer_size.max(bytes);
    limits
}

/// Reader of a file that other readers share, each at its own position, so
/// that decoders on several threads read one open file.  They go on reading
/// it should its path come to name another file, as when a result is written
/// over an input.
pub(super) struct SharedFile {
    file: Arc<File>,
    position: u64,
    len: u64,
}

impl SharedFile {
    fn new(file: Arc<File>) -> io::Result<Self> {
        let len = file.metadata()?.len();
        Ok(Self {
            file,
            position: 0,
            len,
        })
    }
}

impl Read for SharedFile {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
        let read = read_at(&self.file, buffer, self.position)?;
        self.position += read as u64;
        Ok(read)
    }
}

impl Seek for SharedFile {
    fn seek(&mut self, position: SeekFrom) -> io::Result<u64> {
        self.position = match position {
            SeekFrom::Start(offset) => Some(offset),
            SeekFrom::Current(offset) => self.position.checked_add_signed(offset),
            SeekFrom::End(offset) => self.len.checked_add_signed(offset),
        }
        .ok_or_else(|| io::Error::new(io::ErrorKind::InvalidInput, "seek before the file"))?;
        Ok(self.position)
    }
}

/// Read from `file` at `offset` into `buffer`, leaving the file's own
/// position, which other readers share, alone.
#[cfg(unix)]
fn read_at(file: &File, buffer: &mut [u8], offset: u64) -> io::Result<usize> {
    std::os::unix::fs::FileExt::read_at(file, buffer, offset)
}

/// Read from `file` at `offset` into `buffer`.  Other readers of the file
/// never rely on its own position, which this moves.
#[cfg(windows)]
fn read_at(file: &File, buffer: &mut [u8], offset: u64) -> io::Result<usize> {
    std::os::windows::fs::FileExt::seek_read(file, buffer, offset)
}

#[cfg(test)]
mod tests {
    use std::{env, fs, fs::File, process};

    use anyhow::Result;

    use super::decode;
    use crate::{
        format::geotiff::Writer, geo::Grid, memory::Budget, raster::Raster, storage::Location,
    };

    /// An image is not decoded unless it fits in the budget together with
    /// its samples converted to a type of another size.
    #[test]
    fn images_over_the_budget_are_not_decoded() -> Result<()> {
        let path = env::temp_dir().join(format!("geoai-budget-{}.tif", process::id()));
        let raster = Raster::new(Grid::new(4, 2), vec![7_u8; 8])?;
        Writer::new().write(&raster, &Location::File(path.clone()))?;
        let decodes = |budget| decode::<u8>(File::open(&path)?, &Budget::of(budget));
        let converts = |budget| decode::<f32>(File::open(&path)?, &Budget::of(budget));
        let results = [
            decodes(8).is_ok(),
            decodes(7).is_ok(),
            converts(40).is_ok(),
            converts(39).is_ok(),
        ];
        fs::remove_file(&path)?;
        assert_eq!(results, [true, false, true, false]);
        Ok(())
    }
}
