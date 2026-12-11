<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Interop

How to pass rasters between geoai and numpy, rasterio, xarray, geopandas,
and scipy, for what geoai does not do itself: reprojection, vector data,
other formats, and other operations.

## numpy

`raster.to_numpy()` returns a new 2-D array of shape `(height, width)`, row 0
at the north, with the nodata value where pixels are missing.
`Raster.from_numpy(array, grid, nodata=None)` makes a raster from a 2-D
array, which it copies:

```python
import numpy as np
import geoai
from geoai import Raster

pga = geoai.read("pga.tif").compute(nodata=float("nan"))
array = pga.to_numpy()
doubled = Raster.from_numpy(array * 2, pga.grid)          # back on the same grid
print(doubled.stats())
```

- The array must be `uint8` or `float32`, and its shape `grid.shape`.  Convert
  others first: `array.astype("float32")`.
- NaN in a `float32` array is missing, whatever `nodata` says.
- The mask of a numpy masked array is ignored: fill it first,
  `masked.filled(np.nan)`.

## rasterio: grids and transforms

rasterio describes a grid by an affine transform and a CRS.  These two
functions convert between them and a geoai `Grid`, for north-up grids:

```python
import geoai
from rasterio.crs import CRS
from rasterio.transform import Affine

def transform_of(grid):
    (west, north), (width, height) = grid.origin, grid.pixel_size
    return Affine(width, 0, west, 0, -height, north)

def crs_of(grid):
    return CRS.from_epsg(grid.crs.code) if grid.crs else None

def grid_of(transform, width, height, crs):
    assert transform.b == 0 and transform.d == 0 and transform.e < 0, "not north-up"
    code = crs.to_epsg() if crs else None
    geoai_crs = None
    if code:
        geoai_crs = geoai.Crs.projected(code) if crs.is_projected else geoai.Crs.geographic(code)
    return geoai.Grid(width, height, origin=(transform.c, transform.f),
                      pixel_size=(transform.a, -transform.e), crs=geoai_crs)
```

`crs.to_epsg()` returns `None` for a CRS without an EPSG code, which geoai
cannot represent.

## rasterio: reading what geoai cannot

To read a window of a file too large to read whole, or a file in a format
geoai does not read, read it with rasterio and pass the array to geoai:

```python
import numpy as np
import rasterio
from rasterio.windows import from_bounds

with rasterio.open("pga.tif") as file:
    window = from_bounds(120.8, 14.3, 121.2, 14.8, file.transform).round_offsets().round_lengths()
    values = file.read(1, window=window, masked=True).filled(np.nan).astype("float32")
    height, width = values.shape
    grid = grid_of(file.window_transform(window), width, height, file.crs)
pga_window = Raster.from_numpy(values, grid)
print(pga_window.grid, pga_window.stats())
```

`masked=True` turns the file's nodata value into NaN, and multiplying by
`file.scales[0]` and adding `file.offsets[0]` applies a scale factor, which
geoai ignores.  To convert a whole file instead, see the `inputs` guide.

To look at all of a file too large to read whole, read a reduced view of
about 10 million pixels: 40 MB as 32-bit floats, and plenty for a map or a
check of the values.  Choose the step from the file's size, not a fixed
number: a national layer of 9 billion pixels needs a step of about 30.
rasterio uses the file's overviews when it has them, so even such a layer
reads in seconds:

```python
import math

with rasterio.open("pga.tif") as file:
    step = max(1, math.ceil(math.sqrt(file.width * file.height / 10_000_000)))
    height, width = file.height // step, file.width // step
    values = file.read(1, out_shape=(height, width), masked=True)
    values = values.filled(np.nan).astype("float32")
    values = values * file.scales[0] + file.offsets[0]
    shrink = rasterio.Affine.scale(file.width / width, file.height / height)
    grid = grid_of(file.transform * shrink, width, height, file.crs)
reduced = Raster.from_numpy(values, grid)
print(reduced.grid, reduced.stats())
```

Each pixel of the view comes from the file's pixel or overview at that
place, so the view suits rates, classes, and checks of the values, but not
counts such as people per pixel, which must be summed instead.  Plot no
more than such a view: a screen shows a few thousand pixels across, and
matplotlib needs several times an image's memory to draw it.

For exact statistics, counts, or areas over a whole file too large to read,
read it in bands of rows and add up what each band gives.  Choose the
number of rows so that a band stays well under 1 GB after any conversion:
here, 100 million pixels at a time, converted to 8-byte floats.

```python
from rasterio.windows import Window

classes, total, valid = {}, 0.0, 0
with rasterio.open("pga.tif") as file:
    rows = max(1, 100_000_000 // file.width)
    for top in range(0, file.height, rows):
        window = Window(0, top, file.width, min(rows, file.height - top))
        band = file.read(1, window=window, masked=True).compressed()
        band = band.astype("float64") * file.scales[0] + file.offsets[0]
        total, valid = total + band.sum(), valid + band.size
        for value, count in zip(*np.unique(band // 100 * 100, return_counts=True)):
            classes[float(value)] = classes.get(float(value), 0) + int(count)
print(f"mean {total / valid:.1f} over {valid} pixels", classes)
```

Each band here also counts its values in steps of 100; areas by class or
by district add up the same way.

## rasterio: reprojecting

geoai does not reproject.  Reproject one input onto the grid of another with
`rasterio.warp.reproject`, using bilinear or cubic resampling for continuous
values and nearest for classes and masks:

```python
from rasterio.warp import Resampling, reproject

with rasterio.open("pga_utm.tif") as file:
    source = file.read(1, masked=True).filled(np.nan).astype("float32")
    target_grid = geoai.read_grid("land.tif")
    target = np.full(target_grid.shape, np.nan, "float32")
    reproject(source, target, src_transform=file.transform, src_crs=file.crs,
              dst_transform=transform_of(target_grid), dst_crs=crs_of(target_grid),
              src_nodata=np.nan, dst_nodata=np.nan, resampling=Resampling.bilinear)
pga_4326 = Raster.from_numpy(target, target_grid)
print(pga_4326.stats())
```

To compute in a projected CRS instead, such as to measure in metres, choose
the target grid with `rasterio.warp.calculate_default_transform` and
`grid_of`.  Reprojecting classes with bilinear resampling invents values
between the classes.

## rasterio: writing other files

`geoai.write` writes LZW-compressed GeoTIFFs in strips.  For other options,
such as a cloud-optimized GeoTIFF for the web, write the array with
rasterio:

```python
classes = geoai.Catalog.load()["earthquake"].evaluate(pga="pga.tif")
profile = {"driver": "COG", "width": classes.grid.width, "height": classes.grid.height,
           "count": 1, "dtype": "uint8", "crs": crs_of(classes.grid),
           "transform": transform_of(classes.grid), "compress": "deflate"}
with rasterio.open("classes_cog.tif", "w", **profile) as file:
    file.write(classes.to_numpy(), 1)
print(geoai.read_grid("classes_cog.tif") == classes.grid)
```

A copy of an input, such as a smaller version to send someone, must mean
what the original means.  Start from the original's profile, which keeps
its CRS and nodata value, copy its scale and offset, which the profile
leaves out, and choose a compression geoai reads: none, LZW in strips,
DEFLATE, or ZSTD, not LERC or tiled LZW.

```python
step = 10
with rasterio.open("pga.tif") as source:
    height, width = source.height // step, source.width // step
    values = source.read(1, out_shape=(height, width))  # stored values, unscaled
    shrink = rasterio.Affine.scale(source.width / width, source.height / height)
    profile = source.profile | {"width": width, "height": height,
                                "transform": source.transform * shrink,
                                "compress": "deflate", "tiled": False}
    with rasterio.open("pga_small.tif", "w", **profile) as copy:
        copy.write(values, 1)
        copy.scales, copy.offsets = source.scales, source.offsets
print(geoai.read("pga_small.tif").compute(nodata=-9999).stats())
```

## xarray and rioxarray

```python
import rioxarray  # noqa: F401, adds .rio to xarray
import xarray as xr

b = pga.grid.bounds
width, height = pga.grid.pixel_size
x = b.west + (np.arange(pga.grid.width) + 0.5) * width      # pixel centers
y = b.north - (np.arange(pga.grid.height) + 0.5) * height
data = xr.DataArray(pga.to_numpy(), coords={"y": y, "x": x}, dims=("y", "x"), name="pga")
data = data.rio.write_crs("EPSG:4326")
print(data.rio.transform().almost_equals(transform_of(pga.grid)))
```

From xarray back to geoai, take the transform and CRS from `.rio`:
`grid_of(data.rio.transform(), data.sizes["x"], data.sizes["y"], data.rio.crs)`.
Grids computed from coordinates may carry rounding, such as a pixel size of
0.005000000000000009, which is harmless.

## geopandas and shapely

Vector data meets rasters by rasterizing polygons onto the geoai grid, or by
turning raster cells into polygons:

```python
import geopandas as gpd
from rasterio import features
from shapely.geometry import shape

grid = classes.grid
districts = gpd.read_file("districts.geojson").to_crs(crs_of(grid))

# Polygons to a raster of district numbers, 0 outside every district
numbered = ((g, number) for number, g in enumerate(districts.geometry, 1))
zones = features.rasterize(numbered, out_shape=grid.shape,
                           transform=transform_of(grid), fill=0, dtype="int32")

# A mask of one polygon, as a layer that is missing outside it
inside = features.geometry_mask([districts.geometry[4]], out_shape=grid.shape,
                                transform=transform_of(grid), invert=True)
mask = Raster.from_numpy(inside.astype("uint8"), grid, 0)

# Raster classes to polygons, one per class, with areas in an equal-area CRS
c = classes.to_numpy()
pieces = [{"class": int(value), "geometry": shape(geometry)}
          for geometry, value in features.shapes(c, mask=c > 0, transform=transform_of(grid))]
polygons = gpd.GeoDataFrame(pieces, crs=crs_of(grid)).dissolve(by="class").reset_index()
polygons["km2"] = polygons.to_crs("EPSG:6933").area / 1e6
polygons.to_file("classes.geojson", driver="GeoJSON")
print(polygons[["class", "km2"]])
```

The `recipes` guide uses these for zonal statistics and clipping.  Values at
points come from `layer.sample(x, y)`, in the layer's CRS, which returns
`None` where the value is missing or the point is outside.

## scipy and other numpy tools

Operations on neighbouring pixels, such as smoothing, distances, or slopes,
run in numpy or scipy on the computed array, and come back as a raster for
further expressions.  Missing values need care, since NaN spreads through
filters:

```python
from scipy import ndimage

valid = ~np.isnan(array)
total = ndimage.uniform_filter(np.where(valid, array, 0), size=9)
weight = ndimage.uniform_filter(valid.astype(float), size=9)
smooth = np.where(valid, total / np.maximum(weight, 1e-9), np.nan).astype("float32")
smoothed = Raster.from_numpy(smooth, pga.grid)

# Distance in km to the nearest missing pixel, with pixels measured at their latitude
import math
spacing_km = (pga.grid.pixel_size[1] * 110.57,
              pga.grid.pixel_size[0] * 111.32 * math.cos(math.radians(14.25)))
distance = Raster.from_numpy(ndimage.distance_transform_edt(valid, sampling=spacing_km).astype("float32"),
                             pga.grid)
print(smoothed.stats(), distance.stats())
```

For slopes from an elevation model, `np.gradient(elevation, dy, dx)` with the
pixel spacing in metres, and `np.degrees(np.arctan(np.hypot(gx, gy)))`.  On a
geographic grid, compute the spacing at the grid's latitude as above, or
reproject the elevation model to a projected CRS first.

## pandas

A table of one row per pixel joins rasters for grouping and cross-tabulation:

```python
import pandas as pd

table = pd.DataFrame({"zone": zones.ravel(), "class": c.ravel(), "pga": array.ravel()})
print(table[table.zone > 0].groupby("zone").pga.mean().round(1))
print(pd.crosstab(table["zone"], table["class"]))
```
