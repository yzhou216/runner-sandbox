// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::sync::Arc;

use anyhow::Context;
use geoai::{
    geo::{Constant, Grid, Layer, Zones},
    hazard::SampleType,
    raster::Raster,
};
use pyo3::prelude::*;

use crate::{
    error::Result,
    expr::{Expr, Leaf, Node},
    grid::{PyCrs, PyGrid},
    raster::{Data, PyRaster, check_nodata},
};

/// Raster data sampled at model coordinates, computed only where sampled.
///
/// A layer is also an expression, so operators on layers build expressions
/// for `pixelwise`.
#[pyclass(name = "Layer", module = "geoai", frozen, subclass, extends = Expr)]
pub struct PyLayer {
    pub layer: Arc<dyn Layer>,
    /// Grid of the raster the layer was read or computed from, if any.
    pub grid: Option<Grid>,
}

impl PyLayer {
    pub fn initializer(layer: Arc<dyn Layer>, grid: Option<Grid>) -> PyClassInitializer<Self> {
        let leaf = Leaf {
            layer: Some(Arc::clone(&layer)),
            grid,
        };
        let expr = Expr {
            node: Arc::new(Node::Leaf(leaf)),
        };
        PyClassInitializer::from(expr).add_subclass(Self { layer, grid })
    }

    pub fn create(
        py: Python<'_>,
        layer: Arc<dyn Layer>,
        grid: Option<Grid>,
    ) -> PyResult<Bound<'_, Self>> {
        Bound::new(py, Self::initializer(layer, grid))
    }
}

#[pymethods]
impl PyLayer {
    /// Grid of the raster the layer was read or computed from, if any.
    #[getter]
    fn grid(&self) -> Option<PyGrid> {
        self.grid.map(PyGrid)
    }

    /// CRS of the coordinates at which the layer is sampled, if known.
    #[getter]
    fn crs(&self) -> Option<PyCrs> {
        self.layer.crs().map(PyCrs)
    }

    /// Value at `(x, y)`, or None where the layer has no data.  A layer that
    /// cannot give its value, such as from a tile of a file that cannot be
    /// decoded, raises an error instead.
    fn sample(&self, x: f64, y: f64) -> Result<Option<f64>> {
        let value = self.layer.sample(x, y);
        self.layer.check()?;
        Ok(value)
    }

    /// Raster of the layer sampled at the center of every pixel of `grid`,
    /// the layer's own grid by default, in parallel.
    ///
    /// Values are converted to `dtype`, `"u8"` or `"f32"`, and `nodata` is
    /// written where the layer has no data, which is an error without it.
    #[pyo3(signature = (grid = None, *, dtype = "f32", nodata = None))]
    fn compute<'py>(
        &self,
        py: Python<'py>,
        grid: Option<PyGrid>,
        dtype: &str,
        nodata: Option<f64>,
    ) -> Result<Bound<'py, PyRaster>> {
        let grid = grid
            .map(|grid| grid.0)
            .or(self.grid)
            .context("the layer has no grid of its own; pass the grid to compute it on")?;
        let sample_type: SampleType = dtype.parse()?;
        check_nodata(nodata, sample_type)?;
        let layer = Arc::clone(&self.layer);
        // Every layer is shared across threads, so other Python threads run
        // while the pixels are computed
        let data = py.detach(move || -> anyhow::Result<Data> {
            Ok(match sample_type {
                SampleType::U8 => Data::U8(Arc::new(Raster::from_layer(
                    grid,
                    layer.as_ref(),
                    nodata.map(|nodata| nodata as u8),
                )?)),
                SampleType::F32 => Data::F32(Arc::new(Raster::from_layer(
                    grid,
                    layer.as_ref(),
                    nodata.map(|nodata| nodata as f32),
                )?)),
            })
        })?;
        Ok(PyRaster::create(py, data)?)
    }

    fn __repr__(&self) -> String {
        match self.grid {
            Some(grid) => format!("<Layer on {}>", PyGrid(grid).__repr__()),
            None => "<Layer>".to_owned(),
        }
    }
}

/// Layer with the value `value` everywhere, which is missing everywhere if it
/// is not a finite number.
#[pyfunction]
pub fn constant(py: Python<'_>, value: f64) -> PyResult<Bound<'_, PyLayer>> {
    PyLayer::create(py, Arc::new(Constant(value)), None)
}

/// Layer of the zone containing each point, numbered from 1 in the order of
/// `features`, each a list of rings in longitude and latitude if `lonlat`,
/// and otherwise in `crs`.  `geoai.zones` reads them from GeoJSON.
#[pyfunction]
#[pyo3(name = "_zones")]
pub fn zones(
    py: Python<'_>,
    features: Vec<Vec<Vec<(f64, f64)>>>,
    crs: PyCrs,
    lonlat: bool,
) -> Result<Bound<'_, PyLayer>> {
    let layer = py.detach(move || -> anyhow::Result<Zones> {
        let mut features = features;
        if lonlat {
            for vertex in features.iter_mut().flatten().flatten() {
                *vertex = crs.0.from_lonlat(vertex.0, vertex.1)?;
            }
        }
        Zones::new(&features, Some(crs.0))
    })?;
    Ok(PyLayer::create(py, Arc::new(layer), None)?)
}
