<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Large files

How to look at, measure, and compute files of any size, such as a national
layer of billions of pixels, with geoai alone and without running out of
memory.

## What geoai does for you

- `read` decodes a large file a tile at a time, wherever it is sampled, so
  opening it is instant and only the tiles used are decoded.
- `compute(grid)` computes only `grid`.  A coarse grid over the whole file,
  or a window of it, costs as much as its own pixels, not the file's.
- `write` and `Hazard.evaluate_to` compute and write a band of rows at a
  time, so an output of any size streams to its file.
- A `Raster` in memory, or its numpy copy, that would not fit in the memory
  budget raises `MemoryLimitError` before anything is allocated, with a
  message saying what to do instead.

What geoai cannot bound is your own numpy code: a `Raster` of a whole
national file, a float copy of it, or a plot of it.  So decide first how
large each array will be.

## How large is large

Get the size from the header, which `read_grid` reads without decoding any
pixels, and multiply by the bytes of each value:

| Type | Bytes per pixel | 9.3 billion pixels |
| --- | --- | --- |
| `u8` | 1 | 9.3 GB |
| `f32`, the default of `compute` | 4 | 37 GB |
| `float64`, from `astype(float)` or most numpy arithmetic | 8 | 75 GB |

Keep every array you hold under about 1 GB, counted after any conversion.
Then choose one of three ways in: a reduced view to look at the whole file,
a window for a small area, or bands for exact totals.  For full-resolution
outputs, write them to a file.

```python
import math
import numpy as np
import geoai
from geoai import Grid

grid = geoai.read_grid("pga.tif")
pixels = grid.width * grid.height
print(f"{pixels:,} pixels, {pixels * 4 / 1e9:.2f} GB as f32")
```

## A reduced view

A view of about 10 million pixels, evenly spread over the file, is 40 MB as
`f32` and enough for a map, a check of the values, or a quick estimate.
Choose the step from the file's size, not a fixed number: a national layer
of 9 billion pixels needs a step of about 30.

```python
def reduced(grid, pixels=10_000_000):
    """Grid of every step-th pixel of ``grid``, with about ``pixels`` pixels."""
    step = max(1, math.ceil(math.sqrt(grid.width * grid.height / pixels)))
    return Grid(
        grid.width // step,
        grid.height // step,
        origin=grid.origin,
        pixel_size=(grid.pixel_size[0] * step, grid.pixel_size[1] * step),
        crs=grid.crs,
    )

pga = geoai.read("pga.tif")
view = reduced(pga.grid, pixels=10_000)          # a step of 5 for this file
values = pga.compute(view, nodata=float("nan")).to_numpy()
print(view.shape, np.nanpercentile(values, [0, 50, 100]))
```

Each pixel of the view takes the value of the file's pixel under its
center, so the view suits rates, classes, and checks of the values, but not
counts such as people per pixel, which must be summed in bands instead.
Plot no more than such a view: a screen shows a few thousand pixels across,
and matplotlib needs several times an image's memory to draw it.

## A window

A window is a grid over a small area, on the file's pixel edges, so that
each of its pixels is exactly one of the file's.  Snap its bounds outward to
those edges:

```python
def window(grid, west, south, east, north):
    """Grid of the pixels of ``grid`` that the bounds touch."""
    (x0, y0), (width, height) = grid.origin, grid.pixel_size
    left = max(0, math.floor((west - x0) / width))
    right = min(grid.width, math.ceil((east - x0) / width))
    top = max(0, math.floor((y0 - north) / height))
    bottom = min(grid.height, math.ceil((y0 - south) / height))
    return Grid(
        right - left,
        bottom - top,
        origin=(x0 + left * width, y0 - top * height),
        pixel_size=(width, height),
        crs=grid.crs,
    )

part = window(pga.grid, 121.0, 14.0, 121.5, 14.5)
print(part.shape, pga.compute(part, nodata=-9999).stats())
```

Bounds are in the CRS of the file: meters for a UTM file.  To cut a window
around a place given in longitude and latitude, convert it first with
`grid.crs.from_lonlat(lon, lat)`, as the `zones` guide shows.

## Exact totals in bands

For exact counts, areas, sums, or means over a whole large file, compute it
a band of full rows at a time and add up what each band gives.  Choose the
rows so that a band holds about 10 million pixels.  Each layer of the band,
the numpy copies, and the masks that select pixels all take memory at once,
several times the band's own size: bands of 100 million pixels over two
layers reached 11 GB, and bands of 10 million 4.3 GB, in the same time.

```python
from geoai import cond, missing, pixelwise

classes = pixelwise(cond(
    (missing(pga), 0),
    (pga < 150, 1),
    (pga < 300, 2),
    else_=3,
))
rows = max(1, 10_000_000 // grid.width)
counts = np.zeros(4, np.int64)
for top in range(0, grid.height, rows):
    band = Grid(
        grid.width,
        min(rows, grid.height - top),
        origin=(grid.origin[0], grid.origin[1] - top * grid.pixel_size[1]),
        pixel_size=grid.pixel_size,
        crs=grid.crs,
    )
    part = classes.compute(band, dtype="u8").to_numpy()
    counts += np.bincount(part.ravel(), minlength=4)
print(counts, counts.sum() == pixels)
```

Bands on the file's own pixel edges give exactly the result of one
computation over the whole file.  For areas, multiply each count by the
area of a pixel, which is constant on a projected grid, such as 156.25 m²
for 12.5 m pixels; in degrees it shrinks with latitude, as the `grids`
guide shows.  A sum or mean adds up the same way: keep the running total
and count, not the bands.  Statistics per province or district combine each
band with the zones, as the `zones` guide shows.

## Full-resolution outputs

Never compute a whole large result into memory to save it.  Give the layer
to `write`, or the inputs to `Hazard.evaluate_to`, which compute and write
it a band at a time:

```python
geoai.write(classes, "classes.tif", dtype="u8", nodata=255)
earthquake = geoai.Catalog.load()["earthquake"]
earthquake.evaluate_to("earthquake.tif", pga="pga.tif", land="land.tif")
```

A mask or classes written as `u8` take a quarter of the space of `f32`, and
compress well: a national mask of 9.3 billion pixels is about 80 MB.  Say
where each file went and how large it is.

## The memory budget

geoai may use the memory that the `GEOAI_MAX_MEMORY` environment variable
gives, such as `4GB`, and otherwise half the memory available.  The budget
limits what you ask geoai to hold: a `compute` or `to_numpy` too large for
it raises `MemoryLimitError`.  Reading itself keeps only the tiles that the
computation under way uses again, a few rows of them, so a process reading
a large file stays small whatever the budget: a reduced view of a national
layer took 0.75 GB with the default budget on a computer of 51 GB, and one
of 16-bit tiles 2.6 GB.  The memory your own arrays take comes on top.
Change the budget only if nothing smaller answers the task, and only once
the user agrees, and then for one command:

```sh
GEOAI_MAX_MEMORY=4GB python script.py
```

A smaller budget decodes some tiles again, which costs time, not accuracy.
If a command is killed for lack of memory (exit code 137), do not run it
again as it was: tell the user, and compute less at once.

## Estimates and exact figures

A reduced view samples one pixel in every step by step block, so what it
gives is an estimate:

- **Shares of common values are close.**  The share of each landslide
  vulnerability class across Thailand from a view of 1 pixel in 31 x 31
  was within 0.01 of a percentage point of the exact shares for the three
  common classes.
- **Rare values, extremes, and small areas are not.**  The rarest class was
  0.07% in the view and 0.08% exactly; a maximum, a minimum, or a small
  district may be missed altogether.

Give an estimate first when the user wants a quick answer, say how it was
made and how precise it is, then offer the exact figure from bands.

## How long it takes

Measured on a national layer of 71,076 x 131,390 pixels at 12.5 m (9.3
billion pixels, `u8`, DEFLATE in tiles) with `GEOAI_MAX_MEMORY=4GB`, on one
14-core laptop, as a rough guide:

| Task | Time | Peak memory |
| --- | --- | --- |
| `python -m geoai check` of the file, under its own 2 GB budget | 1.4 s | 1.3 GB |
| A reduced view of 10 million pixels | 1.2 s | |
| Exact counts of each class, in bands of 100 million pixels | 51 s | |
| Exact class 4–5 share of each of 77 provinces, with `zones`, bands of 10 million | 58 s | 4.3 GB |
| Writing a full-resolution `u8` mask with `write` | 73 s | |
| All three in one script, geoai alone | 95 s | 2.0 GB |

Files of 32-bit values, several inputs, or a smaller budget take longer.
