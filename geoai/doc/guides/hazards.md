<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Hazards

How to find the hazards geoai knows, learn what their inputs mean, run them,
and check what they return, and how to write a hazard of your own.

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

Loading a file runs it as a program, so load only files you or the user
wrote or trust.  A file that fails to load makes `Catalog.load()` fail,
naming the file and the line; `Catalog.load(user=False)` and
`Catalog.builtin()` leave out the user's folder.  `catalog.add(hazard)` adds
a hazard defined in Python.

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
the path in `hazard.source`.  If they are not there, ask whoever provided
the hazard rather than guessing: a threshold applied to values in the wrong
units gives a plausible map that is wrong.

## The built-in earthquake hazard

geoai has no function that prints a definition; the built-in one is this
file, compiled into geoai:

```scheme
;; Earthquake hazard class from peak ground acceleration (PGA).  Class 0 is
;; where there is neither PGA nor land, 1 is land without PGA data, and 2
;; through 5 rank PGA from very low to high.  Land is wherever the optional
;; land mask has data.

(define-hazard (earthquake pga (optional land))
  (type u8)
  (description "earthquake_class")
  (pixelwise (pga land)
    (cond ((missing? pga) (if (missing? land) 0 1))
          ((< pga 50) 2)
          ((< pga 150) 3)
          ((< pga 300) 4)
          (else 5))))
```

| Class | Where |
| --- | --- |
| 0 | No PGA and no land |
| 1 | Land without PGA |
| 2 | PGA below 50 |
| 3 | PGA from 50 to below 150 |
| 4 | PGA from 150 to below 300 |
| 5 | PGA of 300 or more |

- **Units.**  `pga` is required, and the definition does not state its
  units.  The thresholds are meant for PGA in cm/s² (gal): 300 cm/s² is
  about 0.31 g.  A PGA raster in g, whose values are mostly below 1, must
  be multiplied by 980.665 first, or every pixel lands in class 2.  Check
  the units of the file, as the `inputs` guide shows, and ask the user when
  neither the file nor its source gives them.
- **Where the thresholds come from** is not recorded in geoai.  Do not cite
  a source for them in a report; say they are the built-in thresholds of
  geoai's `earthquake` hazard.
- **Land** is optional.  Land is wherever the land raster has data, whatever
  the value, 0 included; it only matters where PGA is missing, to tell
  class 1 from class 0.
- **No nodata.**  The result is `u8` with no nodata value: class 0 is the
  "no data" class, so a missing PGA never stops the computation.  An input
  that covers the wrong place therefore gives class 0 or 1 everywhere, not
  an error.

To see which class a few values fall in, evaluate the hazard on them,
rather than copying the thresholds into your own code:

```python
import numpy as np
from geoai import Grid, Raster

values = np.array([[49.9, 50, 149.9, 150, 299.9, 300, np.nan]], "float32")
row = Raster.from_numpy(values, Grid(7, 1))
print(earthquake.evaluate(pga=row).to_numpy())   # [[2 3 3 4 4 5 0]]
```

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
  manila = Grid(80, 100, origin=(120.8, 14.8), pixel_size=(0.005, 0.005), crs=geoai.Crs.WGS84)
  print(earthquake.evaluate(manila, pga="pga.tif").stats())
  ```

  The grid is positional only: `evaluate(grid=...)` is taken as an input
  called `grid`.

- **Large results.**  `evaluate` holds the result in memory.
  `evaluate_to(path, ...)` writes it to a file a band of rows at a time, so
  a result of any size fits:

  ```python
  earthquake.evaluate_to("earthquake_classes.tif", pga="pga.tif", land="land.tif")
  ```

- **CRS:** a raster input whose CRS differs from the result's raises an
  error, since geoai does not reproject.  An input made by `pixelwise` has no
  CRS and escapes this check, so confirm its CRS yourself.

- Errors name the hazard and the cause, such as
  ``hazard `earthquake` requires input `pga` ``, or for a missing value in a
  hazard without nodata, the coordinates of such a pixel.

A hazard can only be used from the thread that loaded or defined it.  To
run hazards in several threads, load the catalog in each thread.

## Checking what came back

Count the pixels of each class before using a result:

```python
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

The `reporting` guide covers areas, maps, and saving; the `recipes` guide,
complete workflows.

## Writing a hazard

For a one-off calculation, an expression in Python is enough, as the
`expressions` guide shows.  Write a hazard when the calculation will be
reused, shared, or run from other tools: a hazard file names the calculation
and its inputs, records the output type and nodata value, and documents the
units and classes where everyone who runs it can read them.

### A hazard file

```scheme
;; flood.scm: flood hazard class from water depth.
;;
;; depth: water depth in metres.  threshold: depth in metres above which a
;; pixel is flooded.  Classes: 0 dry, 1 flooded, 2 deeply flooded (more
;; than twice the threshold), 255 no depth data.

(define-hazard (flood depth (threshold number))
  (type u8)
  (nodata 255)
  (description "flood_class")
  (pixelwise (depth threshold)
    (cond ((missing? depth) 255)
          ((> depth ,(* 2 threshold)) 2)
          ((> depth threshold) 1)
          (else 0))))
```

```python
flood = geoai.Catalog.load(["flood.scm"])["flood"]
print(flood, flood.source)
print(flood.evaluate(depth="depth.tif", threshold=0.5).stats())
```

A definition has three parts:

1. **The signature** names the hazard and its inputs:
   `(define-hazard (name input ...)`.  An input is written `depth` for a
   raster, `(threshold number)` for a number, and `(optional land)` or
   `(optional factor number)` for one that may be left out.
2. **Declarations,** each at most once, set the output:
   - `(type u8)` or `(type f32)`, `f32` by default.  `u8` drops the
     fractional part of each value and fails on values outside 0 to 255.
   - `(nodata number)`, the value written where the result is missing.
     Without it, any missing pixel stops the computation with an
     error, so declare one unless every missing input is handled.
   - `(description "text")`, the band description, the hazard name by
     default.
3. **The body,** which runs once per evaluation with each input bound to its
   value: a raster, a number, or `#f` for an optional input left out.  It
   returns the raster of the hazard, usually from `pixelwise`.

Write the units of each input and the meaning of each class in the comment
at the top.  geoai stores neither, so that comment is the only place a user,
or an agent, can find them.

### pixelwise

`(pixelwise (name ...) expression)` computes `expression` at every pixel,
with each listed name standing for the value of its raster or number there.
A name used in the expression but not listed is an error when the hazard
runs.  The expression is not Scheme code; it may contain only finite numbers,
the listed names, and these forms:

- `(+ a b ...)`, `(- a b ...)`, `(* a b ...)`, `(/ a b ...)`,
  `(min a b ...)`, `(max a b ...)`, each with at least two operands.
- `(if condition a b)` and `(cond (condition a) ... (else b))`.
- Conditions: `(< a b)`, `(<= a b)`, `(> a b)`, `(>= a b)`, `(= a b)`,
  `(missing? a)`, and `not`, `and`, and `or` of conditions.  There is no
  `!=`; write `(not (= a b))`.

Missing values follow the rules in the `expressions` guide: test
`missing?` first, since a missing condition makes the result missing.

### Scheme around pixelwise

The body is ordinary Scheme, run once, so it can compute numbers and build
parts of the expression:

- `,expression` inside `pixelwise` inserts the value of a Scheme
  expression, computed once: `(> depth ,(* 2 threshold))` above.
- `(define ...)` in the body names a value, including an intermediate
  raster from another `pixelwise`.
- A procedure can build part of an expression.  Build lists with `list`
  rather than a nested quasiquote, which `pixelwise` does not accept inside
  `,@`.
- `(require "other.scm")` loads definitions from a file next to this one,
  which marks them with `(provide name ...)`.
- `(display value)` prints when the body runs, which helps when debugging.

```scheme
;; depth_classes.scm: depth classes from a list of thresholds in metres.
;; Classes: 1 below 0.2 m, 2 below 0.5 m, 3 below 1 m, 4 above, 255 no data.

(define thresholds '(0.2 0.5 1.0))

(define (clauses name limits)
  (map (lambda (limit class) (list (list '< name limit) class))
       limits
       '(1 2 3)))

(define-hazard (depth_classes depth (optional factor number))
  (type u8)
  (nodata 255)
  (define scale (if factor factor 1))
  (define scaled (pixelwise (depth scale) (* depth scale)))
  (pixelwise (scaled)
    (cond ((missing? scaled) 255)
          ,@(clauses 'scaled thresholds)
          (else 4))))
```

```python
depth_classes = geoai.Catalog.load(["depth_classes.scm"])["depth_classes"]
print(depth_classes.inputs)
print(depth_classes.evaluate(depth="depth.tif").stats())
# For a depth file in centimetres
print(depth_classes.evaluate(depth="depth.tif", factor=0.01).stats())
```

### Testing on a few pixels

Before running a hazard on real data, give it a row of pixels whose answers
you know, including missing values, values on each threshold, and extremes:

```python
depths = [[np.nan, 0.0, 0.5, 0.51, 1.0, 1.01, 50.0]]
row = Raster.from_numpy(np.array(depths, "float32"), Grid(7, 1))
got = flood.evaluate(depth=row, threshold=0.5).to_numpy()[0].tolist()
assert got == [255, 0, 0, 1, 1, 2, 2], got
```

A 32-bit raster stores most decimals approximately, so test values near a
threshold on both sides, as the `expressions` guide explains.

### Errors in hazard files

Errors at loading name the file, line, and column, with the faulty text
marked: unbalanced parentheses, an unknown input kind (only `raster` and
`number` exist), an unknown type (only `u8` and `f32`), a declaration given
twice, a nodata value the type cannot hold, a Scheme name that is not
defined, an input named twice, or a definition without a body.

Errors when the hazard runs name the hazard, and for `pixelwise`, the form
at fault: a name used but not listed, an unknown operator such as `sqrt`, a
body that returns something other than a raster, an `(error ...)` raised in
the body, or a value the output type cannot hold, given with the coordinates
of the pixel.

### Making a hazard available

Keep a hazard file with the user's scripts and pass its path to
`Catalog.load`, as above.  To make it available to every later run, it can
go in the user's hazard folder, `~/.config/geoai/hazards` on Linux and
macOS, where `Catalog.load()` and the `geoai` command find it.  Ask the user
before writing there: it changes every later run, a file there with the
name of a built-in hazard replaces it, and a file that fails to load makes
every `Catalog.load()` fail until it is fixed or removed.  Test a file from
its own path before moving it there.

### Hazards defined in Python

The `geoai.hazard` decorator defines a hazard from a Python function, which
runs once per evaluation, receives a layer, a number, or `None` for each
input, and returns a layer or an expression:

```python
from geoai import Input, cond, missing

@geoai.hazard(type="u8", nodata=255,
              inputs=["depth", Input("threshold", "number")])
def flood_py(depth, threshold):
    return cond(
        (missing(depth), 255),
        (depth > 2 * threshold, 2),
        (depth > threshold, 1),
        else_=0,
    )

print(flood_py.evaluate(depth="depth.tif", threshold=0.5).stats())
```

Such a hazard lives only as long as the Python session: it has no file, its
`source` is `None`, and it cannot be loaded by other tools.  Without
`inputs`, every parameter becomes a raster input, and a parameter with a
default value becomes an optional raster input, whose default is never used:
the function receives `None` when the input is left out.  The layers it
receives have no grid of their own.
