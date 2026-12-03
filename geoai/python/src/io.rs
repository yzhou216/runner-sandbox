// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::{path::PathBuf, sync::Arc};

use geoai::{format, storage::Location};
use pyo3::{exceptions::PyTypeError, prelude::*, types::PyString};

use crate::{
    error::{Error, Result},
    grid::PyGrid,
    layer::PyLayer,
    raster::{PyRaster, with_raster},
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

/// Layer of the raster file at `path`, which keeps the raster's grid.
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

/// Write `raster` to `path`, whose extension names the format, with
/// `description` as its band description, the file name without its
/// extension by default.
#[pyfunction]
#[pyo3(signature = (raster, path, *, description = None))]
pub fn write(
    py: Python<'_>,
    raster: &Bound<'_, PyRaster>,
    path: FileLocation,
    description: Option<String>,
) -> Result<()> {
    let FileLocation(location) = path;
    let description =
        description.unwrap_or_else(|| location.stem().map(String::from).unwrap_or_default());
    let data = raster.get().data.clone();
    py.detach(move || {
        with_raster!(&data, raster => format::write(Arc::as_ref(raster), &description, &location))
    })?;
    Ok(())
}
