<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Recipes

Complete workflows built from geoai and common Python libraries: hazard
classes with areas, statistics by district, exposed population, combined
hazards, scenario change, threshold sensitivity, values at sites, clipping,
and large areas.

Each recipe starts from files and ends with a table, a map, or a file.  They
share these helpers, from the `interop` and `results` guides:

```python
import numpy as np
import pandas as pd
import geoai
from geoai import Raster, cond, if_, maximum, missing, pixelwise
from rasterio.crs import CRS
from rasterio.transform import Affine

def transform_of(grid):
    (west, north), (width, height) = grid.origin, grid.pixel_size
    return Affine(width, 0, west, 0, -height, north)

def crs_of(grid):
    return CRS.from_epsg(grid.crs.code) if grid.crs else None

def pixel_area_km2(grid):
    """Area of each pixel of a geographic grid, in km², as a 2-D array."""
    width, height = grid.pixel_size
    top = grid.origin[1] - np.arange(grid.height) * height
    bands = np.sin(np.radians(top)) - np.sin(np.radians(top - height))
    rows = 6371.0088**2 * np.radians(width) * bands
    return np.repeat(rows[:, None], grid.width, axis=1)

earthquake = geoai.Catalog.load()["earthquake"]
```

## Hazard classes and their areas

```python
classes = earthquake.evaluate(pga="pga.tif", land="land.tif")
c = classes.to_numpy()
area = pixel_area_km2(classes.grid)
summary = pd.DataFrame({
    "pixels": pd.Series(c.ravel()).value_counts().sort_index(),
    "km2": pd.Series(area.ravel()).groupby(c.ravel()).sum().round(0),
})
summary["share"] = (summary.km2 / summary.km2.sum()).round(3)
print(summary)
geoai.write(classes, "earthquake_classes.tif", description="earthquake_class")
```

Check the inputs first, as the `inputs` guide describes, and the class
counts after, as the `hazards` guide describes.

## Statistics by district

Rasterize the districts onto the result's grid, then group the pixels:

```python
import geopandas as gpd
from rasterio import features

districts = gpd.read_file("districts.geojson").to_crs(crs_of(classes.grid))
numbered = ((g, number) for number, g in enumerate(districts.geometry, 1))
zones = features.rasterize(numbered, out_shape=classes.grid.shape,
                           transform=transform_of(classes.grid), fill=0,
                           dtype="int32")
pga = geoai.read("pga.tif").compute(classes.grid, nodata=float("nan")).to_numpy()

table = pd.DataFrame({"zone": zones.ravel(), "class": c.ravel(),
                      "km2": area.ravel(), "pga": pga.ravel()})
table = table[table.zone > 0]
by_district = table.pivot_table(index="zone", columns="class", values="km2",
                                aggfunc="sum", fill_value=0)
by_district["mean_pga"] = table.groupby("zone").pga.mean()
by_district.index = districts.district.iloc[by_district.index - 1].values
print(by_district.round(1))
```

A pixel belongs to the district containing its center.  Districts much
smaller than a pixel may get no pixels at all; use a finer grid, or
`features.rasterize(..., all_touched=True)` to count every pixel they touch.

## Exposed population

Population rasters usually hold people per pixel at a coarser resolution
than the hazard.  Computing such counts on the finer hazard grid repeats
each count in every fine pixel, multiplying the total, so bring the hazard
to the population grid instead, or turn counts into densities:

```python
population = geoai.read("population.tif")
pop_grid = population.grid
people = population.compute(nodata=float("nan")).to_numpy()

# The hazard at each population cell: the highest class in the cell
fine = earthquake.evaluate(pga="pga.tif", land="land.tif")
factor = round(pop_grid.pixel_size[0] / fine.grid.pixel_size[0])        # 10 here
assert fine.grid.shape == (pop_grid.height * factor, pop_grid.width * factor)
assert fine.grid.origin == pop_grid.origin
blocks = fine.to_numpy().reshape(pop_grid.height, factor, pop_grid.width, factor)
highest = blocks.max(axis=(1, 3))

exposed = pd.Series(people.ravel()).groupby(highest.ravel()).sum().round(0)
print(exposed, "total", round(np.nansum(people)))

# Or: density per km², which may be repeated, times the area of each fine pixel
per_km2 = (people / pixel_area_km2(pop_grid)).astype("float32")
density = Raster.from_numpy(per_km2, pop_grid)
fine_people = density.compute(fine.grid).to_numpy() * pixel_area_km2(fine.grid)
print(pd.Series(fine_people.ravel()).groupby(fine.to_numpy().ravel()).sum().round(0),
      "total", round(fine_people.sum()))
```

The first method assigns everyone in a cell to its highest class, a cautious
choice; the second spreads people evenly over the cell.  Neither knows where
in the cell people live, so say which was used.  Both need the two grids to
share edges: check the origins and the ratio of pixel sizes first.

## Combining hazards

Combine class rasters on one grid with expressions:

```python
quake = earthquake.evaluate(pga="pga.tif")
depth = geoai.read("depth.tif")
flood = pixelwise(cond((missing(depth), 0), (depth < 0.1, 1), (depth < 0.5, 2),
                       (depth < 1.5, 3), else_=4))

# The higher class, both high at once, and a weighted index
worst = pixelwise(maximum(quake, flood)).compute(dtype="u8")
both = pixelwise(if_((quake >= 4) & (flood >= 3), 1, 0)).compute(dtype="u8")
index = pixelwise(0.6 * quake + 0.4 * flood).compute()
print(np.bincount(worst.to_numpy().ravel()), both.to_numpy().sum(), index.stats())
```

Only combine classes on comparable scales, and state the weights.  The
inputs must share a CRS; the result takes the grid of the first operand.

State which way each layer runs, such as higher meaning more vulnerable,
and ask the user when no legend, data dictionary, or source says: a layer
named after a weakness, such as low economic activity, may still be stored
as a capacity, where higher is better, and then must be inverted before it
is added.  Compare the layers' distributions before averaging them, too: a
layer whose values are mostly high dominates an equal-weight average, and
two layers that rise where the other falls cancel out.

## Scenario change

Run the same hazard on two scenarios, such as two return periods, and
compare pixel by pixel:

```python
now = earthquake.evaluate(pga="pga.tif", land="land.tif")
later = earthquake.evaluate(now.grid, pga="pga_475y.tif", land="land.tif")
print(pd.crosstab(pd.Series(now.to_numpy().ravel(), name="250-year"),
                  pd.Series(later.to_numpy().ravel(), name="475-year")))
change = pixelwise(later - now).compute()   # floats, so it may be negative
print(change.stats())
```

Passing the grid of the first result keeps both on the same pixels.

## Threshold sensitivity

Building an expression is free and computing one is fast, so try thresholds
in a loop:

```python
pga = geoai.read("pga.tif")
rows = []
for high in (150, 175, 200, 225):
    layer = pixelwise(cond((missing(pga), 0), (pga < 100, 1), (pga < high, 2), else_=3))
    counts = np.bincount(layer.compute(dtype="u8").to_numpy().ravel(), minlength=4)
    rows.append({"threshold": high, **{f"class {k}": int(n) for k, n in enumerate(counts)}})
print(pd.DataFrame(rows))
```

## Values at sites

```python
sites = pd.read_csv("sites.csv")
sites["pga"] = [pga.sample(lon, lat) for lon, lat in zip(sites.lon, sites.lat)]
sites["class"] = [classes.sample(lon, lat) for lon, lat in zip(sites.lon, sites.lat)]
print(sites)
```

`sample` takes coordinates in the layer's CRS, and returns `None`, shown as
NaN in pandas, where the value is missing or the site is outside the grid.
Sampling takes about half a microsecond per site.

## Clipping to an area

To keep a result only inside a polygon, mask the result rather than the
inputs: a hazard often turns a missing input into a class, such as class 0
for the earthquake hazard, rather than a missing result.

```python
inside = features.geometry_mask([districts.geometry[4]], out_shape=classes.grid.shape,
                                transform=transform_of(classes.grid), invert=True)
mask = Raster.from_numpy(inside.astype("uint8"), classes.grid, 0)  # 0: missing
clipped = pixelwise(if_(missing(mask), None, classes)).compute(dtype="u8", nodata=255)
geoai.write(clipped, "classes_in_district.tif")
counts = np.bincount(clipped.to_numpy().ravel())
print({value: n for value, n in enumerate(counts) if n})
```

To make the file smaller as well, compute on a window around the polygon, as
the `grids` guide shows.

## Large areas

`read` holds each input in memory, but results can be computed and saved in
tiles, which bounds the memory of the output and its numpy copies:

```python
pga = geoai.read("pga.tif")
grid = pga.grid
tile = 200
counts = np.zeros(6, int)
for top in range(0, grid.height, tile):
    for left in range(0, grid.width, tile):
        origin = (grid.origin[0] + left * grid.pixel_size[0],
                  grid.origin[1] - top * grid.pixel_size[1])
        part = geoai.Grid(min(tile, grid.width - left),
                          min(tile, grid.height - top), origin=origin,
                          pixel_size=grid.pixel_size, crs=grid.crs)
        part_classes = earthquake.evaluate(part, pga=pga)
        counts += np.bincount(part_classes.to_numpy().ravel(), minlength=6)
print(counts)
```

Tiles on the input's pixel edges give exactly the result of one run.  For
inputs too large to read whole, read windows with rasterio, as the `interop`
guide shows.
