// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Raster file formats, recognized by their content when read and by their
//! extension when written.

pub mod geotiff;

use std::{
    fs::File,
    io::{Read, Seek},
    sync::Arc,
};

use anyhow::{Context, Result, bail};
use tiff::encoder::{Compression, TiffValue};

use crate::{
    geo::{Grid, Layer},
    memory::Budget,
    raster::Raster,
    storage::Location,
};

/// Read the raster at `location` with samples of type `T`, to which its own
/// samples must convert without loss.
pub fn read<T: geotiff::Sample>(location: &Location) -> Result<Raster<T>> {
    open(location)
        .and_then(|(format, file)| match format {
            Format::GeoTiff => geotiff::read(file),
        })
        .with_context(|| format!("cannot read {location}"))
}

/// Read the raster at `location` as a layer of whichever sample type it holds.
pub fn read_layer(location: &Location) -> Result<Arc<dyn Layer>> {
    open(location)
        .and_then(|(format, file)| match format {
            Format::GeoTiff => geotiff::read_layer(location, file),
        })
        .with_context(|| format!("cannot read {location}"))
}

/// Read the raster at `location` as a layer, as [`read_layer`] does, together
/// with its grid, opening the file only once.
pub fn read_layer_with_grid(location: &Location) -> Result<(Grid, Arc<dyn Layer>)> {
    open(location)
        .and_then(|(format, file)| match format {
            Format::GeoTiff => geotiff::read_layer_with_grid(location, file),
        })
        .with_context(|| format!("cannot read {location}"))
}

/// Read the raster at `location` as a layer, as [`read_layer`] does, together
/// with its grid and its GDAL nodata value, if it has one, opening the file
/// only once.
pub fn read_layer_with_grid_and_nodata(
    location: &Location,
) -> Result<(Grid, Option<f64>, Arc<dyn Layer>)> {
    open(location)
        .and_then(|(format, file)| match format {
            Format::GeoTiff => {
                let nodata = geotiff::read_nodata(file.try_clone()?)?;
                let (grid, layer) = geotiff::read_layer_with_grid(location, file)?;
                Ok((grid, nodata, layer))
            }
        })
        .with_context(|| format!("cannot read {location}"))
}

/// Read the grid of the raster at `location` without decoding its pixels.
pub fn read_grid(location: &Location) -> Result<Grid> {
    open(location)
        .and_then(|(format, file)| match format {
            Format::GeoTiff => geotiff::read_grid(file),
        })
        .with_context(|| format!("cannot read {location}"))
}

/// Ensure that a raster can be written to `location`: that its extension
/// names a format and, for a local file, that its directory exists.  Checking
/// first saves computing a raster that cannot be written.
pub fn check_writable(location: &Location) -> Result<()> {
    Format::of_extension(location)
        .and_then(|_| location.check_writable())
        .with_context(|| format!("cannot write {location}"))
}

/// Write `raster` to `location`, with `description` as its band description.
pub fn write<T: geotiff::Sample>(
    raster: &Raster<T>,
    description: &str,
    location: &Location,
) -> Result<()>
where
    [T]: TiffValue,
{
    // The writer names the file in its own errors
    match Format::of_extension(location).with_context(|| format!("cannot write {location}"))? {
        Format::GeoTiff => geotiff::Writer::new()
            .compression(Compression::Lzw)
            .description(description)
            .write(raster, location),
    }
}

/// Write `layer`, sampled at the center of every pixel of `grid`, to
/// `location` as samples of type `T`, with `description` as its band
/// description.
///
/// The file holds the raster that [`Raster::from_layer`] computes with
/// `nodata`, but computed and written a band of rows at a time within the
/// [memory budget](Budget), so `grid` may be of any size.
pub fn write_layer<T>(
    grid: Grid,
    layer: &dyn Layer,
    nodata: Option<T>,
    description: &str,
    location: &Location,
) -> Result<()>
where
    T: geotiff::Sample + Send + Sync,
    [T]: TiffValue,
{
    match Format::of_extension(location).with_context(|| format!("cannot write {location}"))? {
        Format::GeoTiff => geotiff::Writer::new()
            .compression(Compression::Lzw)
            .description(description)
            .write_layer(&grid, layer, nodata, location, &Budget::current()?),
    }
}

/// Format of the file at `location`, and the file open at its start.
fn open(location: &Location) -> Result<(Format, File)> {
    let mut file = location.open()?;
    Ok((Format::of_content(&mut file)?, file))
}

enum Format {
    GeoTiff,
}

impl Format {
    /// Format of `file`, recognized by its signature, leaving `file` at its
    /// start.
    fn of_content(file: &mut File) -> Result<Self> {
        let mut signature = Vec::new();
        file.by_ref().take(4).read_to_end(&mut signature)?;
        file.rewind()?;
        match signature.as_slice() {
            // TIFF and BigTIFF, in little- and big-endian byte order
            b"II*\0" | b"MM\0*" | b"II+\0" | b"MM\0+" => Ok(Self::GeoTiff),
            _ => bail!("unsupported file format"),
        }
    }

    /// Format that the extension of `location` names.
    fn of_extension(location: &Location) -> Result<Self> {
        let extension = location.extension().unwrap_or_default();
        match extension.to_ascii_lowercase().as_str() {
            "tif" | "tiff" => Ok(Self::GeoTiff),
            _ => bail!("expected a .tif or .tiff file extension"),
        }
    }
}
