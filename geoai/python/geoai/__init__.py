# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Geospatial hazard processing.

Pipelines are built from lazy layers: rasters read from files, constants,
and layers that ``pixelwise`` computes from an expression over other layers.
Operators on layers build those expressions, so nothing is computed until
``Layer.compute`` samples a layer at every pixel of a grid, in parallel and
without running Python code per pixel::

    import geoai
    from geoai import cond, missing, pixelwise

    pga = geoai.read("PGA_250y.tif")
    classes = pixelwise(cond(
        (missing(pga), 0),
        (pga < 50, 2),
        (pga < 150, 3),
        (pga < 300, 4),
        else_=5,
    ))
    geoai.write(classes.compute(dtype="u8"), "earthquake.tif")

Hazards written in Scheme are available from a ``Catalog``, and hazards can
also be written in Python with the ``hazard`` decorator.
"""

import inspect
import os

from . import _geoai
from ._geoai import (
    Bounds,
    Catalog,
    Cond,
    Crs,
    Expr,
    GeoaiError,
    Grid,
    Hazard,
    Input,
    Layer,
    Raster,
    Stats,
    cond,
    constant,
    if_,
    maximum,
    minimum,
    missing,
    pixelwise,
    read,
    read_grid,
    write,
)

__all__ = [
    "Bounds",
    "Catalog",
    "Cond",
    "Crs",
    "Expr",
    "GeoaiError",
    "Grid",
    "Hazard",
    "Input",
    "Layer",
    "Raster",
    "Stats",
    "cond",
    "constant",
    "hazard",
    "if_",
    "maximum",
    "minimum",
    "missing",
    "optional",
    "pixelwise",
    "read",
    "read_grid",
    "write",
]

# Point Steel, which runs the hazards written in Scheme, at geoai's cache, as
# the geoai command does, unless the user already has
_steel_home = _geoai._default_steel_home()
if _steel_home is not None:
    os.environ.setdefault("STEEL_HOME", str(_steel_home))


def optional(name, kind="raster"):
    """Input of a hazard that may be left unbound."""
    return Input(name, kind, optional=True)


def hazard(
    function=None,
    *,
    name=None,
    inputs=None,
    type="f32",
    description=None,
    nodata=None,
):
    """Define a hazard computed by the decorated function.

    The function is called once each time the hazard is evaluated, with one
    argument per input in order: a layer, a number, or None for an unbound
    optional input.  It returns a layer or an expression, which is then
    computed at every pixel without running Python code.

    The hazard takes the name of the function unless ``name`` is given.
    ``inputs`` lists input names and ``Input`` objects, such as those that
    ``optional`` makes.  By default each parameter of the function is a raster
    input, optional if the parameter has a default value::

        @geoai.hazard(type="u8", inputs=["pga", optional("land")])
        def earthquake(pga, land):
            return cond((missing(pga), if_(missing(land), 0, 1)), else_=2)
    """

    def define(function):
        return Hazard.define(
            function,
            name=function.__name__ if name is None else name,
            inputs=_inputs(function) if inputs is None else inputs,
            type=type,
            description=description,
            nodata=nodata,
        )

    return define if function is None else define(function)


def _inputs(function):
    """Raster inputs named after the parameters of ``function``."""
    inputs = []
    for parameter in inspect.signature(function).parameters.values():
        if parameter.kind not in (
            parameter.POSITIONAL_ONLY,
            parameter.POSITIONAL_OR_KEYWORD,
        ):
            raise TypeError(
                f"parameter {parameter.name!r} cannot be an input; pass inputs"
            )
        has_default = parameter.default is not parameter.empty
        inputs.append(Input(parameter.name, optional=has_default))
    return inputs
