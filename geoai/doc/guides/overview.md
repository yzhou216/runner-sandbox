<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Overview

How the parts of geoai fit together, what happens when, and which guide to
read for each task.

## What geoai does

geoai reads single-band GeoTIFF rasters, computes new rasters from them pixel
by pixel, and writes the results as GeoTIFF files.  A hazard, such as the
built-in `earthquake`, is a named computation with named inputs.  geoai does
nothing else: maps, statistics beyond count, minimum, maximum, and mean,
reprojection, vector data, and other file formats are the work of numpy,
matplotlib, rasterio, geopandas, and similar libraries, which exchange
rasters with geoai through numpy arrays and files.  The `interop` guide shows
how.

## The objects

| Object | What it is | Made by |
| --- | --- | --- |
| `Layer` | Values that can be sampled anywhere | `read`, `constant`, `pixelwise` |
| `Expr` | Arithmetic on layers, not yet a layer | operators such as `pga * 2` |
| `Cond` | A comparison, true or false at each pixel | `pga < 50`, `missing(pga)` |
| `Raster` | Values computed on a grid, held in memory | `compute`, `evaluate`, `from_numpy` |
| `Grid` | Where pixels are: size, origin, pixel size, CRS | `Grid(...)`, `read_grid`, `.grid` |
| `Hazard` | A named computation with named inputs | a `Catalog`, or a definition |

A `Raster` is also a `Layer`, and a `Layer` is also an `Expr`, so a computed
result can feed further computations.

## A pipeline from start to end

```python
import geoai
from geoai import cond, missing, pixelwise

pga = geoai.read("pga.tif")                  # decodes the file now
classes = pixelwise(cond(                    # builds a layer, computes nothing
    (missing(pga), 0),
    (pga < 150, 1),
    (pga < 300, 2),
    else_=3,
))
result = classes.compute(dtype="u8")         # computes every pixel
print(result.grid.shape, result.stats())
geoai.write(result, "classes.tif", description="pga_class")
```

Work happens at three points only:

1. `read` decodes the whole file into memory.  Reading a large file takes
   time and memory before anything else happens; `read_grid` reads only the
   grid, without the pixels.
2. Operators and `pixelwise` build a description of the computation, which
   costs nothing however large the rasters are.
3. `compute` samples the layer at the center of every pixel of a grid, in
   parallel and without running Python code per pixel, and returns a
   `Raster`.  `Hazard.evaluate` does the same for a hazard.

`compute` uses the grid it is given, or else the grid of the layer, which is
that of the file it was read from or of the first input of `pixelwise` that
has one.  Any grid will do, including a window of the input or a coarser
grid; each output pixel takes the value of the input pixel under its center.
The `grids` guide explains the consequences.

## Missing values

A pixel is missing where a file holds its nodata value or a value that is
not a finite number, outside the grid of a raster, and wherever a
computation involves a missing value or does not give a finite number, such
as a division by zero.  `compute` raises an error naming a missing pixel
unless it is given a `nodata` value to write there.  Most surprises in
results come from missing values; the `expressions` guide gives the rules.

## Hazards

```python
import geoai

catalog = geoai.Catalog.load()
earthquake = catalog["earthquake"]
print(earthquake, earthquake.inputs)
classes = earthquake.evaluate(pga="pga.tif", land="land.tif")
```

The `hazards` guide covers finding and running hazards, and the
`defining-hazards` guide writing new ones.

## Which guide to read

| Task | Guide |
| --- | --- |
| Check input files, and fix those geoai cannot read | `inputs` |
| Choose the output grid, crop, change resolution, mix CRSs | `grids` |
| Write calculations, and handle missing values | `expressions` |
| Find and run hazards, and read their results | `hazards` |
| Write a hazard file | `defining-hazards` |
| Count, measure, map, and save results | `results` |
| Use numpy, rasterio, xarray, geopandas, or scipy with geoai | `interop` |
| Follow a complete workflow, such as exposure or zonal statistics | `recipes` |
| Understand an error or a result that looks wrong | `troubleshooting` |
| Look up a term | `glossary` |

Read a guide with `print(geoai.guide("NAME"))` or, from a shell,
`python -m geoai guide NAME`.  `help(geoai.NAME)` explains each function and
class.
