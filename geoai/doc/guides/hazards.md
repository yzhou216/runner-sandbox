<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Hazards

How to find the hazards geoai knows, learn what their inputs mean, run them,
and check what they return, including the built-in earthquake hazard.

## The catalog

```python
import geoai

catalog = geoai.Catalog.load()
print(catalog, len(catalog), "earthquake" in catalog)
for name in catalog:
    hazard = catalog[name]
    print(hazard, hazard.type, hazard.nodata, hazard.description, hazard.source)
```

`Catalog.load()` loads, in this order, the hazards built into geoai, the
`.scm` files in the user's hazard folder, and the files or folders listed in
its argument, such as `Catalog.load(["flood.scm", "my_hazards/"])`.  A
hazard replaces any loaded earlier under the same name, so a user file can
replace a built-in hazard.  The user's folder is
`$XDG_CONFIG_HOME/geoai/hazards`, or `~/.config/geoai/hazards`, on Linux and
macOS alike, and `%APPDATA%\geoai\hazards` on Windows.  Files in a folder
load in name order; hidden files, whose names start with a dot, are skipped.

Loading a file runs it as a program, so load only files you trust.  A file
that fails to load makes `Catalog.load()` fail, naming the file and the line;
`Catalog.load(user=False)` and `Catalog.builtin()` leave out the user's
folder.  `catalog.add(hazard)` adds a hazard defined in Python.

`hazard.source` tells where a hazard comes from: the path of its file,
`"built-in"`, or `None` for one defined in Python.  Check it before trusting
a result: a hazard named `earthquake` loaded from the user's folder is not
the built-in one.

## What a hazard needs

```python
earthquake = catalog["earthquake"]
for each in earthquake.inputs:
    print(each.name, each.kind, "optional" if each.optional else "required")
```

Each input is a raster or a number, and required or optional.  `type` is the
sample type of the result, `u8` or `f32`; `nodata` is the value written where
the result is missing, or `None` if the hazard declares none; `description`
is the band description written with the result.

geoai records no units or class meanings.  The author of a hazard file
writes them in the comment at the top of the file, which you can read at
the path in `hazard.source`.  If they are not there, ask whoever provided the
hazard rather than guessing: a threshold applied to values in the wrong units
gives a plausible map that is wrong.

## The built-in earthquake hazard

`earthquake` classifies peak ground acceleration (PGA):

| Class | Where |
| --- | --- |
| 0 | No PGA and no land |
| 1 | Land without PGA |
| 2 | PGA below 50 |
| 3 | PGA from 50 to below 150 |
| 4 | PGA from 150 to below 300 |
| 5 | PGA of 300 or more |

- `pga` is required.  Its definition does not state the units.  The
  thresholds and the test data that comes with geoai, which runs from 49 to
  462, match PGA in cm/s² (gal): 300 cm/s² is about 0.3 g.  A PGA raster in
  g must be multiplied by 980.665 first, or every pixel lands in class 2.
- `land` is optional.  Land is wherever the land raster has data, whatever
  the value, 0 included; it only matters where PGA is missing, to tell
  class 1 from class 0.
- The result is `u8`, with no nodata value: class 0 is the "no data" class,
  so a missing PGA never stops the computation.  An input that covers the
  wrong place therefore gives class 0 or 1 everywhere, not an error.

## Running a hazard

```python
classes = earthquake.evaluate(pga="pga.tif", land="land.tif")
print(classes, classes.stats())
```

- **Inputs** are keyword arguments named after the inputs.  A raster input
  takes the path of a file or a layer, such as one from `geoai.read` or a
  computed `Raster`; a number input takes a finite number.  An expression is
  not accepted: pass it through `pixelwise` first.

- **An optional input is left out to leave it unbound.**  Passing `None` is
  an error.

- **The grid** of the result is the first positional argument, or else that
  of the first raster input in the order of the hazard's inputs:

  ```python
  from geoai import Grid

  manila = Grid(80, 100, origin=(120.8, 14.8), pixel_size=(0.005, 0.005), crs=geoai.Crs.WGS84)
  print(earthquake.evaluate(manila, pga="pga.tif").stats())
  ```

  The grid is positional only: `evaluate(grid=...)` is taken as an input
  called `grid`.

- **CRS:** a raster input whose CRS differs from the result's raises an
  error, since geoai does not reproject.  An input made by `pixelwise` has no
  CRS and escapes this check, so confirm its CRS yourself.

- Errors name the hazard and the cause, such as
  ``hazard `earthquake` requires input `pga` ``, or for a missing value in a hazard
  without nodata, the coordinates of such a pixel.

A hazard can only be used from the thread that loaded or defined it.  To
run hazards in several threads, load the catalog in each thread.

## Checking what came back

Count the pixels of each class before using a result:

```python
import numpy as np

counts = np.bincount(classes.to_numpy().ravel(), minlength=6)
for value, count in enumerate(counts):
    print(value, count, f"{count / counts.sum():.1%}")
```

Investigate before reporting when:

- **Nearly every pixel is in class 0 or 1,** or another "no data" class.
  The PGA input probably does not cover the output, is in another CRS, or is
  missing where it should not be.
- **Nearly every pixel is in one class.**  The input is probably in other
  units, such as g instead of cm/s², or the area is uniform.
- **A class never appears** that should.  For the earthquake hazard, class 2
  needs PGA below 50, which some PGA maps never reach.

The `results` guide covers areas, maps, and saving; the `recipes` guide,
complete workflows.
