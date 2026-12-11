<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Recipes

Complete workflows built from geoai, numpy, and Python's standard library:
describing a folder of files, statistics of one raster, hazard classes and
their areas, exposed population, combining layers into an index or a risk
matrix, scenario change, threshold sensitivity, and a script to rerun on
next month's files.

Each recipe runs in geoai's own Python, which has numpy and matplotlib, and
says if it needs anything else.  None needs rasterio, pandas, or geopandas.
Statistics by district or at sites are in the `zones` guide, and files too
large to compute whole, such as national layers of billions of pixels, in
the `large-files` guide: the recipes here compute whole files, and the same
code runs a band of rows at a time there.

The recipes share these helpers:

```python
import csv
from pathlib import Path

import numpy as np
import geoai
from geoai import Raster, cond, if_, maximum, missing, pixelwise

def pixel_km2(grid):
    """Area of the pixels of each row of ``grid``, in km², as a column that
    broadcasts over the columns: the same everywhere on a projected grid in
    meters, and smaller toward the poles on a geographic one."""
    width, height = grid.pixel_size
    if grid.crs is not None and grid.crs.is_projected:
        return np.full((grid.height, 1), width * height / 1e6)
    top = grid.origin[1] - np.arange(grid.height) * height
    rings = np.sin(np.radians(top)) - np.sin(np.radians(top - height))
    return (6371.0088**2 * np.radians(width) * rings)[:, None]

def total_by(groups, weights, length):
    """Sum of ``weights`` for each value of ``groups``, an array of whole
    numbers, for the values 0 to ``length - 1``."""
    weights = np.broadcast_to(weights, groups.shape)
    return np.bincount(groups.ravel(), weights=weights.ravel(), minlength=length)

earthquake = geoai.Catalog.load()["earthquake"]
```

## Describing a folder of files

Needs: nothing beyond geoai.  When the user asks what some files hold,
describe them all at once, without computing anything else:

```sh
python -m geoai check *.tif
```

For each file, report what `check` shows: the CRS and where the file lies,
its pixel size, how its values are stored (the sample type, the nodata
value, and any scale factor), the share of missing pixels, and the range
and kind of values: classes, a mask, or a measurement.  Quote its `!`
lines.  Then say what the file seems to be, from its name, its band
description, and its values, and what you cannot tell from the file, such
as units, the direction of an index, or the year: ask rather than guess.
Report pairs of files that do not share a grid, as `check` lists them.

## Statistics of one raster

Needs: nothing beyond geoai and numpy.

```python
pga = geoai.read("pga.tif").compute(nodata=float("nan"))
values = pga.to_numpy()
valid = values[~np.isnan(values)]
stats = pga.stats()
print(f"{stats.count} pixels with data, {1 - valid.size / values.size:.1%} missing")
print(f"min {stats.min:.1f}, mean {stats.mean:.1f}, max {stats.max:.1f}")
print("5th, 50th and 95th percentiles:", np.percentile(valid, [5, 50, 95]).round(1))
```

`stats` gives the count, minimum, maximum, and mean; numpy gives the rest.
Keep 32-bit floats with NaN for missing pixels, as here: converting to
integers or 64-bit floats doubles the memory.  A file stored with a scale
factor gives stored values: multiply them by the scale before reporting, as
the `inputs` guide shows.

## Hazard classes and their areas

Needs: nothing beyond geoai and numpy.

```python
classes = earthquake.evaluate(pga="pga.tif", land="land.tif")
c = classes.to_numpy()
counts = np.bincount(c.ravel(), minlength=6)
km2 = total_by(c, pixel_km2(classes.grid), 6)
for value in range(6):
    print(f"class {value}: {counts[value]:,} pixels, {km2[value]:,.0f} km²,"
          f" {km2[value] / km2.sum():.1%}")
geoai.write(classes, "earthquake_classes.tif", description="earthquake_class")
```

Check the inputs first, as the `inputs` guide describes, and the class
counts after, as the `hazards` guide describes.  Areas by district are in
the `zones` guide.

## Exposed population

Needs: nothing beyond geoai and numpy.  Population rasters usually hold
people per pixel at a coarser resolution than the hazard.  Computing such
counts on the finer hazard grid repeats each count in every fine pixel,
multiplying the total, so bring the hazard to the population grid instead,
or turn counts into densities:

```python
population = geoai.read("population.tif")
pop_grid = population.grid
people = population.compute(nodata=float("nan")).to_numpy()
counted = np.nan_to_num(people)

# The hazard at each population cell: the highest class in the cell
fine = earthquake.evaluate(pga="pga.tif", land="land.tif")
factor = round(pop_grid.pixel_size[0] / fine.grid.pixel_size[0])        # 10 here
assert fine.grid.shape == (pop_grid.height * factor, pop_grid.width * factor)
assert fine.grid.origin == pop_grid.origin
blocks = fine.to_numpy().reshape(pop_grid.height, factor, pop_grid.width, factor)
highest = blocks.max(axis=(1, 3))
print("people by highest class:", total_by(highest, counted, 6).round(0))

# Or: density per km², which may be repeated, times the area of each fine pixel
density = Raster.from_numpy((people / pixel_km2(pop_grid)).astype("float32"), pop_grid)
fine_people = density.compute(fine.grid).to_numpy() * pixel_km2(fine.grid)
print("people spread evenly:", total_by(fine.to_numpy(), fine_people, 6).round(0))
print("total:", round(counted.sum()))
```

The first method assigns everyone in a cell to its highest class, a cautious
choice; the second spreads people evenly over the cell.  Neither knows where
in the cell people live, so say which was used.  Both need the two grids to
share edges: check the origins and the ratio of pixel sizes first.

A population layer may also be an index, such as a density scaled from 0 to
1, rather than people per pixel.  An index cannot be summed into a number
of people: report shares of area or means instead, and say why.

## Combining layers

Needs: nothing beyond geoai and numpy.  Before combining, write down which
way each layer runs, such as higher meaning more hazardous or more
vulnerable, and ask the user when no legend, data dictionary, or source
says: a layer named after a weakness, such as low economic activity, may
still be stored as a capacity, where higher is better, and must then be
inverted.  Put the direction you used in the first lines of the result.

Class layers combine with expressions on one grid:

```python
quake = earthquake.evaluate(pga="pga.tif")
depth = geoai.read("depth.tif")
flood = pixelwise(cond((missing(depth), 0), (depth < 0.1, 1), (depth < 0.5, 2),
                       (depth < 1.5, 3), else_=4))

# The higher class, and both high at once
worst = pixelwise(maximum(quake, flood)).compute(dtype="u8")
both = pixelwise(if_((quake >= 4) & (flood >= 3), 1, 0)).compute(dtype="u8")
print(np.bincount(worst.to_numpy().ravel()), both.to_numpy().sum())
```

A composite index rescales each layer to 0 to 1 in the same direction, then
takes a weighted mean.  Choose the bounds from the values, as `check` or
`stats` gives them, and state the weights:

```python
pga = geoai.read("pga.tif")
shaking = (pga - 50.0) / (450.0 - 50.0)       # cm/s², the range of pga.tif
water = depth / 3.0                           # 0 to 3 m; both: higher is worse
index = pixelwise(0.6 * shaking + 0.4 * water).compute(nodata=float("nan"))
print(index.stats())
```

A layer stored as a capacity enters as `1 - capacity`.  A layer stored as
integers with a scale factor, such as 0 to 10,000 for 0 to 1, enters as
`layer * 0.0001`.  Compare the layers' distributions before averaging: a
layer whose values are mostly high dominates an equal-weight average, and
two layers that rise where the other falls cancel out.

A risk matrix gives a class for each pair of classes.  Write it as a table,
so the user can read and change it, and apply it with numpy:

```python
# Rows: earthquake class 0 to 5; columns: flood class 0 to 4
matrix = np.array([
    [0, 0, 0, 0, 0],      # no data
    [0, 1, 1, 2, 2],      # land without PGA
    [1, 1, 1, 2, 3],      # PGA below 50
    [1, 1, 2, 3, 3],
    [2, 2, 3, 3, 4],
    [2, 3, 3, 4, 4],      # PGA of 300 or more
], dtype="uint8")
q = quake.to_numpy()
f = flood.compute(quake.grid, dtype="u8").to_numpy()
risk = Raster.from_numpy(matrix[q, f], quake.grid)
print(np.bincount(risk.to_numpy().ravel(), minlength=5))
```

On a file too large to hold, apply the matrix a band at a time, as the
`large-files` guide shows, or write it as one `cond` per risk class.  Only
combine layers on one grid and in one CRS; the result takes the grid of
the first operand.

## Scenario change

Needs: nothing beyond geoai and numpy.  Run the same hazard on two
scenarios, such as two return periods, and compare pixel by pixel:

```python
now = earthquake.evaluate(pga="pga.tif", land="land.tif")
later = earthquake.evaluate(now.grid, pga="pga_475y.tif", land="land.tif")
a, b = now.to_numpy(), later.to_numpy()
table = np.bincount((a * 6 + b).ravel(), minlength=36).reshape(6, 6)
print("rows: 250-year class, columns: 475-year class")
print(table)
change = pixelwise(later - now).compute()   # floats, so it may be negative
print(change.stats())
```

Passing the grid of the first result keeps both on the same pixels.  Report
the pixels that changed class, and in which direction, from the table.

## Threshold sensitivity

Needs: nothing beyond geoai and numpy.  Building an expression is free and
computing one is fast, so try thresholds in a loop:

```python
pga = geoai.read("pga.tif")
print("threshold, then pixels of classes 0 to 3")
for high in (150, 175, 200, 225):
    layer = pixelwise(cond((missing(pga), 0), (pga < 100, 1), (pga < high, 2), else_=3))
    counts = np.bincount(layer.compute(dtype="u8").to_numpy().ravel(), minlength=4)
    print(high, *counts)
```

## A script to rerun every month

Needs: nothing beyond geoai and numpy.  A script that the user reruns on
next month's file reads only the original input, checks it, refuses to
overwrite an earlier result, and says what it did:

```python
"""Area of each flood depth class, for one month's depth file.

Run as: python flood_summary.py DEPTH.tif OUTPUT_FOLDER
"""
import sys

def summarize(depth_path, out_folder):
    depth = geoai.read(depth_path)
    grid = depth.grid
    stats = depth.compute(nodata=float("nan")).stats()
    if stats is None:
        sys.exit(f"{depth_path}: every pixel is missing")
    if stats.min < 0 or stats.max > 50:
        sys.exit(f"{depth_path}: depths from {stats.min} to {stats.max} are not"
                 " meters of water: check the units and the nodata value")
    out = Path(out_folder)
    out.mkdir(exist_ok=True)
    table = out / f"{Path(depth_path).stem}_classes.csv"
    if table.exists():
        sys.exit(f"{table} exists: move it away to recompute it")
    classes = pixelwise(cond(
        (missing(depth), 0), (depth < 0.1, 1), (depth < 0.5, 2), (depth < 1.5, 3),
        else_=4,
    )).compute(dtype="u8")
    km2 = total_by(classes.to_numpy(), pixel_km2(grid), 5)
    with open(table, "w", newline="") as file:
        rows = csv.writer(file)
        rows.writerow(["class", "depth_m", "km2"])
        labels = ["missing", "<0.1", "0.1-0.5", "0.5-1.5", ">=1.5"]
        for value, label in enumerate(labels):
            rows.writerow([value, label, round(km2[value], 1)])
    geoai.write(classes, out / f"{Path(depth_path).stem}_classes.tif")
    print(f"wrote {table} and the class raster, from {depth_path} on {grid}")

if __name__ == "__main__":
    summarize(*sys.argv[1:])
```

Here it runs on this month's file:

```python
summarize("depth.tif", "monthly")
print(Path("monthly/depth_classes.csv").read_text())
```

Keep the checks: next month's file may come in other units, with another
nodata value, or on another grid, and a script that checks nothing turns
any of those into a plausible table.
