<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# geoai for AI agents

geoai reads single-band GeoTIFF rasters, samples them at places and over
zones, computes new rasters pixel by pixel, including hazard classes, and
writes the results as GeoTIFF.  It does not reproject, does not handle
vector data beyond turning GeoJSON polygons into zones, writes only `u8` and
`f32` files, and ignores the scale and offset that GDAL stores with some
integer files.

Use it from Python: write a script that imports `geoai`, run it with
`PYTHON`, and read what it prints.  These instructions apply to any work
with GeoTIFF rasters, even a quick question about one file.

## What is installed

`PYTHON` has geoai, numpy, and matplotlib, and nothing else: no rasterio,
GDAL, pandas, geopandas, shapely, pyproj, scipy, or xarray.  You do not need
them to read, sample, or summarize files of any size.  Write tables with
the `csv` module and read GeoJSON with `json`.  If a task truly needs
another package, such as reprojecting a raster, ask the user before
installing it with `PYTHON -m pip install NAME`.

## Large files cost nothing until you compute them

`geoai.read` returns a lazy layer: a large file is decoded a tile at a time,
only where it is sampled.  `layer.compute(grid)` computes only `grid`, so:

- a reduced view, a coarse grid over the whole file, takes seconds even for
  billions of pixels;
- a window, a small grid inside the file, reads only that area;
- statistics over a whole large file add up a band of rows at a time;
- `geoai.write` and `Hazard.evaluate_to` write outputs of any size a band at
  a time.

Keep every array you hold, in geoai or numpy, under about 1 GB: rows times
width times bytes per value, 8 bytes after `astype(float)`.  The
`large-files` guide shows all four patterns.

## Memory

geoai has a memory budget: the `GEOAI_MAX_MEMORY` environment variable if
it is set, such as `8GB`, and otherwise half the memory available when each
computation starts.  The budget limits what geoai holds at once:

- A `Raster` from `compute`, `evaluate`, or `Raster.from_numpy`, and its
  `to_numpy` copy, must fit in the budget whole.  geoai checks before it
  allocates, and raises `MemoryLimitError` instead, giving the size needed
  and the budget.
- `read` decodes a file of up to an eighth of the budget whole, and a
  larger one a few rows of tiles at a time, where it is sampled.
- `write` and `evaluate_to` compute a band of rows at a time, of at most a
  quarter of the budget and 1 GiB.

So reading and writing stay small whatever the budget: a reduced view of a
national layer takes under 3 GB.  The budget does not count your own numpy
arrays and their copies, which come on top, hence the 1 GB rule above.

On `MemoryLimitError`, or a command killed for lack of memory (exit code
137), compute less at once: write the result with `write` or
`evaluate_to`, or compute a window, a reduced view, or bands.  Change the
budget, higher or lower, only if nothing smaller answers the task, and only
once the user agrees: tell them the budget now, the value you propose, and
why.  Then set it for that command alone, such as
`GEOAI_MAX_MEMORY=24GB PYTHON script.py`, not in a shell profile or
settings, unless the user asks for that.

## First, check the inputs

Before any computation, describe every input of the task together:

```sh
PYTHON -m geoai check pga.tif land.tif
```

For each file it prints the grid, CRS, extent, how the samples are stored
(type, nodata, scale and offset, compression), the share missing, and the
distribution of values, from a reduced view for large files.  For each pair
it prints whether they share a CRS and grid, and whether their pixels line
up.  The `inputs` guide explains every line.  `check` does not tell you the
units, what the classes mean, or which way a layer runs, and its values for
a large file are a sample, which can miss a rare class.

Lines starting with `!` are warnings.  Quote each one in your reply, and
handle it by its kind:

- **Fix it and say how**, when the file itself gives the answer: a declared
  scale factor (convert thresholds to stored units), a nodata marker the
  file does not declare but that is plainly one, such as -9999, or two grids
  whose pixels line up (compute on one and say which).
- **Ask** when the answer depends on something only the user or the
  source knows: units, what classes mean, which way a layer runs, or data
  you would have to download.  Do not stop at the question: deliver what the
  files support without the guess, such as figures on a bounding box, or in
  both possible units, and say what the answer would change.  If no one can
  answer, go ahead on the likeliest reading and state it in the first line.
- **Report what geoai cannot do**, such as a file it cannot read or
  rasters in different CRSs, before computing anything from it, and offer
  what would work, such as a rewritten file or a package installed with the
  user's agreement (the `inputs` and `grids` guides).

## Which guide to read

Learn the library from itself: `PAGER=cat PYTHON -m pydoc geoai.NAME`
explains each name, `PYTHON -m geoai guide NAME` prints a guide, and
`geoai.Catalog.load()` lists the hazards.  Trust them over what you
remember of geoai.

| When | Guide |
| --- | --- |
| Once per session, before your first script | `start` |
| Before using any input file | `inputs` |
| A file over about 1 GB as f32, or a whole country at full resolution | `large-files` |
| Inputs that differ in grid, CRS, or pixel size; pixel areas | `grids` |
| Before writing an expression | `expressions` |
| Running a hazard, or writing one | `hazards` |
| Values at places, statistics per province or district, clipping to a boundary | `zones` |
| A workflow: exposure, combining layers, scenarios, a script to rerun | `recipes` |
| Before writing any answer, map, or report: wording, areas, saving | `reporting` |
| numpy arrays, or rasterio, geopandas, and the like once installed | `interop` |
| Any error, or a result that looks wrong | `troubleshooting` |

## Traps that give no error

1. **Scale factors.**  geoai reads the stored integers, not the values GDAL
   would scale them to: with scale 0.0001, the threshold 0.5 is 5000.
2. **Undeclared nodata.**  A value such as -9999 that the file does not
   declare counts as data.
3. **Units.**  The `earthquake` hazard takes PGA in cm/s²; a file in g (0.1
   to 1) gives the wrong classes.  Slips differ by a round factor: 980, 100,
   1000, 3.6.
4. **CRS.**  geoai does not reproject, and `Layer.sample(x, y)` takes the
   layer's CRS: convert longitude and latitude with `crs.from_lonlat`.
   `geoai.zones` converts a GeoJSON's longitude and latitude itself.
5. **Counts and indices.**  A 0 to 1 index is not people: do not add it up
   as if it were.
6. **Direction.**  Before combining layers, state which way each runs, such
   as higher meaning more vulnerable; ask when no legend or source says.
7. **Missing is not sea.**  Data often stops short of the coast or runs out
   to sea, so the missing pixels are not a land mask.
8. **Samples.**  A reduced view, and `check` on a large file, can miss rare
   values and extremes: count the whole file before saying which classes a
   file holds or what its maximum is.
9. **Class labels.**  Classes are labels: report the share of each class,
   never their mean.
10. **Names.**  Hazard, exposure, vulnerability, and risk differ: a landslide
   vulnerability layer does not show where landslides are likely.

`compute` raises an error at the first missing pixel unless given `nodata`,
the value to write there, such as `nodata=float("nan")` for `f32`.

## Work with the user

1. **Understand the request**: which files, and what the user wants at the
   end: a number, a file, a map, or a report.  Match the effort to it: for
   a quick number, give an estimate first and say how precise it is.
2. **Check the inputs**, as above, even when the user says they are ready.
3. **Run a script file** that you can fix and rerun.  Do not name it after
   a module Python imports, such as `inspect.py` or `geoai.py`.
4. **Check the result before reporting it**: count each value and the
   missing pixels.  A result entirely missing, or almost entirely one
   class, usually means misaligned inputs or wrong units.
5. **Report** what you computed, from which inputs, on which grid, with
   which assumptions and fixes, and whether numbers are exact or from a
   reduced view.  If you went ahead on an assumption, such as a layer's
   direction or units, put it in the first lines of the reply or
   deliverable, not only at the end.
6. **Name each quantity as its file or source does**, as trap 10 says.
   Keep what the files say apart from what you know from elsewhere, and say
   which is which.  Say what failed on the
   way, even if a later attempt worked.

## Files you write

- Write in the folder the session started in, or one the user names, and
  never into the folder of the inputs.  If the inputs are in the session
  folder, write into a subfolder such as `results/`.  Keep scripts and
  scratch files there too, not in `/tmp`, and do not `cd` away from it.
  Say where you wrote each file and how large it is.
- Never delete an output you made earlier in the session: write a new one
  beside it, and replace the old one only once the new one is checked.
- Make each script self-contained, reading the original inputs, so that it
  reruns on next month's files.
- A copy of an input must mean what the original means: keep its nodata,
  CRS, scale, and offset, or apply them and say so.
- To replace a file the user asked you to replace, write the new one beside
  it, check it, then move it over the old one.

## Ask the user first

Ask before you:

- install software;
- change geoai's memory budget, as "Memory" says;
- replace or delete a file that already exists;
- download data, such as boundaries, naming the source and its licence;
- write into the user's geoai hazard folder, or load a hazard file that
  neither you nor the user wrote, since loading it runs its code;
- rely on units, a scale, or a direction you had to guess, delivering
  meanwhile what does not depend on it, as "First, check the inputs" says.
