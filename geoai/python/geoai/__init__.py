# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Geospatial hazard processing.

Pipelines are built from lazy layers: rasters read from files, constants,
and layers that ``pixelwise`` computes from an expression over other layers.
Operators on layers build those expressions, so nothing is computed until
``Layer.compute`` samples a layer at every pixel of a grid into a raster in
memory, or ``write`` samples it into a file, in parallel and without running
Python code per pixel::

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
    geoai.write(classes, "earthquake.tif", dtype="u8")

Hazards written in Scheme are available from a ``Catalog``, and hazards can
also be written in Python with the ``hazard`` decorator.  ``Hazard.evaluate``
computes a hazard into a raster in memory, and ``Hazard.evaluate_to`` into
a file.

geoai may use the memory that the ``GEOAI_MAX_MEMORY`` environment variable
gives, such as ``16GB``, and otherwise half the memory available.  ``read``
decodes a large file a tile at a time as it is sampled, and ``write`` and
``Hazard.evaluate_to`` compute a band of rows at a time as they write, so
files of any size can be read and written.  A raster in memory, or its copy
to numpy, that would need more raises ``MemoryLimitError`` instead.

Places come from longitude and latitude through ``Crs.from_lonlat``, and
zones such as provinces from GeoJSON polygons through ``zones``, a layer
like any other.

``help(geoai.NAME)`` explains each name, and ``guide()`` lists the guides,
which explain topics that span several names.  From a shell,
``python -m geoai`` prints an overview and ``python -m geoai skill`` the
instructions for AI agents.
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
    guide,
    if_,
    maximum,
    minimum,
    missing,
    pixelwise,
    read,
    read_grid,
    write,
)
from ._zones import zones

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
    "MemoryLimitError",
    "Raster",
    "Stats",
    "cond",
    "constant",
    "guide",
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
    "zones",
]

# Point Steel, which runs the hazards written in Scheme, at geoai's cache, as
# the geoai command does, unless the user already has
_steel_home = _geoai._default_steel_home()
if _steel_home is not None:
    os.environ.setdefault("STEEL_HOME", str(_steel_home))


class MemoryLimitError(GeoaiError, MemoryError):
    """Error of a computation or copy that would need more memory than geoai
    may use, raised before the memory is allocated.

    geoai may use the memory that the ``GEOAI_MAX_MEMORY`` environment
    variable gives, such as ``16GB`` or ``2GiB``, and otherwise half the memory
    available.  The message says how much was needed and what to do instead.
    """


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
