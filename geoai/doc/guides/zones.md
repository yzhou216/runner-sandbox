<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Zones and places

Values at places given in longitude and latitude, zones such as provinces
read from GeoJSON polygons, and statistics per zone over layers of any size,
with geoai and numpy alone.

## Places from longitude and latitude

`layer.sample(x, y)` takes coordinates in the layer's CRS.  Most files are
in a projected CRS such as UTM, measured in meters, so a longitude and
latitude passed as they are fall outside the grid and give `None`, without
an error.  Convert them first with `crs.from_lonlat(lon, lat)`:

```python
import csv
import json

import numpy as np
import geoai
from geoai import if_, missing, pixelwise

vulnerability = geoai.read("vulnerability_utm.tif")
crs = vulnerability.crs
print(crs, crs.from_lonlat(121.0, 14.6))      # meters east and north

with open("sites.csv", newline="", encoding="utf-8") as file:
    sites = list(csv.DictReader(file))
for site in sites:
    x, y = crs.from_lonlat(float(site["lon"]), float(site["lat"]))
    site["vulnerability"] = vulnerability.sample(x, y)
    print(site["site"], site["vulnerability"])
```

`sample` returns `None` where the layer is missing, such as at sea, and
outside its grid: say which in a report, since "no data" and "not covered"
mean different things to the user.  It gives the value of the one pixel
under the point.  A town covers many pixels, so for a place larger than a
pixel take statistics over its polygon, as below, rather than one sample.

`from_lonlat` and `to_lonlat` convert between longitude and latitude on
WGS 84 and two kinds of CRS: EPSG:4326 itself, where they change nothing,
and the UTM zones of WGS 84 (EPSG:32601 to 32660 north, 32701 to 32760
south), to within about a centimeter.  Other CRSs raise an error; the
`interop` guide shows pyproj, which converts any CRS but is not installed
with geoai.

To report where something is, convert pixel centers back:

```python
grid = vulnerability.grid
values = vulnerability.compute(dtype="u8", nodata=0).to_numpy()
row, column = np.unravel_index(np.argmax(values), values.shape)
x = grid.origin[0] + (column + 0.5) * grid.pixel_size[0]
y = grid.origin[1] - (row + 0.5) * grid.pixel_size[1]
lon, lat = crs.to_lonlat(x, y)
print(f"class {values[row, column]} at {lon:.4f}°E, {lat:.4f}°N")
```

This file is small enough to compute whole; the `large-files` guide shows
how to find the same on a file of billions of pixels.

## Zones from polygons

`geoai.zones(geojson, crs)` makes a layer of the number of the feature
whose polygons contain each point, from 1 in the order of the features of
the file, and missing outside every polygon.  The names come from the file
itself, read with the `json` module: zone `k` is `names[k - 1]`.

```python
zone = geoai.zones("districts.geojson", crs)
with open("districts.geojson", encoding="utf-8") as file:
    features = json.load(file)["features"]
names = [feature["properties"]["district"] for feature in features]

number = zone.sample(*crs.from_lonlat(121.0, 14.6))
print(names[int(number) - 1])
```

- **Coordinates.**  Do not reproject the GeoJSON: pass it as it is.  Its
  longitude and latitude are converted to `crs`, the CRS of the layers the
  zones are combined with, which must be EPSG:4326 or a WGS 84 UTM zone.  A
  file that declares that CRS itself, as older GeoJSON may, is used as it
  is.  Any other declared CRS is an error.
- **What counts.**  Polygons and multipolygons are zones; holes are left
  out.  A feature without a geometry keeps its number but has no pixels.
  Points and lines are an error: they have no inside.
- **Which pixels.**  A pixel belongs to the zone that contains its center.
  A zone smaller than a few pixels may get none, so check the pixel count
  of each zone, and compute on a finer grid if some are empty.
- **Cost.**  Building the layer reads the file and nothing else; computing
  it is fast.  The 77 provinces of Thailand, with 685,000 vertices, cover a
  national grid of 9 billion pixels of 12.5 m in about 12 seconds, and
  their areas agree with those of the polygons within 0.05%.

The zone layer combines with any other.  To keep a layer inside one zone,
make it missing elsewhere:

```python
inside = names.index("D11") + 1
clipped = pixelwise(if_(zone == inside, vulnerability, None))
counts = np.bincount(clipped.compute(dtype="u8", nodata=0).to_numpy().ravel(), minlength=6)
print({value: int(n) for value, n in enumerate(counts) if value and n})
geoai.write(clipped, "vulnerability_D11.tif", dtype="u8", nodata=0)
```

Several zones at once are `(zone == a) | (zone == b)`.  Clip a hazard's
result rather than its inputs: a hazard may turn a missing input into a
class, such as class 0 of `earthquake`, rather than a missing result.  To
make the file smaller as well, compute it on a window around the zone, as
the `grids` guide shows.

## Statistics per zone

Compute the zones and the values on the same grid, then add up the pixels
of each zone with `np.bincount`.  On a large layer, do it a band of rows at
a time, as the `large-files` guide explains, so that memory stays small
whatever the size of the file:

```python
def bands(grid, rows):
    """Grids of successive bands of ``rows`` rows of ``grid``."""
    for top in range(0, grid.height, rows):
        yield geoai.Grid(
            grid.width, min(rows, grid.height - top),
            origin=(grid.origin[0], grid.origin[1] - top * grid.pixel_size[1]),
            pixel_size=grid.pixel_size, crs=grid.crs,
        )

grid = vulnerability.grid
n = len(names) + 1                       # 0 is outside every zone
pixels = np.zeros(n, int)
by_class = np.zeros((n, 6), int)         # pixels of each class 0 to 5
rows = max(1, 10_000_000 // grid.width)  # about 200 MB of arrays a band
for band in bands(grid, rows):
    z = zone.compute(band, nodata=0).to_numpy().astype("int32").ravel()
    v = vulnerability.compute(band, dtype="u8", nodata=0).to_numpy().ravel()
    valid = v > 0
    pixels += np.bincount(z[valid], minlength=n)
    codes = z[valid] * 6 + v[valid]       # zone and class in one number
    by_class += np.bincount(codes, minlength=n * 6).reshape(n, 6)

km2 = grid.pixel_size[0] * grid.pixel_size[1] / 1e6   # meters, as the CRS is UTM
print("outside every zone:", pixels[0], "pixels with data")
for k, name in enumerate(names, 1):
    if pixels[k]:
        print(f"{name}: {pixels[k] * km2:,.0f} km² with data,"
              f" {by_class[k, 4:].sum() / pixels[k]:.0%} in class 4 or 5")
```

- Zone numbers are computed as 32-bit floats, which hold every whole
  number up to 16 million exactly, then converted to integers for
  `bincount`.
- Means, shares, and counts add up across bands; medians and percentiles do
  not.  For those, keep a histogram of each zone, as `by_class` is here.
- Class numbers are labels, so their mean means nothing: report the share
  of each class in a zone.  Sum `weights` only for a measurement or an
  index, as `np.bincount(z[valid], weights=values[valid], minlength=n)`.
- Many pixels with data outside every zone mean that the polygons and the
  layer do not cover the same place, or are in different CRSs.
- On a layer stored with a scale factor, such as integers 0 to 10,000 for
  an index of 0 to 1, multiply the totals by the scale, or put thresholds
  in stored units, as the `inputs` guide shows.

On a projected grid, such as UTM, every pixel has the same area: its width
times its height, in square meters.  On a geographic grid, a pixel's area
shrinks toward the poles, so weight each row by its own area:

```python
pga = geoai.read("pga.tif")
classes = geoai.Catalog.load()["earthquake"].evaluate(pga=pga, land="land.tif")
zone_4326 = geoai.zones("districts.geojson", classes.grid.crs)

def row_km2(grid):
    """Area of a pixel of each row of a geographic grid, in km²."""
    width, height = grid.pixel_size
    top = grid.origin[1] - np.arange(grid.height) * height
    rings = np.sin(np.radians(top)) - np.sin(np.radians(top - height))
    return 6371.0088**2 * np.radians(width) * rings

g = classes.grid
z = zone_4326.compute(g, nodata=0).to_numpy().astype("int32")
area = np.broadcast_to(row_km2(g)[:, None], z.shape)
km2 = np.bincount((z * 6 + classes.to_numpy()).ravel(), weights=area.ravel(),
                  minlength=(len(names) + 1) * 6).reshape(-1, 6)
for k, name in enumerate(names, 1):
    print(name, "km² of classes 4 and 5:", round(km2[k, 4:].sum()))
```

`row_km2` treats the Earth as a sphere of its mean radius, which puts
areas within half a percent of those on the WGS 84 ellipsoid: the district
`D11` measures 8,256 km² here, 8,292 km² on the ellipsoid, and 8,292 km² on
the UTM grid above.

## Where boundaries come from

Use the boundary files the user gives.  When there are none, ask before
downloading any, and say which you propose:

- **geoBoundaries** (geoboundaries.org): administrative levels of most
  countries, open licenses, mostly CC BY 4.0, stated for each country.
- **GADM** (gadm.org): every country to fine levels, free for
  noncommercial use and not to be redistributed.
- **The national statistics or mapping agency**, often through the
  Humanitarian Data Exchange (data.humdata.org) as common operational
  datasets: the official names and codes.

Name the source, its date, and its license in the report.  Sources draw
coastlines and disputed borders differently, so areas may differ from
official figures by a few percent.  Never draw boundaries, or place
cities, from memory for anything but a label, and say so when you do.

## What geoai does not do

- **Other CRSs** than EPSG:4326 and the UTM zones of WGS 84: pyproj
  converts them, as the `interop` guide shows, once the user agrees to
  install it.
- **Other vector formats,** such as shapefiles or GeoPackages: `zones`
  reads GeoJSON, or a dict decoded from it.  Ask the user for GeoJSON, or
  to install a converter.
- **Buffers, intersections, and distances to lines:** these need shapely.
  For a zone around a point, such as everything within 5 km of a site, use
  the distance from the site's coordinates to each pixel center:
  `(xs - x)**2 + (ys - y)**2 < 5000**2` on a projected grid, with `xs` and
  `ys` the pixel centers of the window.
