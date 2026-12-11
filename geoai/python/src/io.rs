// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::{path::PathBuf, sync::Arc};

use anyhow::Context;
use geoai::{format, hazard::SampleType, storage::Location};
use pyo3::{
    exceptions::{PyTypeError, PyValueError},
    prelude::*,
    types::PyString,
};

use crate::{
    error::{Error, Result},
    grid::PyGrid,
    layer::PyLayer,
    raster::{PyRaster, check_nodata, with_raster},
};

/// Location of a raster file given as a path, or as text naming a path or a
/// URL such as `s3://bucket/flood.tif`.
pub struct FileLocation(pub Location);

impl<'a, 'py> FromPyObject<'a, 'py> for FileLocation {
    type Error = PyErr;

    fn extract(object: Borrowed<'a, 'py, PyAny>) -> PyResult<Self> {
        match location(&object) {
            Some(location) => Ok(Self(location.map_err(Error::from)?)),
            None => Err(PyTypeError::new_err(format!(
                "expected a path or a URL, found {}",
                object.get_type().name()?
            ))),
        }
    }
}

/// Location of a raster file given as `object`, or None if `object` is
/// neither text nor a path.  Text names a URL if it contains `://`, and
/// otherwise a path.
pub fn location(object: &Bound<'_, PyAny>) -> Option<anyhow::Result<Location>> {
    if let Ok(text) = object.cast::<PyString>() {
        return Some(
            text.to_cow()
                .map_err(anyhow::Error::from)
                .and_then(|text| Location::parse(&text)),
        );
    }
    object
        .extract::<PathBuf>()
        .ok()
        .map(|path| Ok(Location::File(path)))
}

/// Layer of the raster file at `path`, which keeps the raster's grid.  A
/// file over an eighth of the memory budget is decoded as it is sampled.
#[pyfunction]
pub fn read(py: Python<'_>, path: FileLocation) -> Result<Bound<'_, PyLayer>> {
    let (grid, layer) = py.detach(|| format::read_layer_with_grid(&path.0))?;
    Ok(PyLayer::create(py, layer, Some(grid))?)
}

/// Grid of the raster file at `path`, read without decoding its pixels.
#[pyfunction]
pub fn read_grid(py: Python<'_>, path: FileLocation) -> Result<PyGrid> {
    Ok(PyGrid(py.detach(|| format::read_grid(&path.0))?))
}

/// Write `raster`, a raster or any other layer, to `path`, whose extension
/// names the format, with `description` as its band description, the file
/// name without its extension by default.
///
/// A raster is written as it is, so `grid`, `dtype`, and `nodata` are only
/// for other layers.  Any other layer is computed at every pixel of `grid`,
/// the layer's own grid by default, as `Layer.compute` computes it with
/// `dtype`, `"f32"` by default, and `nodata`, but a band of rows at a time as
/// it is written, so that it may be of any size.  The file replaces any at
/// `path` only once complete, so the layer may read that file.
#[pyfunction]
#[pyo3(signature = (raster, path, *, description = None, grid = None, dtype = None, nodata = None))]
pub fn write(
    py: Python<'_>,
    raster: &Bound<'_, PyLayer>,
    path: FileLocation,
    description: Option<String>,
    grid: Option<PyGrid>,
    dtype: Option<&str>,
    nodata: Option<f64>,
) -> Result<()> {
    let FileLocation(location) = path;
    let description =
        description.unwrap_or_else(|| location.stem().map(String::from).unwrap_or_default());
    if let Ok(raster) = raster.cast::<PyRaster>() {
        if grid.is_some() || dtype.is_some() || nodata.is_some() {
            Err(PyValueError::new_err(
                "a raster is written as it is; grid, dtype, and nodata are for other layers",
            ))?;
        }
        let data = raster.get().data.clone();
        py.detach(move || {
            with_raster!(&data, raster => format::write(Arc::as_ref(raster), &description, &location))
        })?;
        return Ok(());
    }
    let layer = raster.get();
    let grid = grid
        .map(|grid| grid.0)
        .or(layer.grid)
        .context("the layer has no grid of its own; pass the grid to write it on")?;
    let sample_type: SampleType = dtype.unwrap_or("f32").parse()?;
    check_nodata(nodata, sample_type)?;
    let layer = Arc::clone(&layer.layer);
    // Other Python threads run while the pixels are computed
    py.detach(move || match sample_type {
        SampleType::U8 => {
            let nodata = nodata.map(|nodata| nodata as u8);
            format::write_layer(grid, layer.as_ref(), nodata, &description, &location)
        }
        SampleType::F32 => {
            let nodata = nodata.map(|nodata| nodata as f32);
            format::write_layer(grid, layer.as_ref(), nodata, &description, &location)
        }
    })?;
    Ok(())
}
