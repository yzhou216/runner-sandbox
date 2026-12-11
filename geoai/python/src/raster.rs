// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::{mem, sync::Arc};

use anyhow::ensure;
use geoai::{
    geo::{Grid, Layer},
    hazard::SampleType,
    memory,
    raster::{Raster, Stats},
};
use num_traits::FromPrimitive;
use numpy::{PyArray1, PyArrayMethods, PyReadonlyArray2, PyUntypedArrayMethods};
use pyo3::{IntoPyObjectExt, exceptions::PyTypeError, prelude::*};

use crate::{error::Result, grid::PyGrid, layer::PyLayer};

/// Raster held in memory, of one of the sample types that can be written.
#[derive(Clone)]
pub enum Data {
    U8(Arc<Raster<u8>>),
    F32(Arc<Raster<f32>>),
}

/// `$body` with `$raster` bound to the raster of `$data`, whatever its type.
macro_rules! with_raster {
    ($data:expr, $raster:ident => $body:expr) => {
        match $data {
            $crate::raster::Data::U8($raster) => $body,
            $crate::raster::Data::F32($raster) => $body,
        }
    };
}
pub(crate) use with_raster;

impl Data {
    fn layer(&self) -> Arc<dyn Layer> {
        with_raster!(self, raster => Arc::clone(raster) as Arc<dyn Layer>)
    }

    fn grid(&self) -> Grid {
        with_raster!(self, raster => *raster.grid())
    }

    fn sample_type(&self) -> SampleType {
        match self {
            Self::U8(_) => SampleType::U8,
            Self::F32(_) => SampleType::F32,
        }
    }
}

/// Raster held in memory, a computed result or an array from numpy.  A raster
/// is a layer too, so it can feed further computations.
#[pyclass(name = "Raster", module = "geoai", frozen, extends = PyLayer)]
pub struct PyRaster {
    pub data: Data,
}

impl PyRaster {
    pub fn create(py: Python<'_>, data: Data) -> PyResult<Bound<'_, Self>> {
        let initializer =
            PyLayer::initializer(data.layer(), Some(data.grid())).add_subclass(Self { data });
        Bound::new(py, initializer)
    }
}

#[pymethods]
impl PyRaster {
    /// Raster of `array`, a 2-D numpy array of `uint8` or `float32` with one
    /// row per row of `grid`, in which `nodata` marks missing values.  The
    /// raster holds a copy of the array, which must fit in the memory budget.
    #[staticmethod]
    #[pyo3(signature = (array, grid, nodata = None))]
    fn from_numpy<'py>(
        array: &Bound<'py, PyAny>,
        grid: PyGrid,
        nodata: Option<f64>,
    ) -> Result<Bound<'py, Self>> {
        let grid = grid.0;
        let data = if let Ok(array) = array.extract::<PyReadonlyArray2<'_, u8>>() {
            Data::U8(Arc::new(raster(&array, grid, nodata, SampleType::U8)?))
        } else if let Ok(array) = array.extract::<PyReadonlyArray2<'_, f32>>() {
            Data::F32(Arc::new(raster(&array, grid, nodata, SampleType::F32)?))
        } else {
            let found = match (array.getattr("dtype"), array.getattr("ndim")) {
                (Ok(dtype), Ok(ndim)) => format!("a {ndim}-D array of {dtype}"),
                _ => array.get_type().name()?.to_string(),
            };
            Err(PyTypeError::new_err(format!(
                "expected a 2-D numpy array of uint8 or float32, found {found}"
            )))?
        };
        Ok(Self::create(array.py(), data)?)
    }

    #[getter]
    fn grid(&self) -> PyGrid {
        PyGrid(self.data.grid())
    }

    /// Sample type, `"u8"` or `"f32"`.
    #[getter]
    fn dtype(&self) -> String {
        self.data.sample_type().to_string()
    }

    /// Value that marks missing samples, if any.
    #[getter]
    fn nodata(&self, py: Python<'_>) -> PyResult<Option<Py<PyAny>>> {
        with_raster!(&self.data, raster => raster.nodata().map(|nodata| nodata.into_py_any(py)).transpose())
    }

    /// Statistics over the valid samples, or None if there are none.
    fn stats(&self) -> Option<PyStats> {
        with_raster!(&self.data, raster => raster.stats()).map(PyStats)
    }

    /// Samples as a new 2-D numpy array of shape `(height, width)`, nodata
    /// included, which must fit in the memory budget together with the
    /// raster.
    fn to_numpy<'py>(&self, py: Python<'py>) -> Result<Bound<'py, PyAny>> {
        let grid = self.data.grid();
        let shape = [grid.height() as usize, grid.width() as usize];
        with_raster!(&self.data, raster => {
            let bytes = 2 * mem::size_of_val(raster.data()) as u64;
            memory::ensure_fits(bytes, "the raster with its numpy copy")?;
            Ok(PyArray1::from_slice(py, raster.data()).reshape(shape)?.into_any())
        })
    }

    fn __repr__(&self, py: Python<'_>) -> PyResult<String> {
        let nodata = match self.nodata(py)? {
            Some(nodata) => nodata.bind(py).repr()?.to_string(),
            None => "None".to_owned(),
        };
        Ok(format!(
            "<Raster {} on {}, nodata={nodata}>",
            self.dtype(),
            self.grid().__repr__()
        ))
    }
}

/// Raster of the samples of `array` on `grid`, which must have its shape,
/// copied into memory, where the copy must fit in the memory budget.
fn raster<T>(
    array: &PyReadonlyArray2<'_, T>,
    grid: Grid,
    nodata: Option<f64>,
    sample_type: SampleType,
) -> anyhow::Result<Raster<T>>
where
    T: numpy::Element + Copy + PartialEq + FromPrimitive,
{
    let shape = array.shape();
    ensure!(
        shape == [grid.height() as usize, grid.width() as usize],
        "array has shape ({}, {}), but the grid has {} rows of {} pixels",
        shape[0],
        shape[1],
        grid.height(),
        grid.width()
    );
    check_nodata(nodata, sample_type)?;
    memory::ensure_fits((array.len() * mem::size_of::<T>()) as u64, "the raster")?;
    let data = array.as_array().iter().copied().collect();
    Ok(Raster::new(grid, data)?.with_nodata(nodata.and_then(T::from_f64)))
}

/// Ensure that `nodata`, if any, can be a sample of type `sample_type`.
pub fn check_nodata(nodata: Option<f64>, sample_type: SampleType) -> anyhow::Result<()> {
    if let Some(nodata) = nodata {
        ensure!(
            sample_type.can_hold(nodata),
            "nodata {nodata} does not fit in {sample_type}"
        );
    }
    Ok(())
}

/// Statistics over the valid samples of a raster.
#[pyclass(name = "Stats", module = "geoai", frozen)]
pub struct PyStats(Stats);

#[pymethods]
impl PyStats {
    #[getter]
    fn count(&self) -> usize {
        self.0.count
    }

    #[getter]
    fn min(&self) -> f64 {
        self.0.min
    }

    #[getter]
    fn max(&self) -> f64 {
        self.0.max
    }

    #[getter]
    fn mean(&self) -> f64 {
        self.0.mean
    }

    fn __repr__(&self) -> String {
        let Stats {
            count,
            min,
            max,
            mean,
        } = self.0;
        format!("Stats(count={count}, min={min}, max={max}, mean={mean})")
    }
}
