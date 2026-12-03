// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use pyo3::{create_exception, exceptions::PyRuntimeError, prelude::*};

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
/// by the body of a hazard defined in Python.
impl From<Error> for PyErr {
    fn from(error: Error) -> Self {
        let error = match error {
            Error::Geoai(error) => error,
            Error::Python(error) => return error,
        };
        let exception = GeoaiError::new_err(format!("{error:#}"));
        if let Some(cause) = error
            .chain()
            .find_map(|cause| cause.downcast_ref::<PyErr>())
        {
            Python::attach(|py| exception.set_cause(py, Some(cause.clone_ref(py))));
        }
        exception
    }
}
