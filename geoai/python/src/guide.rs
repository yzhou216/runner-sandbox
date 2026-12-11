// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::fmt::Write;

use pyo3::{exceptions::PyValueError, prelude::*};

/// Markdown text of the guide called `name`, or, if `name` is None, a list
/// of the guides with a line on what each covers.
///
/// The guides explain what the docstring of a single name cannot, such as
/// how the parts of a pipeline fit together.  They are built into geoai, so
/// they match the installed version.  An unknown name raises ``ValueError``
/// that lists the guides::
///
///     print(geoai.guide())
///     print(geoai.guide("glossary"))
///
/// ``python -m geoai guide NAME`` prints a guide from a shell.
#[pyfunction]
#[pyo3(signature = (name = None))]
pub fn guide(name: Option<&str>) -> PyResult<String> {
    let Some(name) = name else {
        let mut list = String::from(
            "Guides, read with geoai.guide(\"NAME\") or python -m geoai guide NAME:\n",
        );
        for name in geoai::guide::names() {
            let (title, sentence) =
                geoai::guide::summary(geoai::guide::get(name).unwrap_or_default());
            let _ = write!(list, "\n  {name}: {title}\n    {sentence}\n");
        }
        return Ok(list);
    };
    geoai::guide::get(name).map(str::to_owned).ok_or_else(|| {
        let names = geoai::guide::names().collect::<Vec<_>>().join(", ");
        PyValueError::new_err(format!("unknown guide `{name}`; the guides are {names}"))
    })
}
