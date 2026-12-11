<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Reporting

How to report a computed raster: what to call each quantity and what to
say, and how to summarize, measure, map, and save it.

## What a result is

`read` and `pixelwise` give a `Layer`, which computes nothing until asked.
`compute` and `Hazard.evaluate` give a `Raster`: values held in memory on a
grid, of type `u8` or `f32`, with an optional `nodata` value.  Only a
`Raster` has `stats()` and `to_numpy()`; calling them on a layer raises
`AttributeError`.  A raster is also a layer, so it can feed further
computations, be sampled at a point, or be computed onto another grid.

```python
import geoai

classes = geoai.Catalog.load()["earthquake"].evaluate(pga="pga.tif", land="land.tif")
print(classes.grid, classes.dtype, classes.nodata)
print(classes.sample(121.0, 14.6))          # EPSG:4326, so longitude, latitude
```

`sample` takes coordinates in the layer's CRS and returns `None` outside
the layer.  For a place given in longitude and latitude on a projected
layer, convert it first with `layer.crs.from_lonlat(lon, lat)`, as the
`zones` guide shows.

A result held in memory needs 1 byte per pixel for `u8` and 4 for `f32`.  A
result too large for that is computed in bands or windows, or written
straight to a file, as the `large-files` guide shows.

## Summaries

`stats()` gives the count, minimum, maximum, and mean of the valid pixels,
leaving out nodata and NaN, or `None` if no pixel is valid.  For anything
more, use numpy:

```python
import numpy as np

pga = geoai.read("pga.tif").compute(nodata=float("nan"))
values = pga.to_numpy()
valid = values[~np.isnan(values)]
print(pga.stats())
print("missing:", np.isnan(values).sum(), "of", values.size)
print("std:", valid.std(), "percentiles:", np.percentile(valid, [5, 50, 95]))

counts = np.bincount(classes.to_numpy().ravel(), minlength=6)   # pixels per class
print(dict(enumerate(counts.tolist())))
```

`to_numpy` returns a new array of shape `(height, width)`, with the nodata
value where pixels are missing: compute with `nodata=float("nan")` to get
NaN there, or mask the nodata value of a `u8` result:
`array[array != classes.nodata]`.

A summary of a reduced view, one pixel in every block, is an estimate.
Shares and means of large areas are close to the exact figures; extremes,
rare classes, and small areas are not.  Say which you computed.

## Areas

**On a projected grid** in metres, such as a UTM zone, every pixel has the
same area: the pixel count times the width times the height of a pixel.

```python
utm_pixel_km2 = 12.5 * 12.5 / 1e6          # a 12.5 m pixel
print(f"{1_000_000 * utm_pixel_km2:,.0f} km² for a million pixels")
```

A UTM zone distorts areas slightly: they are 0.08 % too small at the
zone's central meridian and about 0.2 % too large at its edges, 3° away.
Data that spills past its zone grows more: at 6.6° from the central
meridian, as for eastern Thailand on UTM zone 47N, areas are about 1.2 %
too large.  Mention it when figures are compared with official areas.

**On a geographic grid,** the area of a pixel shrinks with the cosine of
its latitude, so compute it for each row:

```python
def pixel_area_km2(grid):
    """Area of the pixels of each row of a geographic grid, in km²."""
    width, height = grid.pixel_size
    top = grid.origin[1] - np.arange(grid.height) * height
    radius = 6371.0088
    bands = np.sin(np.radians(top)) - np.sin(np.radians(top - height))
    return radius**2 * np.radians(width) * bands

area = pixel_area_km2(classes.grid)[:, None] * np.ones(classes.grid.shape)
c = classes.to_numpy()
for value in np.unique(c):
    print(value, f"{area[c == value].sum():,.0f} km²")
```

A fixed 111 km per degree in both directions overestimates areas by 4 % at
15° of latitude and by 16 % at 30°.

**For areas within polygons,** such as each province, count pixels per
zone with `geoai.zones`, as the `zones` guide shows.

## Maps

geoai draws nothing; matplotlib draws the array.  Pass the bounds as the
extent, so that the axes show coordinates:

```python
import matplotlib
matplotlib.use("Agg")                       # files only, no window
import matplotlib.pyplot as plt
from matplotlib.colors import BoundaryNorm, ListedColormap
from matplotlib.patches import Patch

b = classes.grid.bounds
extent = (b.west, b.east, b.south, b.north)

fig, ax = plt.subplots(figsize=(7, 6), layout="constrained")
image = ax.imshow(values, extent=extent, cmap="viridis")    # NaN stays blank
fig.colorbar(image, ax=ax, label="PGA (cm/s²)")
fig.savefig("pga.png", dpi=150)

labels = ["no data", "land, no PGA", "below 50", "50 to 150", "150 to 300",
          "300 and more"]
colors = ["#ffffff", "#bdbdbd", "#fee5d9", "#fcae91", "#fb6a4a", "#a50f15"]
fig, ax = plt.subplots(figsize=(7, 6), layout="constrained")
ax.imshow(c, extent=extent, cmap=ListedColormap(colors),
          norm=BoundaryNorm(np.arange(-0.5, len(colors)), len(colors)), interpolation="nearest")
ax.legend(handles=[Patch(facecolor=color, edgecolor="grey", label=label)
                   for color, label in zip(colors, labels)], loc="lower left", fontsize=8)
ax.set(xlabel="Longitude", ylabel="Latitude", title="Earthquake hazard class")
fig.savefig("classes.png", dpi=150)
```

For classes, use a listed color map with boundaries between the classes and
`interpolation="nearest"`, so that no in-between colors appear, and a legend
naming each class.  A map of a large file is drawn from a reduced view of
a few million pixels, as the `large-files` guide shows: a screen or a page
shows no more.  A geographic grid drawn this way stretches east to west
away from the equator; say so on a map to publish.

## Saving

```python
geoai.write(classes, "earthquake_classes.tif", description="earthquake_class")

from geoai import cond, missing, pixelwise
high = pixelwise(cond((missing(pga), 255), (pga >= 150, 1), else_=0))
geoai.write(high, "high_pga.tif", dtype="u8", nodata=255)
print(geoai.read_grid("high_pga.tif"))
```

- `write` takes a computed `Raster`, which it writes as it is, or any
  layer, which it computes a band of rows at a time on `grid`, the layer's
  own grid by default, with `dtype` and `nodata`.  So a result of any size
  can be written without holding it in memory.  A layer with missing pixels
  needs a `nodata` value, even one read from a file that declares one.
- The extension must be `.tif` or `.tiff`.  An existing file is replaced
  without warning, so ask before writing over a file you did not make.
- A URL such as `s3://bucket/earthquake_classes.tif` writes to an object
  store, as `read` reads from one.
- The file is a GeoTIFF in strips compressed with LZW, with the CRS, the
  nodata value, and the band description, the file name by default.  GDAL,
  QGIS, and rasterio read it.  Random-looking 32-bit data can come out larger
  than uncompressed.
- geoai writes `u8` and `f32` only, without a scale or offset.  A copy of a
  `u16` file with a scale factor, written by geoai, holds either the stored
  integers or the scaled values as `f32`: say which.
- Choose a `nodata` value the result never takes.  A computed value equal
  to `nodata` is saved as is and read back as missing.

## Reporting a result

Say what was computed and from what, so that a reader can judge it:

- The hazard or expression, with its thresholds, and where it came from
  (`hazard.source`).
- Each input file, with its units, CRS, and any fix applied to it, such as
  a declared nodata value, a unit conversion, or an applied scale factor.
- The output grid: extent, pixel size, and CRS.
- The count or area of each class, and the share of missing pixels.
- Whether each figure is exact or estimated from a reduced view, and how
  precise an estimate is.
- What failed or was stopped on the way, even if a later attempt worked,
  and anything that looked wrong and how it was resolved.

In a report, a map, or a slide, say only what the data says:

- **Name each quantity as its source does.**  Hazard, exposure,
  vulnerability, and risk are different things: a landslide vulnerability
  layer does not say where landslides are likely, and its high classes are
  not "high-risk land".  An index from 0 to 1 is not a count of people.
- **A mask means only what it marks:** a protected area is a park or
  reserve, not protection from a hazard.
- **Keep what the files say apart from what you know.**  Figures measured
  from the files are facts of the analysis; official areas, populations,
  agencies, and history from memory are general knowledge, which may be out
  of date.  Label them as such, or leave them out.
- **Never state how a layer was made** or what it combines unless a source
  says so.  Name the file as the source, and ask the user for the rest; a
  guess in the reply may be corrected, but a guess printed on a slide is
  presented as fact.
