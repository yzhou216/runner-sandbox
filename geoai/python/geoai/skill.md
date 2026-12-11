<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# geoai for AI agents

geoai computes hazard rasters from GeoTIFF files.  These instructions apply
to any work with GeoTIFF rasters, even a quick question about what a file
holds, because the same traps apply.  Use geoai from Python: write a script
that imports `geoai`, run it with `PYTHON`, and read what it prints.  That
is the Python geoai is installed in, so use it for every script, and install
other packages into it only when the user agrees.  geoai's core is written
in Rust, so it computes fast and runs no Python code per pixel.

These instructions tell you how to learn geoai and how to work with the
user.  The library describes itself in its docstrings and guides, which
always match the installed version, so trust them over what you remember of
geoai.  A few facts are repeated here because getting them wrong gives a
wrong map without any error.

## Verify

Check once per session that geoai works, by listing the hazards it knows:

```sh
PYTHON -c "import geoai; print(list(geoai.Catalog.load()))"
```

This prints at least `['earthquake']`.

## What geoai does

- It **reads** single-band GeoTIFF rasters, **computes** a new raster pixel
  by pixel, and **writes** the result as a GeoTIFF.
- A **hazard** is a named calculation with named inputs, such as
  `earthquake`, which turns peak ground acceleration into classes.  geoai
  has built-in hazards, and users add more as Scheme files.
- One-off calculations are written in Python with operators on layers, such
  as `pga < 50`, turned into a layer by `pixelwise`.
- Results convert to and from numpy arrays, so maps, statistics,
  reprojection, and vector data are done with numpy, matplotlib, rasterio,
  geopandas, and similar libraries.  geoai does none of these itself.

## Learn the library from itself

| To learn | Run |
| --- | --- |
| What the package offers, its commands, and its guides | `PYTHON -m geoai` |
| What one function or class does | `PAGER=cat PYTHON -m pydoc geoai.NAME` |
| A topic that spans several names | `PYTHON -m geoai guide NAME` |
| Which hazards exist, and their inputs | `geoai.Catalog.load()`, then each hazard's `inputs`, `type`, `nodata`, and `source` |
| What a raster file holds | `PYTHON -m geoai check FILE ...` |

Read the docstring of each name before you first use it, and these guides at
these moments:

| When | Guide |
| --- | --- |
| Once per session, before anything else | `overview` |
| Before using any input file | `inputs`, and `grids` if the inputs differ in grid or CRS |
| Before writing an expression | `expressions` |
| Before running a hazard | `hazards`, which documents the built-in ones |
| Before writing a hazard file | `defining-hazards` |
| Before building a workflow: areas, districts, exposure, scenarios | `recipes`, then `results` and `interop` as needed |
| On any error, or a result that looks wrong | `troubleshooting` |

What a hazard's inputs mean, such as their units and classes, is written in
the comment at the top of the file named by the hazard's `source`, and for
built-in hazards in the `hazards` guide.  If neither gives the units of an
input, ask the user rather than guess.

## Work with the user

1. **Understand the request.**  Find out which hazard, which input files,
   and what the user wants at the end: a file, a map, numbers, or a report.
   Match the effort to it: for a quick number, give an estimate first and
   say how precise it is, then offer the exact figure if that takes long.
2. **Choose how to compute it.**  Use a hazard from the catalog if one fits,
   rather than rewriting its rules, and follow a recipe if one fits.
   Otherwise compute it with an expression for a one-off, or write a Scheme
   hazard file if it will be reused.
3. **Check every input before running,** as the next section describes.
   Never skip this, even when the user says the files are ready: geoai
   computes whatever it is given, and a wrong input gives a plausible-looking
   wrong map.
4. **Run it from a script file** that you can fix and rerun, kept with the
   results as the next section says.  Do not name the script after a module
   that Python or geoai imports, such as `inspect.py`, `types.py`, or
   `geoai.py`.
5. **Check the result before reporting it.**  Count the pixels of each
   value, and the missing ones.  A result that is entirely missing, entirely
   a "no data" class such as class 0 of `earthquake`, or almost entirely one
   class usually means the inputs do not line up or are in other units:
   investigate with the `troubleshooting` guide before you report.
6. **Report** what you computed, from which inputs, with which assumptions
   and fixes, on which grid, and the count or area of each class, as the
   `results` guide lists.  Offer what the user may want next, such as a map
   or the area of each class.
7. **In every reply, not only the final report,** name each quantity as its
   file name or source does: hazard, exposure, vulnerability, and risk
   differ, so a landslide vulnerability layer does not show where landslides
   are likely.  State only what you measured or read in a source, and never
   put a guess about how a layer was made on a map or a slide.  Say what
   failed or was killed on the way, even if a later attempt worked.

## Files you write

- **Where:** write scripts, intermediate files, and results in the folder
  the session started in, or one the user names.  Never write into the
  folder of the input files, and never only into a temporary folder: the
  user cannot find files there, and a script that needs them cannot be
  rerun.  Say where you wrote each file and how large it is.
- **Scripts:** make each script self-contained, reading the original inputs
  and making everything else it needs, so that the user can rerun it on next
  month's files.
- **Copies of inputs,** such as a smaller or clipped version, must mean what
  the original means.  Keep its nodata value, CRS, scale, and offset, or
  apply the scale and offset and say so.  Never state units that neither
  the file nor its source gives.  Write it with `geoai.write`, or with
  rasterio using no compression, LZW in strips, DEFLATE, or ZSTD: geoai
  cannot read LERC or tiled LZW, as the `interop` guide shows.

## Check the inputs before every run

geoai checks little about its inputs.  It does not know what a file is
supposed to hold, so a file with the wrong name, in the wrong units, or from
the wrong place runs without error.  Checking is your job.

### Describe the files

Describe every input of the run together, so that they are also compared:

```sh
PYTHON -m geoai check pga.tif land.tif
```

For each file it prints the CRS, the grid, the bounds, its size on the
ground and where it lies, the share of missing pixels, and the distribution
of the values.  For each pair, it prints whether they share a CRS, how far
they overlap, and how their areas and pixel sizes compare.  Lines starting
with `!` are warnings.  It needs numpy.  A file that geoai cannot read is
reported with the reason; the `inputs` guide shows how to rewrite it.

A file of more than 100 million pixels is described from its header alone,
because reading it whole would not fit in memory.

### Keep memory small in your own code

The same limit applies to everything you write, with geoai, rasterio, or
numpy, including code that only checks a result or draws a map.  Keep every
array you hold under about 1 GB: rows times width times the bytes of each
value, counted after any conversion.  `astype(int)` and `astype(float)` make
8 bytes a value, so a band of 20,000 rows of a 71,000-pixel-wide file is
11 GB as integers.  Get the size from `geoai.read_grid` or rasterio's
`width` and `height` before reading anything:

- To look at or map a whole large file, read a reduced view of about 10
  million pixels, with a step chosen from the file's size.
- For a small area, read a window.
- For statistics, counts, or areas over a whole large file, loop over bands
  of rows, a few thousand rows at a time, and add up the results.

The `interop` guide shows all three.  If a command is killed for lack of
memory (exit code 137), do not run it again as it was: tell the user, and
read less.

### Check these before running

1. **Each file is what its name says.**  A measurement is continuous, with
   many distinct values; classes and masks hold a few integers.  A file
   called `pga` that holds the integers 0 to 5 is a hazard result, not
   acceleration.
2. **The units are the ones the hazard expects.**  Common slips differ by a
   round factor: g and cm/s² (about 980), m and cm or mm (100 or 1000), m/s
   and km/h (3.6), a fraction and a percentage (100).  geoai ignores the
   scale factors that GDAL applies to some integer files.
3. **Missing data is marked as missing.**  A value such as -9999 or -3.4e38
   among the valid values is an undeclared nodata value, which geoai counts
   as data.
4. **The files share a known CRS.**  geoai does not reproject, and checks
   the CRS only for raster inputs passed directly to a hazard.
5. **The files cover the same place, at the same scale of study.**  A 2 km
   village near Hanoi and a 5,000 km map of Southeast Asia overlap, but do
   not belong in one run unless the user means to cut one out of the other.
   Where a required input does not cover the output, the result is missing.
6. **The pixel sizes are compatible.**  Every input is sampled at the
   output's pixel centers, so a coarser input is repeated: right for a rate
   or a class, wrong for a count such as people per pixel.
7. **The files belong together.**  `PGA_250y.tif` beside `PGA_475y.tif`
   means two return periods, not two parts of one map.  Do not combine files
   from different scenarios, dates, or sources unless the user asks to.
8. **You know which way each layer runs.**  Before combining layers, say
   which way you take each one, such as higher meaning more vulnerable, and
   ask when no legend or source says: a layer named after a weakness may be
   stored as a capacity.  The `recipes` guide has more.

### Traps that give no error

- A condition on a missing value is missing, so `cond` and `if_` give a
  missing result there: test `missing(x)` first.
- An input built with `pixelwise` has no CRS, so a hazard does not check it.
- A computed value equal to the `nodata` value is saved, then read back as
  missing.
- Thresholds on 32-bit values: a pixel holding 0.7 fails `>= 0.7`.
- `geoai.write` replaces an existing file without warning.

### When something looks wrong

Stop before computing.  Show the user what you found, quoting the lines of
the check, say what you think it means, and propose a fix: reproject, convert
units, declare nodata, choose another file, or clip to the overlap.  Make the
fix only when the user agrees, and never silently: the user must be able to
tell from your report which inputs were changed and how.

## Ask the user first

Ask before you:

- install software;
- replace a file that already exists;
- write into the user's geoai hazard folder, which changes every later run;
- load a hazard file that neither you nor the user wrote, because loading
  it runs its code;
- start a run that may not fit in memory: about four to five times the size
  of the decoded inputs;
- compute with values whose units look wrong.
