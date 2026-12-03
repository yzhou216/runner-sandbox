<!--
SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Python

The `geoai` Python package builds pipelines from the same operations as the
`geoai` command: reading rasters, computing them pixel by pixel, running
hazards, and writing the results.  The [glossary](glossary.md) explains the
terms used here.

## Building

The package is built with [maturin](https://www.maturin.rs) from `python/`,
and needs Python 3.9 or later.  In a virtual environment:

```sh
pip install maturin numpy pytest
cd python
maturin develop --release
pytest tests
```

`nix build .#python` builds the package instead, and `nix flake check` runs
its tests.  numpy is needed only by `Raster.to_numpy` and `Raster.from_numpy`.

## Pipelines

A pipeline is a graph of layers that is computed only when asked.
`geoai.read` reads a raster file as a layer, and `geoai.constant` makes a
layer with one value everywhere.  A file is named by a path, or by a string
holding a URL such as `s3://bucket/flood.tif`, as [Storage](storage.md)
explains.  `layer.compute(grid, dtype="u8")` samples a
layer at the center of every pixel of a grid and returns a `Raster` held in
memory, which `geoai.write` writes to a file:

```python
import geoai
from geoai import cond, if_, missing, pixelwise

pga = geoai.read("tests/data/PGA_250y.tif")
classes = pixelwise(cond(
    (missing(pga), 0),
    (pga < 50, 2),
    (pga < 150, 3),
    (pga < 300, 4),
    else_=5,
))
geoai.write(classes.compute(pga.grid, dtype="u8"), "earthquake.tif",
            description="earthquake_class")
```

A layer read from a file, or computed from such layers, keeps the grid of
that file, so `compute` can also take no grid.  The sample type is `"u8"` or
`"f32"`, and `nodata` gives the value written where the layer has no data,
which is otherwise an error.  A raster is itself a layer, so it can feed
further computations.

`compute` runs in parallel and releases the GIL, so other Python threads run
meanwhile.  No Python code runs per pixel: per-pixel logic is either an
expression, as below, or computed with numpy and brought back with
`Raster.from_numpy(array, grid, nodata)`.  `raster.to_numpy()` returns the
samples as a 2-D array of shape `(height, width)`.

## Expressions

Operators on layers build an expression without computing anything, and
`pixelwise` turns the whole expression into a single layer, as `pixelwise`
does in Scheme.  Each input layer is then sampled once per pixel, however
often the expression uses it.

- `+`, `-`, `*`, and `/` apply to layers, expressions, and numbers.
  `minimum` and `maximum` take two or more operands.
- `<`, `<=`, `>`, `>=`, `==`, and `!=` compare them, giving a condition.
  `&`, `|`, and `~` combine conditions, and `missing(x)` holds where `x` has
  no data.
- `if_(condition, then, else_)` and
  `cond((condition, value), ..., else_=value)` choose a value.
- `None` stands for a value missing everywhere, such as an optional input
  that was not given.

Values follow the rules of `pixelwise` in Scheme: a missing operand makes
the result missing, as does a result that is not a finite number, and `&`,
`|`, and `cond` stop at the first operand that decides them.  Python's
`and`, `or`, `not`, and chained comparisons such as `0 < a < 1` cannot apply
at each pixel, so a condition raises `TypeError` where Python needs a single
truth value.  Write `(0 < a) & (a < 1)` instead.

`pixelwise` also accepts an expression written in Scheme, with a dict of the
layers, numbers, or `None` that its names stand for:

```python
layer = pixelwise({"pga": pga, "cap": 300}, "(min pga cap)")
```

## Hazards

A `Catalog` holds hazards by name.  `Catalog.load(paths)` loads the built-in
hazards, those of the user directory, and those at `paths`, in the order
described in [Hazards](hazards.md).  `Catalog.builtin()` loads only the
built-in ones.  `hazard.evaluate(grid, name=value, ...)` computes a hazard
from its inputs, each a layer, a raster file's path or URL, or a number, on the
grid of its first raster input if no grid is given:

```python
earthquake = geoai.Catalog.builtin()["earthquake"]
classes = earthquake.evaluate(pga="tests/data/PGA_250y.tif")
```

The `hazard` decorator defines a hazard in Python.  Like the body of a
Scheme hazard, the function runs once per evaluation, receives a layer, a
number, or `None` for each input, and returns a layer or an expression:

```python
from geoai import optional

@geoai.hazard(type="u8", inputs=["pga", optional("land")])
def earthquake(pga, land):
    return cond((missing(pga), if_(missing(land), 0, 1)), else_=2)
```

Without `inputs`, each parameter of the function is a raster input, optional
if it has a default value.  `catalog.add(hazard)` adds a hazard to a
catalog, replacing any of the same name.

A Scheme hazard runs in an engine that only one thread may use, so each
hazard can only be used from the thread that loaded or defined it.

## Errors

Errors of geoai raise `geoai.GeoaiError`, a subclass of `RuntimeError`,
whose message lists each cause, such as
`cannot read missing.tif: No such file or directory`.  An exception raised
by the body of a Python hazard is its `__cause__`.  Arguments of the wrong
Python type raise `TypeError`.
