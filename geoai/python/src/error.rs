// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use geoai::memory::MemoryLimit;
use pyo3::{
    create_exception, exceptions::PyRuntimeError, prelude::*, sync::PyOnceLock, types::PyType,
};

create_exception!(
    geoai,
    GeoaiError,
    PyRuntimeError,
    "Error of geoai, with each cause that led to it."
);

/// Error of geoai, raised as a [`GeoaiError`], or of Python, raised as it is.
pub enum Error {
    Geoai(anyhow::Error),
    Python(PyErr),
}

pub type Result<T> = std::result::Result<T, Error>;

impl From<anyhow::Error> for Error {
    fn from(error: anyhow::Error) -> Self {
        Self::Geoai(error)
    }
}

impl From<PyErr> for Error {
    fn from(error: PyErr) -> Self {
        Self::Python(error)
    }
}

/// A [`GeoaiError`] whose message is the error followed by its causes, and
/// whose `__cause__` is the Python exception among them, such as one raised
/// by the body of a hazard defined in Python.  An error caused by a
/// [`MemoryLimit`] is a `geoai.MemoryLimitError`, a subclass of both
/// [`GeoaiError`] and `MemoryError`, whose message says what to do instead.
impl From<Error> for PyErr {
    fn from(error: Error) -> Self {
        let error = match error {
            Error::Geoai(error) => error,
            Error::Python(error) => return error,
        };
        let message = format!("{error:#}");
        let limited = error
            .chain()
            .any(|cause| cause.downcast_ref::<MemoryLimit>().is_some());
        let exception = if limited {
            memory_limit_error(format!(
                "{message}: write the result to a file with geoai.write or \
                 Hazard.evaluate_to instead, or compute a window or a coarser grid"
            ))
        } else {
            GeoaiError::new_err(message)
        };
        if let Some(cause) = error
            .chain()
            .find_map(|cause| cause.downcast_ref::<PyErr>())
        {
            Python::attach(|py| exception.set_cause(py, Some(cause.clone_ref(py))));
        }
        exception
    }
}

/// A `geoai.MemoryLimitError` with `message`, a class that the Python package
/// defines, since a class of this crate can only have one base.  It is a
/// plain [`GeoaiError`] should the package not define it.
fn memory_limit_error(message: String) -> PyErr {
    static CLASS: PyOnceLock<Py<PyType>> = PyOnceLock::new();
    Python::attach(|py| match CLASS.import(py, "geoai", "MemoryLimitError") {
        Ok(class) => PyErr::from_type(class.clone(), message),
        Err(_) => GeoaiError::new_err(message),
    })
}
