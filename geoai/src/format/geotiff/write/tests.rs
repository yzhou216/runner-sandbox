// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Layers written a band at a time give the files of their rasters computed
//! whole, and only complete files replace others.

use std::{
    env,
    fs::{self, File},
    path::{Path, PathBuf},
    process,
    sync::Arc,
};

use anyhow::Result;

use super::*;
use crate::{
    format::geotiff::{self, read::read_layer_within},
    geo::Crs,
    pixelwise::Pixelwise,
};

/// Layer of a function of the coordinates.
struct Function(fn(f64, f64) -> Option<f64>);

impl Layer for Function {
    fn sample(&self, x: f64, y: f64) -> Option<f64> {
        (self.0)(x, y)
    }
}

/// Empty directory for the test named `name`.
fn directory(name: &str) -> Result<PathBuf> {
    let directory = env::temp_dir().join(format!("geoai-write-{name}-{}", process::id()));
    if directory.exists() {
        fs::remove_dir_all(&directory)?;
    }
    fs::create_dir_all(&directory)?;
    Ok(directory)
}

/// Names of the files in `directory`, in order.
fn files(directory: &Path) -> Result<Vec<String>> {
    let mut names = fs::read_dir(directory)?
        .map(|entry| Ok(entry?.file_name().to_string_lossy().into_owned()))
        .collect::<Result<Vec<_>>>()?;
    names.sort();
    Ok(names)
}

/// Writer of LZW-compressed files, as geoai writes them.
fn writer() -> Writer {
    Writer::new()
        .compression(Compression::Lzw)
        .description("depth in m³")
}

/// Ensure that `layer` written on `grid` a strip at a time, and in one band,
/// gives the file that the tiff crate writes of the raster computed from it.
fn check_bands<T>(name: &str, grid: Grid, layer: &dyn Layer, nodata: Option<T>) -> Result<()>
where
    T: Sample + Send + Sync,
    [T]: TiffValue,
{
    let directory = directory(name)?;
    let path = |name: &str| directory.join(name);
    let location = |name: &str| Location::File(path(name));
    let writer = writer();
    let raster = Raster::from_layer(grid, layer, nodata)?;
    // As the tiff crate writes an image held in memory
    let mut file = BufWriter::new(File::create(path("tiff.tif"))?);
    let mut encoder = TiffEncoder::new(&mut file)?.with_compression(writer.compression);
    let mut image = encoder.new_image::<T::Color>(grid.width(), grid.height())?;
    writer.write_geo_tags(image.encoder(), &grid, raster.nodata())?;
    image.write_data(raster.data())?;
    file.flush()?;
    drop(file);

    writer.write(&raster, &location("raster.tif"))?;
    // Bands of a row, rounded up to whole strips, and of the whole grid
    let row = u64::from(grid.width()) * mem::size_of::<T>() as u64;
    writer.write_layer(
        &grid,
        layer,
        nodata,
        &location("strips.tif"),
        &Budget::of(row),
    )?;
    writer.write_layer(
        &grid,
        layer,
        nodata,
        &location("whole.tif"),
        &Budget::of(u64::MAX),
    )?;
    let expected = fs::read(path("tiff.tif"))?;
    for name in ["raster.tif", "strips.tif", "whole.tif"] {
        assert!(fs::read(path(name))? == expected, "{name} differs");
    }
    fs::remove_dir_all(&directory)?;
    Ok(())
}

/// Layers written a band at a time give files identical, in their pixels,
/// their tags, and every other byte, to those of the rasters computed whole.
#[test]
fn bands_write_the_files_of_the_computed_rasters() -> Result<()> {
    // Three strips of 250 rows, with missing values
    let grid = Grid::new(1000, 700)
        .with_origin(100.0, 15.0)
        .with_pixel_size(0.01, 0.02)
        .with_crs(Crs::WGS84);
    let depth = Function(|x, y| (x < 105.0 || y > 3.0).then_some(x * 3.0 - y * 7.0));
    check_bands("f32", grid, &depth, Some(-9999.0_f32))?;
    // Three strips of 1,667 rows
    let grid = Grid::new(600, 4000).with_crs(Crs::Projected(32647));
    let classes = Function(|x, y| (x > 7.0).then(|| (x - y).rem_euclid(5.0).floor() + 1.0));
    check_bands("u8", grid, &classes, Some(0_u8))
}

/// A raster written as a BigTIFF, as large rasters are, reads back.
#[test]
fn big_tiffs_read_back() -> Result<()> {
    let directory = directory("big")?;
    let path = directory.join("big.tif");
    let raster = Raster::new(Grid::new(2, 1), vec![1.5_f32, 2.5])?;
    let mut file = File::create(&path)?;
    writer().encode(
        TiffEncoder::new_big(&mut file)?,
        raster.grid(),
        None,
        1,
        |_, band| {
            band.copy_from_slice(raster.data());
            Ok(())
        },
    )?;
    let read = File::open(&path)
        .map_err(anyhow::Error::from)
        .and_then(geotiff::read::<f32>);
    fs::remove_dir_all(&directory)?;
    assert_eq!(read?.data(), raster.data());
    Ok(())
}

/// A write that fails, here at a missing value in its last band, leaves
/// neither the file nor a temporary one, and any earlier file as it was.
/// An error of computing the samples is their own.
#[test]
fn failed_writes_leave_no_file() -> Result<()> {
    let directory = directory("failed")?;
    let path = directory.join("failed.tif");
    let location = Location::File(path.clone());
    let grid = Grid::new(1000, 700);
    let layer = Function(|_, y| (y > -650.0).then_some(1.0));
    let budget = Budget::of(1_000_000);
    let write = || writer().write_layer(&grid, &layer, None::<f32>, &location, &budget);
    let error = write().unwrap_err();
    assert_eq!(
        format!("{error:#}"),
        "at (0.5, -650.5): missing value, and no nodata to write instead: give a nodata value, such as NaN for f32 or 255 for u8"
    );
    assert!(files(&directory)?.is_empty());

    let earlier = Raster::new(Grid::new(2, 1), vec![7_u8, 8])?;
    writer().write(&earlier, &location)?;
    let bytes = fs::read(&path)?;
    assert!(write().is_err());
    assert_eq!(files(&directory)?, ["failed.tif"]);
    assert!(fs::read(&path)? == bytes);
    fs::remove_dir_all(&directory)?;
    Ok(())
}

/// A layer computed from a file read lazily can be written over that file,
/// which is replaced only once the result is complete.
#[test]
fn layers_may_replace_the_files_they_read() -> Result<()> {
    let directory = directory("replace")?;
    let path = directory.join("depth.tif");
    let location = Location::File(path.clone());
    let grid = Grid::new(1000, 700).with_crs(Crs::WGS84);
    let depth: Arc<dyn Layer> = Arc::new(Function(|x, y| Some(x - y)));
    let unlimited = Budget::of(u64::MAX);
    writer().write_layer(&grid, depth.as_ref(), None::<f32>, &location, &unlimited)?;
    // Strips of 1 MB, of which the cache, of half the budget, holds one
    let budget = Budget::of(2_000_000);
    let (_, lazy) = read_layer_within(&location, File::open(&path)?, &budget)?;
    let double = |layer: &Arc<dyn Layer>| {
        let depth = Some(Arc::clone(layer));
        Pixelwise::new(&"(* depth 2)".parse()?, vec![("depth".into(), depth)])
    };
    let expected = Raster::<f32>::from_layer(grid, &double(&depth)?, None)?;
    writer().write_layer(&grid, &double(&lazy)?, None::<f32>, &location, &budget)?;
    assert_eq!(files(&directory)?, ["depth.tif"]);
    assert_eq!(
        geotiff::read::<f32>(File::open(&path)?)?.data(),
        expected.data()
    );
    fs::remove_dir_all(&directory)?;
    Ok(())
}
