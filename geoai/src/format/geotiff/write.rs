// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

#[cfg(test)]
mod tests;

use std::{
    io::{BufWriter, Seek, Write},
    mem,
};

use anyhow::{Context, Result, ensure};
use tiff::{
    encoder::{
        Compression, DirectoryEncoder, Rational, TiffEncoder, TiffKind, TiffValue,
        colortype::ColorType,
        compression::{CompressionAlgorithm, Compressor, Deflate, Lzw, Packbits, Uncompressed},
    },
    tags::{CompressionMethod, Predictor, ResolutionUnit, Tag},
};

use super::{Sample, geokeys};
use crate::{
    geo::{Grid, Layer},
    memory::Budget,
    raster::{Raster, band_rows, sample_rows},
    storage::Location,
};

const GDAL_METADATA: Tag = Tag::Unknown(42112);

/// Most bytes of samples written as a classic TIFF, which can hold 4 GiB,
/// leaving room for compression that enlarges data it cannot compress.
const CLASSIC_TIFF_BYTES: u64 = 2 << 30;

#[derive(Clone, Default)]
pub struct Writer {
    compression: Compression,
    description: Option<String>,
}

impl Writer {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn compression(self, compression: Compression) -> Self {
        Self {
            compression,
            ..self
        }
    }

    /// Band description, shown by GDAL and QGIS.
    pub fn description(self, description: impl Into<String>) -> Self {
        Self {
            description: Some(description.into()),
            ..self
        }
    }

    /// Write `raster` to `location`, organized in strips rather than tiles,
    /// and as a BigTIFF if it might not fit in a classic TIFF.  The file
    /// replaces any at `location` only once complete.
    pub fn write<T: Sample>(&self, raster: &Raster<T>, location: &Location) -> Result<()>
    where
        [T]: TiffValue,
    {
        let width = raster.grid().width() as usize;
        self.write_bands(
            location,
            raster.grid(),
            raster.nodata(),
            1,
            |first, band| {
                band.copy_from_slice(&raster.data()[first * width..][..band.len()]);
                Ok(())
            },
        )
    }

    /// Write `layer` sampled at the center of every pixel of `grid` to
    /// `location`, as [`write`](Self::write) writes the raster that
    /// [`Raster::from_layer`] computes with `nodata`, but a band of rows at a
    /// time, each in a quarter of `budget`, so that `grid` may be of any size.
    pub fn write_layer<T>(
        &self,
        grid: &Grid,
        layer: &dyn Layer,
        nodata: Option<T>,
        location: &Location,
        budget: &Budget,
    ) -> Result<()>
    where
        T: Sample + Send + Sync,
        [T]: TiffValue,
    {
        let rows = band_rows(grid, mem::size_of::<T>(), budget)?;
        self.write_bands(location, grid, nodata, rows, |first, band| {
            sample_rows(grid, layer, nodata, first, band)
        })
    }

    /// Write an image on `grid` to a file that replaces the one at `location`
    /// once complete, in bands of at least `band_rows` rows, which `fill`
    /// fills given the first row of each.  An error of `fill`, such as one of
    /// computing the samples, is returned as it is, and only errors of
    /// writing name `location`.
    fn write_bands<T: Sample>(
        &self,
        location: &Location,
        grid: &Grid,
        nodata: Option<T>,
        band_rows: usize,
        mut fill: impl FnMut(usize, &mut [T]) -> Result<()>,
    ) -> Result<()>
    where
        [T]: TiffValue,
    {
        let mut failed = None;
        let fill = |first, band: &mut [T]| {
            fill(first, band).map_err(|error| {
                failed = Some(error);
                anyhow::anyhow!("the samples could not be computed")
            })
        };
        let written = location.write_with(|file| {
            let mut file = BufWriter::new(file);
            let bytes = (grid.len() as u64).saturating_mul(mem::size_of::<T>() as u64);
            if bytes > CLASSIC_TIFF_BYTES {
                self.encode(
                    TiffEncoder::new_big(&mut file)?,
                    grid,
                    nodata,
                    band_rows,
                    fill,
                )?;
            } else {
                self.encode(TiffEncoder::new(&mut file)?, grid, nodata, band_rows, fill)?;
            }
            // Dropping the buffer would flush it too, but would ignore a failure
            file.flush()?;
            Ok(())
        });
        match failed {
            Some(error) => Err(error),
            None => written.with_context(|| format!("cannot write {location}")),
        }
    }

    /// Encode an image on `grid` with the tags that the tiff crate writes, in
    /// its order, followed by those of geoai.  The tiff crate compresses only
    /// strips of a whole image in memory, so the strips are compressed here.
    fn encode<T: Sample, W: Write + Seek, K: TiffKind>(
        &self,
        mut encoder: TiffEncoder<W, K>,
        grid: &Grid,
        nodata: Option<T>,
        band_rows: usize,
        mut fill: impl FnMut(usize, &mut [T]) -> Result<()>,
    ) -> Result<()>
    where
        [T]: TiffValue,
    {
        let (width, height) = (grid.width() as usize, grid.height() as usize);
        ensure!(width > 0 && height > 0, "cannot write an empty image");
        // As the tiff crate chooses: a row for PackBits, which packs each row
        // on its own, and otherwise about 1 MB
        let strip_rows = match self.compression {
            Compression::Packbits => 1,
            _ => 1_000_000_usize.div_ceil(width * mem::size_of::<T>()),
        };
        let (mut compressor, method) = compressor(self.compression);
        let mut tags = encoder.image_directory()?;
        tags.write_tag(Tag::ImageWidth, grid.width())?;
        tags.write_tag(Tag::ImageLength, grid.height())?;
        tags.write_tag(Tag::Compression, method.to_u16())?;
        tags.write_tag(Tag::Predictor, Predictor::None.to_u16())?;
        tags.write_tag(
            Tag::PhotometricInterpretation,
            T::Color::TIFF_VALUE.to_u16(),
        )?;
        tags.write_tag(Tag::RowsPerStrip, u32::try_from(strip_rows)?)?;
        tags.write_tag(Tag::SamplesPerPixel, 1_u16)?;
        tags.write_tag(Tag::XResolution, Rational { n: 1, d: 1 })?;
        tags.write_tag(Tag::YResolution, Rational { n: 1, d: 1 })?;
        tags.write_tag(Tag::ResolutionUnit, ResolutionUnit::None)?;
        self.write_geo_tags(&mut tags, grid, nodata)?;

        // Bands of whole strips
        let band_rows = band_rows.div_ceil(strip_rows).max(1) * strip_rows;
        let zero = T::from_u8(0).context("the sample type cannot hold 0")?;
        let (mut band, mut compressed) = (Vec::new(), Vec::new());
        let (mut offsets, mut byte_counts) = (Vec::new(), Vec::new());
        for first in (0..height).step_by(band_rows) {
            band.clear();
            band.resize(band_rows.min(height - first) * width, zero);
            fill(first, &mut band)?;
            for strip in band.chunks(strip_rows * width) {
                compressed.clear();
                compressor.write_to(&mut compressed, &strip.data())?;
                offsets.push(K::convert_offset(tags.write_data(&compressed[..])?)?);
                byte_counts.push(compressed.len().try_into()?);
            }
        }

        tags.write_tag(Tag::BitsPerSample, T::Color::BITS_PER_SAMPLE)?;
        let formats: Vec<u16> = T::Color::SAMPLE_FORMAT
            .iter()
            .map(|format| format.to_u16())
            .collect();
        tags.write_tag(Tag::SampleFormat, &formats[..])?;
        tags.write_tag(Tag::StripOffsets, K::convert_slice(&offsets))?;
        tags.write_tag(Tag::StripByteCounts, K::convert_slice(&byte_counts))?;
        tags.finish()?;
        Ok(())
    }

    /// Write the tags of geoai: the georeferencing of `grid`, `nodata`, and
    /// the description.
    fn write_geo_tags<T: Sample, W: Write + Seek, K: TiffKind>(
        &self,
        tags: &mut DirectoryEncoder<'_, W, K>,
        grid: &Grid,
        nodata: Option<T>,
    ) -> Result<()> {
        let ((west, north), (pixel_width, pixel_height)) = (grid.origin(), grid.pixel_size());
        tags.write_tag(
            Tag::ModelPixelScaleTag,
            &[pixel_width, pixel_height, 0.0][..],
        )?;
        tags.write_tag(
            Tag::ModelTiepointTag,
            &[0.0, 0.0, 0.0, west, north, 0.0][..],
        )?;
        if let Some(crs) = grid.crs() {
            tags.write_tag(Tag::GeoKeyDirectoryTag, geokeys::encode(crs).as_flattened())?;
        }
        if let Some(nodata) = nodata {
            tags.write_tag(Tag::GdalNodata, &*nodata.to_string())?;
        }
        if let Some(description) = &self.description {
            tags.write_tag(GDAL_METADATA, &*gdal_metadata(description))?;
        }
        Ok(())
    }
}

/// Compressor of `compression`, and the method that the Compression tag
/// names it by.
fn compressor(compression: Compression) -> (Compressor, CompressionMethod) {
    match compression {
        Compression::Uncompressed => (
            Compressor::Uncompressed(Uncompressed),
            CompressionMethod::None,
        ),
        Compression::Lzw => (Compressor::Lzw(Lzw), CompressionMethod::LZW),
        Compression::Deflate(level) => (
            Compressor::Deflate(Deflate::with_level(level)),
            CompressionMethod::Deflate,
        ),
        Compression::Packbits => (Compressor::Packbits(Packbits), CompressionMethod::PackBits),
    }
}

fn gdal_metadata(description: &str) -> String {
    let escaped: String = description
        .chars()
        .map(|character| match character {
            '&' => "&amp;".to_owned(),
            '<' => "&lt;".to_owned(),
            '>' => "&gt;".to_owned(),
            // TIFF text is ASCII, so XML references stand for other characters
            _ if !character.is_ascii() => format!("&#{};", u32::from(character)),
            _ => character.to_string(),
        })
        .collect();
    format!(
        "<GDALMetadata>\n  <Item name=\"DESCRIPTION\" sample=\"0\" role=\"description\">{escaped}</Item>\n</GDALMetadata>\n"
    )
}
