<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Start

What geoai does and does not do, what else is installed beside it, how its
objects fit together, and which guide to read for each task.

## What geoai does

geoai reads single-band GeoTIFF rasters of any size, samples them at
points, computes new rasters from them pixel by pixel, and writes the
results as GeoTIFF files of 8-bit integers (`u8`) or 32-bit floats (`f32`).
A hazard, such as the built-in `earthquake`, is a named computation with
named inputs.  For places, it converts longitude and latitude to a layer's
CRS (`Crs.from_lonlat`) and turns GeoJSON polygons, such as provinces, into
a layer of zone numbers (`zones`).

It does not:

- reproject rasters from one CRS to another;
- apply the scale and offset that GDAL declares for some integer files, so
  it reads the stored integers: 5000 where the source means 0.5;
- write other sample types, such as 16-bit integers;
- read or write vector files other than GeoJSON polygons, or draw maps.

## What is installed

geoai's Python holds geoai, numpy, and matplotlib, with pillow.  It does not
hold rasterio, GDAL, pandas, geopandas, shapely, pyproj, scipy, or xarray:
an import of any of them fails.  Use numpy for arrays, the `csv` and `json`
modules for tables and GeoJSON, and matplotlib for maps.  Install anything
else only when the user agrees; the `interop` guide shows what each would
add.

## The objects

| Object | What it is | Made by | Gives numpy? |
| --- | --- | --- | --- |
| `Layer` | Values that can be sampled anywhere | `read`, `constant`, `pixelwise`, `zones` | No: `compute` it first |
| `Raster` | Values computed on a grid, in memory | `compute`, `evaluate`, `Raster.from_numpy` | `to_numpy()` |
| `Expr` | Arithmetic on layers, not yet a layer | operators such as `pga * 2` | No |
| `Cond` | A comparison, true or false at each pixel | `pga < 50`, `missing(pga)` | No |
| `Grid` | Where pixels are: size, origin, pixel size, CRS | `Grid(...)`, `read_grid`, `.grid` | No |
| `Hazard` | A named computation with named inputs | a `Catalog`, or a definition | No |

`read` returns a `Layer`, not an array: `geoai.read(path).to_numpy()` fails
with `AttributeError`.  A `Raster` is also a `Layer`, and a `Layer` is also
an `Expr`, so a computed result can feed further computations.

## When the work happens

1. `read` reads the file's header.  A file small next to the memory budget
   is decoded now; a larger one is decoded a tile at a time, wherever it is
   sampled, so `read` is quick for a file of any size.
2. Operators, `pixelwise`, and `zones` describe a computation, which costs
   nothing however large the rasters are.
3. `compute(grid)` samples the layer at the center of every pixel of `grid`,
   in parallel, into a `Raster` in memory.  Only that grid is computed: a
   coarse grid or a window of a huge file is quick.  A result too large for
   the budget raises `MemoryLimitError` before anything is allocated.
   `write` and `Hazard.evaluate_to` instead compute a band of rows at a
   time as they write, so a file of any size can be written.

The `large-files` guide shows how to work with files of billions of pixels.

## A pipeline from start to end

```python
import numpy as np
import geoai
from geoai import cond, missing, pixelwise

pga = geoai.read("pga.tif")                  # a Layer: nothing decoded yet
print(pga.grid, pga.grid.width * pga.grid.height, "pixels")
classes = pixelwise(cond(                    # describes, computes nothing
    (missing(pga), 0),
    (pga < 150, 1),
    (pga < 300, 2),
    else_=3,
))
result = classes.compute(dtype="u8")         # a Raster: every pixel now
print(np.bincount(result.to_numpy().ravel(), minlength=4))
geoai.write(classes, "classes.tif", dtype="u8", description="pga_class")
```

`compute` needs no `nodata` here only because `cond` turns missing pixels
into class 0.  A layer with missing pixels, such as `pga` itself, raises an
error unless given a value to write there: `pga.compute(nodata=-9999)`, or
`nodata=float("nan")` for `f32`.  `write` takes `dtype` and `nodata` for a
layer, as here, which it computes as it writes; a `Raster` already has
them, and is written as it is.

Before such a run, describe the inputs with `python -m geoai check FILE ...`,
as the `inputs` guide explains.

## Which guide to read

| Task | Guide |
| --- | --- |
| Check input files: units, nodata, scale, what a layer means | `inputs` |
| Work with a file too large to hold: views, windows, bands | `large-files` |
| Choose the output grid, crop, change resolution, compare CRSs | `grids` |
| Write calculations, and handle missing values | `expressions` |
| Find, run, or write hazards | `hazards` |
| Values at sites, provinces or districts, clipping to an area | `zones` |
| Follow a workflow: class areas, exposure, indices, scenarios | `recipes` |
| Count, measure, map, save, and report results | `reporting` |
| Use rasterio, geopandas, pandas, or scipy, when installed | `interop` |
| Understand an error or a result that looks wrong | `troubleshooting` |

Read a guide with `python -m geoai guide NAME`, and a function or class with
`help(geoai.NAME)`.

## Terms

- **CRS**: what coordinates mean on the Earth, identified by an EPSG code:
  EPSG:4326 is longitude and latitude in degrees; EPSG:32647 is meters east
  and north in UTM zone 47N.
- **Nodata**: a value that a file stores in pixels without data, such as
  -9999 or 65535.
- **Missing**: a pixel without a value: nodata, not a finite number, outside
  a raster, or computed from a missing value.
- **Pixel center**: the middle of a pixel, where geoai samples every input
  to compute that pixel.
- **Layer**: anything with a value at each point; see the table above.
