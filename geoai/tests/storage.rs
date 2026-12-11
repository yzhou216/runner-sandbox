// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Rasters kept in object stores, and the locations that name files.

use std::{env, path::Path, sync::Arc};

use anyhow::{Result, anyhow};
use geoai::{format, geo::Grid, raster::Raster, storage::Location};
use object_store::memory::InMemory;
use url::Url;

/// Location of the object at `path` in a store of its own, held in memory.
fn in_memory(path: &str) -> Result<Location> {
    Ok(Location::Object {
        url: Url::parse(&format!("memory:///{path}"))?,
        store: Arc::new(InMemory::new()),
        path: path.into(),
    })
}

/// A raster written to an object store reads back, as it does from S3.
#[test]
fn rasters_read_back_from_an_object_store() -> Result<()> {
    let location = in_memory("runs/flood.tif")?;
    let flood = Raster::new(Grid::new(3, 1), vec![0_u8, 1, 2])?.with_nodata(255);
    format::write(&flood, "flood", &location)?;
    let read: Raster<u8> = format::read(&location)?;
    assert_eq!(read.grid(), flood.grid());
    assert_eq!(read.data(), flood.data());
    Ok(())
}

/// A write that fails, here at a missing value, leaves the object it was to
/// replace as it was.
#[test]
fn failed_writes_leave_objects_as_they_were() -> Result<()> {
    let location = in_memory("runs/flood.tif")?;
    let flood = Raster::new(Grid::new(3, 1), vec![0_u8, 1, 2])?;
    format::write(&flood, "flood", &location)?;
    let missing = flood.clone().with_nodata(1);
    let grid = *flood.grid();
    assert!(format::write_layer(grid, &missing, None::<u8>, "flood", &location).is_err());
    let read: Raster<u8> = format::read(&location)?;
    assert_eq!(read.data(), flood.data());
    Ok(())
}

/// Paths and `file://` URLs name local files, and a URL of no known store is
/// an error.
#[test]
fn paths_and_file_urls_name_local_files() -> Result<()> {
    assert!(matches!(
        Location::parse("runs/flood.tif")?,
        Location::File(path) if path == Path::new("runs/flood.tif")
    ));
    let path = env::temp_dir().join("flood.tif");
    let url = Url::from_file_path(&path).map_err(|()| anyhow!("{} is relative", path.display()))?;
    assert!(matches!(
        Location::parse(url.as_str())?,
        Location::File(parsed) if parsed == path
    ));
    assert!(Location::parse("ftp://host/flood.tif").is_err());
    Ok(())
}
