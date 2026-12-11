// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Hazards from Python: those of a catalog, written in Scheme, and those
//! whose body is a Python function.
//!
//! A Scheme body runs in an engine that only its own thread may use, so a
//! hazard raises an error when used from any thread but the one that created
//! it.

use std::{
    collections::BTreeMap,
    mem::ManuallyDrop,
    path::PathBuf,
    sync::Arc,
    thread::{self, ThreadId},
};

use anyhow::{Context, bail};
use geoai::{
    catalog::{self, Catalog},
    format,
    geo::{Grid, Layer},
    hazard::{Body, Hazard, Input, Kind, SampleType, Value},
    raster::Raster,
};
use pyo3::{
    exceptions::{PyKeyError, PyTypeError},
    prelude::*,
    types::{PyDict, PyTuple},
};

use crate::{
    error::{GeoaiError, Result},
    expr::Expr,
    grid::PyGrid,
    io::{self, FileLocation},
    layer::PyLayer,
    raster::{Data, PyRaster},
};

/// Named input of a hazard, of kind `"raster"` or `"number"`.
#[pyclass(name = "Input", module = "geoai", frozen, eq, from_py_object)]
#[derive(Clone, PartialEq)]
pub struct PyInput(Input);

#[pymethods]
impl PyInput {
    #[new]
    #[pyo3(signature = (name, kind = "raster", *, optional = false))]
    fn new(name: String, kind: &str, optional: bool) -> Result<Self> {
        Ok(Self(Input {
            name,
            kind: kind.parse()?,
            optional,
        }))
    }

    #[getter]
    fn name(&self) -> &str {
        &self.0.name
    }

    #[getter]
    fn kind(&self) -> String {
        self.0.kind.to_string()
    }

    /// Whether the input may be left unbound.
    #[getter]
    fn optional(&self) -> bool {
        self.0.optional
    }

    fn __repr__(&self) -> String {
        let Input {
            name,
            kind,
            optional,
        } = &self.0;
        let optional = if *optional { "True" } else { "False" };
        format!("Input({name:?}, \"{kind}\", optional={optional})")
    }
}

/// Hazard: a raster computed from named inputs.
#[pyclass(name = "Hazard", module = "geoai", frozen)]
pub struct PyHazard {
    hazard: ThreadBound<Hazard>,
    /// Where the hazard was defined, or None for a Python function.
    source: Option<String>,
}

#[pymethods]
impl PyHazard {
    /// Hazard named `name` computed by `function` from `inputs`.
    ///
    /// `function` is called once per evaluation with one argument per input,
    /// a layer, a number, or None for an unbound optional input, and returns
    /// a layer or an expression.  It runs no code per pixel.
    #[staticmethod]
    #[pyo3(signature = (function, *, name, inputs, r#type = "f32", description = None, nodata = None))]
    fn define(
        function: Py<PyAny>,
        name: &str,
        inputs: Vec<Bound<'_, PyAny>>,
        r#type: &str,
        description: Option<String>,
        nodata: Option<f64>,
    ) -> Result<Self> {
        let inputs = inputs
            .iter()
            .map(|input| {
                if let Ok(name) = input.extract::<String>() {
                    return Ok(Input {
                        name,
                        kind: Kind::Raster,
                        optional: false,
                    });
                }
                Ok(input
                    .extract::<PyInput>()
                    .map_err(|_| {
                        PyTypeError::new_err(format!(
                            "expected an input name or an Input, found {input}"
                        ))
                    })?
                    .0)
            })
            .collect::<Result<_>>()?;
        let define = || -> anyhow::Result<Hazard> {
            let body = Box::new(PyBody { function });
            Hazard::new(name, inputs, r#type.parse()?, description, nodata, body)
        };
        Ok(Self {
            hazard: ThreadBound::new(define().with_context(|| format!("in hazard `{name}`"))?),
            source: None,
        })
    }

    #[getter]
    fn name(&self) -> PyResult<&str> {
        Ok(self.hazard.get()?.name())
    }

    #[getter]
    fn inputs(&self) -> PyResult<Vec<PyInput>> {
        let inputs = self.hazard.get()?.inputs();
        Ok(inputs.iter().cloned().map(PyInput).collect())
    }

    /// Sample type of the output, `"u8"` or `"f32"`.
    #[getter]
    fn r#type(&self) -> PyResult<String> {
        Ok(self.hazard.get()?.sample_type().to_string())
    }

    /// Band description of the output, the hazard name unless declared.
    #[getter]
    fn description(&self) -> PyResult<&str> {
        Ok(self.hazard.get()?.description())
    }

    #[getter]
    fn nodata(&self) -> PyResult<Option<f64>> {
        Ok(self.hazard.get()?.nodata())
    }

    /// File that defined the hazard, `"built-in"`, or None for a hazard
    /// defined in Python.
    #[getter]
    fn source(&self) -> Option<&str> {
        self.source.as_deref()
    }

    /// Compute the hazard at every pixel of `grid` from `inputs`, each a
    /// layer, a raster file's path, or a number, according to its kind.
    ///
    /// The grid is that of the first raster input by default.
    #[pyo3(signature = (grid = None, /, **inputs))]
    fn evaluate<'py>(
        &self,
        py: Python<'py>,
        grid: Option<PyGrid>,
        inputs: Option<&Bound<'py, PyDict>>,
    ) -> Result<Bound<'py, PyRaster>> {
        let hazard = self.hazard.get()?;
        let (grid, values) = arguments(hazard, grid, inputs)?;
        let data = match hazard.sample_type() {
            SampleType::U8 => Data::U8(Arc::new(hazard.evaluate_with(
                grid,
                &values,
                |grid, layer, nodata| py.detach(|| Raster::from_layer(grid, layer, nodata)),
            )?)),
            SampleType::F32 => Data::F32(Arc::new(hazard.evaluate_with(
                grid,
                &values,
                |grid, layer, nodata| py.detach(|| Raster::from_layer(grid, layer, nodata)),
            )?)),
        };
        Ok(PyRaster::create(py, data)?)
    }

    /// Compute the hazard as `evaluate` does, but write it to `path`, whose
    /// extension names the format, with the description of the hazard as
    /// its band description.
    ///
    /// The hazard is computed a band of rows at a time as it is written, so
    /// it may be of any size, and the file replaces any at `path` only once
    /// complete, so an input may be read from that file.
    #[pyo3(signature = (path, grid = None, /, **inputs))]
    fn evaluate_to<'py>(
        &self,
        py: Python<'py>,
        path: FileLocation,
        grid: Option<PyGrid>,
        inputs: Option<&Bound<'py, PyDict>>,
    ) -> Result<()> {
        let FileLocation(location) = path;
        let hazard = self.hazard.get()?;
        // Checking first saves reading inputs for a file that cannot be written
        format::check_writable(&location)?;
        let (grid, values) = arguments(hazard, grid, inputs)?;
        let description = hazard.description();
        match hazard.sample_type() {
            SampleType::U8 => {
                hazard.evaluate_with(grid, &values, |grid, layer, nodata: Option<u8>| {
                    py.detach(|| format::write_layer(grid, layer, nodata, description, &location))
                })
            }
            SampleType::F32 => {
                hazard.evaluate_with(grid, &values, |grid, layer, nodata: Option<f32>| {
                    py.detach(|| format::write_layer(grid, layer, nodata, description, &location))
                })
            }
        }?;
        Ok(())
    }

    fn __repr__(&self) -> PyResult<String> {
        let hazard = self.hazard.get()?;
        let inputs: Vec<_> = hazard.inputs().iter().map(ToString::to_string).collect();
        Ok(format!("<Hazard {} {}>", hazard.name(), inputs.join(" ")))
    }
}

/// Value that only the thread that created it may use, raising an error on
/// any other.  Should its Python object be freed on another thread, the value
/// is leaked rather than dropped there.
struct ThreadBound<T> {
    thread: ThreadId,
    value: ManuallyDrop<T>,
}

// SAFETY: the value is only reached and dropped on the thread that created it
unsafe impl<T> Send for ThreadBound<T> {}
unsafe impl<T> Sync for ThreadBound<T> {}

impl<T> ThreadBound<T> {
    fn new(value: T) -> Self {
        Self {
            thread: thread::current().id(),
            value: ManuallyDrop::new(value),
        }
    }

    fn get(&self) -> PyResult<&T> {
        if thread::current().id() == self.thread {
            Ok(&self.value)
        } else {
            Err(GeoaiError::new_err(
                "a hazard can only be used from the thread that created it",
            ))
        }
    }
}

impl<T> Drop for ThreadBound<T> {
    fn drop(&mut self) {
        if thread::current().id() == self.thread {
            // SAFETY: the value is never reached again
            unsafe { ManuallyDrop::drop(&mut self.value) }
        }
    }
}

/// Grid and values of the inputs of `hazard` given as `inputs`, by name, to
/// compute it on `grid`, or else on the grid of its first raster input.
fn arguments(
    hazard: &Hazard,
    grid: Option<PyGrid>,
    inputs: Option<&Bound<'_, PyDict>>,
) -> Result<(Grid, Vec<Option<Value>>)> {
    let bindings = inputs
        .into_iter()
        .flatten()
        .map(|(name, value)| Ok((name.extract::<String>()?, value)))
        .collect::<PyResult<Vec<_>>>()?;
    let ordered = hazard.bind(&bindings)?;
    let mut grids = Vec::new();
    let values = hazard
        .inputs()
        .iter()
        .zip(ordered)
        .map(|(input, value)| {
            value
                .map(|value| {
                    let (value, grid) = value_of(input.kind, value)
                        .with_context(|| format!("invalid value for input `{}`", input.name))?;
                    grids.extend(grid);
                    Ok(value)
                })
                .transpose()
        })
        .collect::<anyhow::Result<Vec<_>>>()?;
    let grid = grid
        .map(|grid| grid.0)
        .or(grids.first().copied())
        .context("no raster input to take the output grid from; pass the grid")?;
    Ok((grid, values))
}

/// Value of kind `kind` given as `object`, with the grid of a raster.
fn value_of(kind: Kind, object: &Bound<'_, PyAny>) -> anyhow::Result<(Value, Option<Grid>)> {
    Ok(match kind {
        Kind::Raster => {
            if let Ok(layer) = object.cast::<PyLayer>() {
                let layer = layer.get();
                (Value::Raster(Arc::clone(&layer.layer)), layer.grid)
            } else if let Some(location) = io::location(object) {
                let location = location?;
                let (grid, layer) = object
                    .py()
                    .detach(|| format::read_layer_with_grid(&location))?;
                (Value::Raster(layer), Some(grid))
            } else {
                bail!("expected a layer or the path or URL of a raster file, found {object}")
            }
        }
        Kind::Number => match object.extract::<f64>() {
            Ok(number) if number.is_finite() => (Value::Number(number), None),
            _ => bail!("expected a finite number, found {object}"),
        },
    })
}

/// Body of a hazard written as a Python function, which returns a layer or
/// an expression.
struct PyBody {
    function: Py<PyAny>,
}

impl Body for PyBody {
    fn compute(&self, values: &[Option<Value>]) -> anyhow::Result<Arc<dyn Layer>> {
        Python::attach(|py| {
            let arguments = values
                .iter()
                .map(|value| {
                    Ok(match value {
                        Some(Value::Raster(layer)) => {
                            PyLayer::create(py, Arc::clone(layer), None)?.into_any()
                        }
                        Some(Value::Number(number)) => number.into_pyobject(py)?.into_any(),
                        None => py.None().into_bound(py),
                    })
                })
                .collect::<PyResult<Vec<_>>>()?;
            let result = self.function.bind(py).call1(PyTuple::new(py, arguments)?)?;
            if let Ok(layer) = result.cast::<PyLayer>() {
                Ok(Arc::clone(&layer.get().layer))
            } else if result.is_instance_of::<Expr>() {
                let layer = crate::expr::pixelwise(&result, None).map_err(PyErr::from)?;
                Ok(Arc::clone(&layer.get().layer))
            } else {
                bail!("expected the body to return a layer or an expression, found {result}")
            }
        })
    }
}

/// Hazards by name: the built-in ones, those of the user directory, and
/// those of further files.
#[pyclass(name = "Catalog", module = "geoai")]
pub struct PyCatalog {
    hazards: BTreeMap<String, Py<PyHazard>>,
}

#[pymethods]
impl PyCatalog {
    /// Catalog with no hazards.
    #[new]
    fn new() -> Self {
        Self {
            hazards: BTreeMap::new(),
        }
    }

    /// Catalog of the built-in hazards, then those of the user directory if
    /// `user`, then those at `paths`, each a Scheme file or a directory of
    /// `.scm` files, as the `geoai` command loads them.  A hazard replaces
    /// any loaded earlier under the same name.
    #[staticmethod]
    #[pyo3(signature = (paths = Vec::new(), *, user = true))]
    fn load(py: Python<'_>, paths: Vec<PathBuf>, user: bool) -> Result<Self> {
        let user_directory =
            catalog::user_directory().filter(|directory| user && directory.is_dir());
        let catalog = user_directory
            .iter()
            .chain(&paths)
            .try_fold(Catalog::builtin()?, |catalog, path| catalog.with_path(path))?;
        let hazards = catalog
            .into_entries()
            .map(|entry| {
                let name = entry.hazard.name().to_owned();
                let hazard = PyHazard {
                    hazard: ThreadBound::new(entry.hazard),
                    source: Some(entry.source.to_string()),
                };
                Ok((name, Py::new(py, hazard)?))
            })
            .collect::<PyResult<_>>()?;
        Ok(Self { hazards })
    }

    /// Catalog of the hazards built into geoai.
    #[staticmethod]
    fn builtin(py: Python<'_>) -> Result<Self> {
        Self::load(py, Vec::new(), false)
    }

    /// Add `hazard`, replacing any of the same name.
    fn add(&mut self, hazard: Bound<'_, PyHazard>) -> PyResult<()> {
        let name = hazard.get().hazard.get()?.name().to_owned();
        self.hazards.insert(name, hazard.unbind());
        Ok(())
    }

    fn __getitem__(&self, py: Python<'_>, name: &str) -> PyResult<Py<PyHazard>> {
        self.hazards
            .get(name)
            .map(|hazard| hazard.clone_ref(py))
            .ok_or_else(|| PyKeyError::new_err(format!("unknown hazard `{name}`")))
    }

    fn __contains__(&self, name: &str) -> bool {
        self.hazards.contains_key(name)
    }

    fn __len__(&self) -> usize {
        self.hazards.len()
    }

    /// Names of the hazards, in order.
    fn __iter__(&self, py: Python<'_>) -> PyResult<Py<PyAny>> {
        let names: Vec<&String> = self.hazards.keys().collect();
        Ok(names.into_pyobject(py)?.try_iter()?.into_any().unbind())
    }

    fn __repr__(&self) -> String {
        let names: Vec<&str> = self.hazards.keys().map(String::as_str).collect();
        format!("<Catalog {}>", names.join(" "))
    }
}
