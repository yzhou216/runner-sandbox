// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::hash::{DefaultHasher, Hash, Hasher};

use geoai::geo::{Bounds, Crs, Grid};
use pyo3::prelude::*;

use crate::error::Result;

/// Coordinate reference system identified by its EPSG code.
#[pyclass(name = "Crs", module = "geoai", frozen, eq, from_py_object)]
#[derive(Clone, Copy, PartialEq)]
pub struct PyCrs(pub Crs);

#[pymethods]
impl PyCrs {
    #[staticmethod]
    fn geographic(code: u16) -> Self {
        Self(Crs::Geographic(code))
    }

    #[staticmethod]
    fn projected(code: u16) -> Self {
        Self(Crs::Projected(code))
    }

    #[classattr]
    #[pyo3(name = "WGS84")]
    fn wgs84() -> Self {
        Self(Crs::WGS84)
    }

    /// EPSG code.
    #[getter]
    fn code(&self) -> u16 {
        self.0.epsg()
    }

    #[getter]
    fn is_projected(&self) -> bool {
        matches!(self.0, Crs::Projected(_))
    }

    /// Coordinates `(x, y)` in this CRS of the point at `lon` and `lat` on
    /// WGS 84, in degrees, such as a site to sample a layer at.  Only
    /// EPSG:4326 and the WGS 84 UTM zones (EPSG:32601 to 32660 and 32701 to
    /// 32760) are supported.
    #[pyo3(name = "from_lonlat")]
    fn point_from_lonlat(&self, lon: f64, lat: f64) -> Result<(f64, f64)> {
        Ok(self.0.from_lonlat(lon, lat)?)
    }

    /// Longitude and latitude on WGS 84, in degrees, of the point at
    /// `(x, y)` in this CRS, such as a pixel center to report.  Only the
    /// CRSs that `from_lonlat` supports are.
    #[pyo3(name = "to_lonlat")]
    fn lonlat_of(&self, x: f64, y: f64) -> Result<(f64, f64)> {
        Ok(self.0.to_lonlat(x, y)?)
    }

    fn __hash__(&self) -> u64 {
        let mut hasher = DefaultHasher::new();
        (self.is_projected(), self.code()).hash(&mut hasher);
        hasher.finish()
    }

    pub fn __repr__(&self) -> String {
        let constructor = if self.is_projected() {
            "projected"
        } else {
            "geographic"
        };
        format!("Crs.{constructor}({})", self.code())
    }

    fn __str__(&self) -> String {
        self.0.to_string()
    }
}

/// North-up grid of `width` by `height` pixels, whose origin is the
/// upper-left corner of its upper-left pixel.
#[pyclass(name = "Grid", module = "geoai", frozen, eq, from_py_object)]
#[derive(Clone, Copy, PartialEq)]
pub struct PyGrid(pub Grid);

#[pymethods]
impl PyGrid {
    #[new]
    #[pyo3(signature = (width, height, *, origin = (0.0, 0.0), pixel_size = (1.0, 1.0), crs = None))]
    fn new(
        width: u32,
        height: u32,
        origin: (f64, f64),
        pixel_size: (f64, f64),
        crs: Option<PyCrs>,
    ) -> Self {
        Self(
            Grid::new(width, height)
                .with_origin(origin.0, origin.1)
                .with_pixel_size(pixel_size.0, pixel_size.1)
                .with_crs(crs.map(|crs| crs.0)),
        )
    }

    fn with_origin(&self, x: f64, y: f64) -> Self {
        Self(self.0.with_origin(x, y))
    }

    fn with_pixel_size(&self, width: f64, height: f64) -> Self {
        Self(self.0.with_pixel_size(width, height))
    }

    fn with_crs(&self, crs: Option<PyCrs>) -> Self {
        Self(self.0.with_crs(crs.map(|crs| crs.0)))
    }

    #[getter]
    fn width(&self) -> u32 {
        self.0.width()
    }

    #[getter]
    fn height(&self) -> u32 {
        self.0.height()
    }

    /// `(height, width)`, the shape of the arrays of its rasters.
    #[getter]
    fn shape(&self) -> (u32, u32) {
        (self.0.height(), self.0.width())
    }

    #[getter]
    fn origin(&self) -> (f64, f64) {
        self.0.origin()
    }

    #[getter]
    fn pixel_size(&self) -> (f64, f64) {
        self.0.pixel_size()
    }

    #[getter]
    fn crs(&self) -> Option<PyCrs> {
        self.0.crs().map(PyCrs)
    }

    #[getter]
    fn bounds(&self) -> PyBounds {
        PyBounds(self.0.bounds())
    }

    pub fn __repr__(&self) -> String {
        let (x, y) = self.0.origin();
        let (pixel_width, pixel_height) = self.0.pixel_size();
        let crs = self.crs().map_or("None".into(), |crs| crs.__repr__());
        format!(
            "Grid({}, {}, origin=({x}, {y}), pixel_size=({pixel_width}, {pixel_height}), crs={crs})",
            self.0.width(),
            self.0.height()
        )
    }
}

#[pyclass(name = "Bounds", module = "geoai", frozen, eq)]
#[derive(Clone, Copy, PartialEq)]
pub struct PyBounds(Bounds);

#[pymethods]
impl PyBounds {
    #[getter]
    fn west(&self) -> f64 {
        self.0.west
    }

    #[getter]
    fn south(&self) -> f64 {
        self.0.south
    }

    #[getter]
    fn east(&self) -> f64 {
        self.0.east
    }

    #[getter]
    fn north(&self) -> f64 {
        self.0.north
    }

    fn __repr__(&self) -> String {
        let Bounds {
            west,
            south,
            east,
            north,
        } = self.0;
        format!("Bounds(west={west}, south={south}, east={east}, north={north})")
    }
}
