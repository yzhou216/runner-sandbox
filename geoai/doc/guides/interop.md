<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Interop

How to pass rasters between geoai and numpy, and, when they are installed,
rasterio, pyproj, xarray, geopandas, and scipy, for what geoai does not do:
reprojecting rasters, faithful copies in other sample types, other file
formats, other CRSs, vector operations, and filters.

## What is installed

geoai's own Python has numpy and matplotlib, and nothing else for
geospatial work.  Check before writing code that imports anything more:

```python
import importlib.util

for name in ("numpy", "matplotlib", "rasterio", "pyproj", "xarray",
             "geopandas", "shapely", "scipy", "pandas"):
    found = importlib.util.find_spec(name) is not None
    print(f"{name}: {'installed' if found else 'not installed'}")
```

Most work needs none of the others: geoai reads and computes files of any
size (the `large-files` guide), converts longitude and latitude to UTM,
makes zones from GeoJSON polygons (the `zones` guide), and measures areas
(the `recipes` guide).  The others are needed only for:

| Task | Package |
| --- | --- |
| Reprojecting a raster to another CRS or grid | rasterio |
| A copy in a sample type other than u8 or f32, or keeping a scale factor | rasterio |
| Other formats, such as a cloud-optimized GeoTIFF or NetCDF | rasterio, xarray |
| Points in CRSs other than EPSG:4326 and the UTM zones of WGS 84 | pyproj |
| Buffers, intersections, vector formats other than GeoJSON | shapely, geopandas |
| Filters over neighbouring pixels, and distances | scipy |

Installing changes the user's environment, so ask first, and say which
package and why.  Install into geoai's Python, whose path `python -m geoai
skill` prints, never into another:

```sh
PYTHON -m pip install rasterio
```

Every example after the numpy section needs the package its section names,
so it runs only where that package is installed.  Those of rasterio come
first, since the later sections use its helpers.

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
- `to_numpy` holds the whole raster in memory: compute only the grid you
  need, such as a window, a band of rows, or a reduced view, as the
  `large-files` guide shows.

## rasterio: grids and transforms

rasterio describes a grid by an affine transform and a CRS.  These functions
convert between them and a geoai `Grid`, for north-up grids:

```python
import rasterio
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

This reads the whole source and holds the whole target: for a large file,
reproject a window or a band of the target at a time.  To compute in a
projected CRS instead, such as to measure in meters, choose the target grid
with `rasterio.warp.calculate_default_transform` and `grid_of`.
Reprojecting classes with bilinear resampling invents values between the
classes.

## rasterio: faithful copies and other files

`geoai.write` writes `u8` or `f32` GeoTIFFs in strips, compressed with LZW,
without a scale factor.  A copy of an input, such as a smaller version to
send someone, must mean what the original means: the same sample type,
nodata value, CRS, scale, and offset.  For a 16-bit file, or one with a
scale factor, write the copy with rasterio, starting from the original's
profile, which keeps its CRS and nodata value, and copy its scale and
offset, which the profile leaves out:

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

Choose a compression that geoai reads back: none, DEFLATE, ZSTD, or LZW in
strips.  geoai does not read LERC, and fails on some tiled LZW files, as the
`inputs` guide says.  For other formats, such as a cloud-optimized GeoTIFF
for the web, write the array with rasterio's matching driver:

```python
classes = geoai.Catalog.load()["earthquake"].evaluate(pga="pga.tif")
profile = {"driver": "COG", "width": classes.grid.width, "height": classes.grid.height,
           "count": 1, "dtype": "uint8", "crs": crs_of(classes.grid),
           "transform": transform_of(classes.grid), "compress": "deflate"}
with rasterio.open("classes_cog.tif", "w", **profile) as file:
    file.write(classes.to_numpy(), 1)
print(geoai.read_grid("classes_cog.tif") == classes.grid)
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

`geoai.zones` turns GeoJSON polygons into a layer, which covers statistics
and clipping by area without these packages, as the `zones` guide shows.
They are for what it does not do: buffers and intersections, vector formats
other than GeoJSON, and turning raster classes into polygons:

```python
import geopandas as gpd
from rasterio import features
from shapely.geometry import shape

# Districts from any vector format, passed to geoai.zones as GeoJSON
districts = gpd.read_file("districts.geojson").to_crs("EPSG:4326")
zone = geoai.zones(districts.__geo_interface__, classes.grid.crs)

# Raster classes to polygons, one per class, with areas in an equal-area CRS
c = classes.to_numpy()
pieces = [{"class": int(value), "geometry": shape(geometry)}
          for geometry, value in features.shapes(c, mask=c > 0, transform=transform_of(classes.grid))]
polygons = gpd.GeoDataFrame(pieces, crs=crs_of(classes.grid)).dissolve(by="class").reset_index()
polygons["km2"] = polygons.to_crs("EPSG:6933").area / 1e6
polygons.to_file("classes.geojson", driver="GeoJSON")
print(polygons[["class", "km2"]])
```

## scipy

Operations on neighbouring pixels, such as smoothing or distances, run in
scipy on the computed array, and come back as a raster for further
expressions.  Missing values need care, since NaN spreads through filters:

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

Slopes from an elevation model need numpy alone:
`np.gradient(elevation, dy, dx)` with the pixel spacing in meters, then
`np.degrees(np.arctan(np.hypot(gx, gy)))`.  On a geographic grid, compute
the spacing at the grid's latitude as above.

## pyproj: other CRSs

`Crs.from_lonlat` converts longitude and latitude to EPSG:4326 and the UTM
zones of WGS 84 only.  For any other CRS, convert the points with pyproj,
then sample the layer at them:

```python
from pyproj import Transformer

to_layer = Transformer.from_crs("EPSG:4326", "EPSG:3857", always_xy=True)
x, y = to_layer.transform(121.0, 14.6)       # longitude first, with always_xy
print(round(x), round(y))
```
