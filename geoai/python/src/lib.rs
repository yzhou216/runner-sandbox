// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Python bindings of geoai, a front end beside the Scheme one of
//! [`geoai::script`].
//!
//! The objects wrap those of geoai and keep their laziness: layers are
//! sampled only by `compute`, and operators on layers build expressions that
//! `pixelwise` turns into a single [`geoai::pixelwise::Pixelwise`] layer.  No
//! Python code runs per pixel, so the sampling runs in parallel without the
//! GIL.

mod error;
mod expr;
mod grid;
mod guide;
mod hazard;
mod io;
mod layer;
mod raster;

use std::path::PathBuf;

use pyo3::prelude::*;

#[pymodule]
fn _geoai(module: &Bound<'_, PyModule>) -> PyResult<()> {
    let py = module.py();
    module.add("GeoaiError", py.get_type::<error::GeoaiError>())?;
    module.add_class::<grid::PyCrs>()?;
    module.add_class::<grid::PyGrid>()?;
    module.add_class::<grid::PyBounds>()?;
    module.add_class::<expr::Expr>()?;
    module.add_class::<expr::Cond>()?;
    module.add_class::<layer::PyLayer>()?;
    module.add_class::<raster::PyRaster>()?;
    module.add_class::<raster::PyStats>()?;
    module.add_class::<hazard::PyInput>()?;
    module.add_class::<hazard::PyHazard>()?;
    module.add_class::<hazard::PyCatalog>()?;
    module.add_function(wrap_pyfunction!(io::read, module)?)?;
    module.add_function(wrap_pyfunction!(io::read_grid, module)?)?;
    module.add_function(wrap_pyfunction!(io::write, module)?)?;
    module.add_function(wrap_pyfunction!(layer::constant, module)?)?;
    module.add_function(wrap_pyfunction!(layer::zones, module)?)?;
    module.add_function(wrap_pyfunction!(io::header, module)?)?;
    module.add_function(wrap_pyfunction!(expr::pixelwise, module)?)?;
    module.add_function(wrap_pyfunction!(expr::minimum, module)?)?;
    module.add_function(wrap_pyfunction!(expr::maximum, module)?)?;
    module.add_function(wrap_pyfunction!(expr::missing, module)?)?;
    module.add_function(wrap_pyfunction!(expr::if_, module)?)?;
    module.add_function(wrap_pyfunction!(expr::cond, module)?)?;
    module.add_function(wrap_pyfunction!(guide::guide, module)?)?;
    module.add_function(wrap_pyfunction!(default_steel_home, module)?)?;
    Ok(())
}

/// Directory in geoai's cache for Steel, which would otherwise create a home
/// of its own among the user's data, as the `geoai` command also avoids.
#[pyfunction]
#[pyo3(name = "_default_steel_home")]
fn default_steel_home() -> Option<PathBuf> {
    dirs::cache_dir().map(|cache| cache.join("geoai").join("steel"))
}
