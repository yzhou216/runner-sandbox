<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Results

How to summarize, measure, map, and save a computed raster, and what to
report with it.

## What a result is

`compute` and `Hazard.evaluate` return a `Raster`: values held in memory on a
grid, of type `u8` or `f32`, with an optional `nodata` value.  A raster is
also a layer, so it can feed further computations, be sampled at a point,
or be computed onto another grid.

```python
import geoai

classes = geoai.Catalog.load()["earthquake"].evaluate(pga="pga.tif", land="land.tif")
print(classes.grid, classes.dtype, classes.nodata)
print(classes.sample(121.0, 14.6))          # value at a longitude and latitude
```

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

## Areas

On a projected grid in metres, every pixel has the same area: multiply the
pixel count by the width times the height of a pixel.  On a geographic grid,
the area of a pixel shrinks with the cosine of its latitude, so compute it
for each row:

```python
import numpy as np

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
15° of latitude and by 16 % at 30°.  For areas of polygons, convert them
with geopandas to an equal-area CRS, as the `interop` guide shows.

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
naming each class.  A geographic grid drawn this way stretches east to west
away from the equator; for a map to publish, reproject or use cartopy.

## Saving

```python
geoai.write(classes, "earthquake_classes.tif", description="earthquake_class")
check = geoai.read_grid("earthquake_classes.tif")
```

- `write` takes a `Raster`, not a layer: compute first.
- The extension must be `.tif` or `.tiff`.  An existing file is replaced
  without warning.
- A URL such as `s3://bucket/earthquake_classes.tif` writes to an object
  store, as `read` reads from one.
- The file is a GeoTIFF in strips compressed with LZW, with the CRS, the
  nodata value, and the band description, the file name by default.  GDAL,
  QGIS, and rasterio read it.  Random-looking 32-bit data can come out larger
  than uncompressed; for other compression or a cloud-optimized GeoTIFF,
  write with rasterio, as the `interop` guide shows.
- Choose a `nodata` value the result never takes.  A computed value equal
  to `nodata` is saved as is and read back as missing.

## Reporting a result

Say what was computed and from what, so that a reader can judge it:

- The hazard or expression, with its thresholds, and where it came from
  (`hazard.source`).
- Each input file, with its units, CRS, and any fix applied to it, such as
  a declared nodata value, a unit conversion, or a reprojection.
- The output grid: extent, pixel size, and CRS.
- The count or area of each class, and the share of missing pixels.
- Anything that looked wrong and how it was resolved.

In a report, a map, or a slide, say only what the data says:

- Name each quantity as its source does.  Hazard, exposure, vulnerability,
  and risk are different things: a landslide vulnerability layer does not
  say where landslides are likely, and its high classes are not "high-risk
  land".
- A mask means only what it marks: a protected area is a park or reserve,
  not protection from a hazard.
- Never state how a layer was made or what it combines unless a source says
  so.  Name the file as the source, and ask the user for the rest; a guess
  in the reply may be corrected, but a guess printed on a slide is
  presented as fact.
