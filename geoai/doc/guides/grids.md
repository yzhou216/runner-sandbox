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
geographic CRS such as EPSG:4326, usually metres for a projected one such as
a UTM zone.  Rows run from north to south.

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

`read_grid` reads only the grid of a file, without its pixels, so it is the
quick way to learn the size of a file before computing anything.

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
- **Skipping gives a sample, not a summary.**  A coarser grid reads one
  pixel in each block, evenly spread: a reduced view.  That is right for a
  picture, and close enough for the share of a class or the mean of a large
  area, which come out within a fraction of a percent on millions of
  pixels.  It is wrong for a maximum, a minimum, a rare class, or a small
  area, which a sample can miss.  For those, compute every pixel, a band at
  a time for a large file, as the `large-files` guide shows, or aggregate
  blocks with numpy on a file small enough to hold:

```python
import numpy as np
import geoai

pga = geoai.read("pga.tif").compute(nodata=float("nan")).to_numpy()   # 500 x 500
blocks = pga.reshape(50, 10, 50, 10)                # 10 x 10 pixels per block
peak = np.nanmax(blocks, axis=(1, 3))               # or np.nanmean, np.nanmin
print(peak.shape)
```

## Choosing the output grid

`compute` and `Hazard.evaluate` use the grid given to them, or else a
default: the grid of the file a layer was read from, the grid of the first
input of `pixelwise` that has one, or the grid of a hazard's first raster
input in the order of its signature.  The order of operands therefore
matters: `small + large` takes the grid of `small`.  A layer made only of
constants or zones has no grid, so `compute` needs one.

Pass a grid to choose the extent and resolution of the result.  To crop to
an area, take a window on the pixel edges of an input, so that no pixel is
shifted or resampled:

```python
import math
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

The window rounds outwards, so it may extend a pixel beyond the box.  The
box is in the CRS of the grid: for a UTM grid, convert its corners from
longitude and latitude with `grid.crs.from_lonlat` first.

## Aligning grids from different sources

Inputs on different grids are combined on the output grid, each sampled at
the output's pixel centers.  `python -m geoai check` compares every pair of
files it is given:

| Line | Meaning |
| --- | --- |
| `same grid` | Every number matches: combine them as they are |
| `overlap: 99.99% of a.tif, 100% of b.tif` | How much of each the other covers; a percentage that reads 100% is exactly 100% |
| `pixels line up, but the second starts +1 columns and +1 rows from the first ...` | Same pixel edges, different extent: computed on either grid, every pixel takes exactly one pixel of the other, and is missing where the other ends |
| `! pixels are offset by 0.50 x 0.00 of a pixel` | The pixel edges differ: sampling one on the other's grid shifts its values by up to half a pixel |
| `pixel size ratio 10` | One input is repeated or skipped tenfold on the other's grid |
| `! different CRS` | See the next section |

Grids that line up but differ by a pixel or two, as layers of one dataset
cut separately often do, are harmless once you choose one grid to compute
on and say which.  Grids offset by a fraction of a pixel sample pixels next
to the intended ones: prefer the grid of the finer or the more important
input as the output, and mention the shift.

The same comparison in Python:

```python
def offset(a, b):
    """Columns and rows from the origin of grid a to that of grid b, in
    pixels of a."""
    (wa, ha) = a.pixel_size
    return (b.origin[0] - a.origin[0]) / wa, (a.origin[1] - b.origin[1]) / ha

print(offset(pga.grid, manila))        # (159.0, 139.0) up to rounding: aligned
```

## CRSs

geoai does not reproject rasters.  Inputs combined in one computation must
be in the same CRS, and only `Hazard.evaluate` checks it: a raster input in
another CRS than the output raises an error.  Everything else proceeds
silently:

- `compute` onto a grid in another CRS samples the layer at the grid's
  coordinates as if they were in the layer's CRS.  A layer in degrees
  sampled at UTM coordinates in metres is missing everywhere; a grid with the
  right numbers but the wrong CRS gives values labeled with the wrong CRS.
- `sample(x, y)` takes coordinates in the layer's CRS, and returns `None`
  for a point given in another, such as longitude and latitude on a UTM
  layer.
- `pixelwise` over rasters in different CRSs gives a missing result
  everywhere, without mentioning the CRS.
- A layer made by `pixelwise` has no CRS, so a hazard does not check it.
  The earthquake hazard given such an input in the wrong CRS returns class 0
  everywhere instead of an error.
- A file whose CRS geoai cannot identify has none, and is never checked.

So check `grid.crs` of every input yourself.  What geoai converts:

- **Points:** `crs.from_lonlat(lon, lat)` and `crs.to_lonlat(x, y)`
  convert between longitude and latitude and a UTM zone of WGS 84, as the
  `zones` guide shows.
- **Polygons:** `geoai.zones` converts GeoJSON polygons to the CRS of the
  layers they are combined with.
- **Rasters:** not at all.  Reprojecting a raster needs another package,
  such as rasterio, which is not installed with geoai: ask the user before
  installing it, as the `interop` guide shows.  Use bilinear or cubic
  resampling for continuous values, nearest for classes and masks.

## Pixel sizes in degrees

A degree of longitude spans 111.32 km at the equator and less towards the
poles, in proportion to the cosine of the latitude, while a degree of
latitude spans about 110.6 km everywhere.  So pixels of a geographic grid
cover less ground the further they are from the equator, and their area
varies by row.  The `reporting` guide computes the area of each row, on
geographic and UTM grids; distances in pixels, such as for a buffer, need
the same correction:

```python
latitude, pixel = 14.5, 0.005
east_west_km = pixel * 111.32 * math.cos(math.radians(latitude))
north_south_km = pixel * 110.57
print(f"{east_west_km * 1000:.0f} m x {north_south_km * 1000:.0f} m")
```

Pixels of a UTM grid are squares of the same size everywhere, in metres,
with areas distorted by at most a few tenths of a percent within the zone.
