<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Grids

How geoai places pixels, how it samples one raster onto another grid, and
how to choose, crop, align, and compare grids, CRSs included.

## The grid of a raster

A `Grid` is `width` by `height` pixels, north up.  Its `origin` is the
upper-left corner of the upper-left pixel, and `pixel_size` is the width and
height of a pixel, both positive, in the units of its CRS: degrees for a
geographic CRS such as EPSG:4326, usually metres for a projected one.  Rows
run from north to south.

```python
import geoai
from geoai import Crs, Grid

grid = Grid(500, 500, origin=(120.0, 15.5), pixel_size=(0.005, 0.005), crs=Crs.WGS84)
print(grid.shape, grid.bounds)        # (height, width), as numpy has it
smaller = grid.with_origin(121.0, 15.0).with_pixel_size(0.01, 0.01)
print(grid == geoai.read_grid("pga.tif"))  # True: every number matches
```

Grids cannot be changed; `with_origin`, `with_pixel_size`, and `with_crs`
return new ones.  `origin`, `pixel_size`, and `crs` are keyword arguments.
geoai does not check the pixel size: a negative or zero size gives a grid
with inverted or empty bounds that samples nothing.  Two grids compare equal
only if every number is equal, so grids read from different files often
differ by rounding, such as 0.005 against 0.005000000000000009.

## How values move between grids

`layer.compute(grid)` gives each pixel of `grid` the value of the layer at
the pixel's center.  For a raster, that is the value of the pixel containing
the center: nearest-neighbour sampling, with no interpolation or averaging.
A point on the border between two pixels takes the pixel to its east or
south, and the edges at the east and south of a raster are outside it.

| Target grid | Result |
| --- | --- |
| The same grid | The same values |
| A window inside it, on the same pixel edges | Exactly those pixels |
| Finer pixels | Each value repeated, 4 times for half the pixel size |
| Coarser pixels | One input pixel per output pixel; the others are skipped |
| Shifted by half a pixel | Centers fall on borders, shifting values by a pixel |
| Larger than the raster | Missing outside it |

Repeating and skipping matter:

- **Repeating a count multiplies it.**  People per pixel on a grid with
  pixels 10 times smaller in each direction counts everyone 100 times.
  Convert counts to densities first, or bring the other data to the coarser
  grid instead, as the `recipes` guide shows for exposure.
- **Skipping biases statistics.**  A coarser grid picks one pixel in each
  block, which is fine for a quick picture but not for a mean or a maximum.
  Aggregate with numpy instead:

```python
import numpy as np
import geoai

pga = geoai.read("pga.tif").compute(nodata=float("nan")).to_numpy()   # 500 x 500
blocks = pga.reshape(50, 10, 50, 10)                # 10 x 10 pixels per block
mean = np.nanmean(blocks, axis=(1, 3))               # or np.nanmax, np.nanmin
print(mean.shape)
```

## Choosing the output grid

`compute` and `Hazard.evaluate` use the grid given to them, or else a
default: the grid of the file a layer was read from, the grid of the first
input of `pixelwise` that has one, or the grid of a hazard's first raster
input in the order of its signature.  The order of operands therefore
matters: `small + large` takes the grid of `small`.  A layer made only of
constants has no grid, so `compute` needs one.

Pass a grid to choose the extent and resolution of the result.  To crop to
an area, take a window on the pixel edges of an input, so that no pixel is
shifted or resampled:

```python
import math
import geoai
from geoai import Grid

def window(grid, west, south, east, north):
    """Part of grid covering the box, on its pixel edges."""
    (x0, y0), (w, h) = grid.origin, grid.pixel_size
    c0, c1 = math.floor((west - x0) / w), math.ceil((east - x0) / w)
    r0, r1 = math.floor((y0 - north) / h), math.ceil((y0 - south) / h)
    return Grid(c1 - c0, r1 - r0, origin=(x0 + c0 * w, y0 - r0 * h),
                pixel_size=(w, h), crs=grid.crs)

pga = geoai.read("pga.tif")
manila = window(pga.grid, 120.8, 14.3, 121.2, 14.8)
print(manila, pga.compute(manila, nodata=-9999).stats())
```

The window rounds outwards, so it may extend a pixel beyond the box.

## Aligning grids from different sources

Inputs on different grids are combined on the output grid, each sampled at
the output's pixel centers.  Before combining, compare the grids:

- **Same CRS?**  See below.
- **Overlap.**  Where a required input does not cover the output, the
  result is missing.
- **Pixel size.**  A tenfold difference means one input is repeated or
  skipped tenfold; decide whether that suits the quantity.
- **Pixel edges.**  Grids with the same pixel size but origins offset by a
  fraction of a pixel sample pixels next to the intended ones.  Grids meant
  to match should share their pixel edges exactly, or the finer one should
  be the output.

```python
import geoai

def compare(a, b):
    ab, bb = a.bounds, b.bounds
    width = min(ab.east, bb.east) - max(ab.west, bb.west)
    height = min(ab.north, bb.north) - max(ab.south, bb.south)
    overlap = max(width, 0) * max(height, 0)
    area = lambda bounds: (bounds.east - bounds.west) * (bounds.north - bounds.south)
    print("same CRS:", a.crs == b.crs)
    print("overlap:", f"{overlap / area(ab):.0%} of the first,",
          f"{overlap / area(bb):.0%} of the second")
    print("pixel size ratio:", a.pixel_size[0] / b.pixel_size[0])

compare(geoai.read_grid("pga.tif"), geoai.read_grid("population.tif"))
```

## CRSs

geoai does not reproject.  Inputs combined in one computation must be in the
same CRS, and only `Hazard.evaluate` checks it: a raster input in another CRS
than the output raises an error.  Everything else proceeds silently:

- `compute` onto a grid in another CRS samples the layer at the grid's
  coordinates as if they were in the layer's CRS.  A layer in degrees
  sampled at UTM coordinates in metres is missing everywhere; a grid with the
  right numbers but the wrong CRS gives values labeled with the wrong CRS.
- `pixelwise` over rasters in different CRSs gives a missing result
  everywhere, without mentioning the CRS.
- A layer made by `pixelwise` has no CRS, so a hazard does not check it.
  The earthquake hazard given such an input in the wrong CRS returns class 0
  everywhere instead of an error.
- A file whose CRS geoai cannot identify has none, and is never checked.

So check `grid.crs` of every input yourself.  To combine rasters in
different CRSs, reproject one with rasterio first, as the `interop` guide
shows: bilinear or cubic for continuous values, nearest for classes and
masks.

## Pixel sizes in degrees

A degree of longitude spans 111.32 km at the equator and less towards the
poles, in proportion to the cosine of the latitude, while a degree of
latitude spans about 110.6 km everywhere.  So pixels of a geographic grid
cover less ground the further they are from the equator, and their area
varies by row.  The `results` guide computes the area of each row; distances
in pixels, such as for a buffer, need the same correction:

```python
import math

latitude, pixel = 14.5, 0.005
east_west_km = pixel * 111.32 * math.cos(math.radians(latitude))
north_south_km = pixel * 110.57
print(f"{east_west_km * 1000:.0f} m x {north_south_km * 1000:.0f} m")
```
