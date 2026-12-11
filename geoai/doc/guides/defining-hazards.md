<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Defining hazards

How to write a hazard in a Scheme file, test it on a few pixels, read its
errors, and make it available to every later run.

## When to define a hazard

For a one-off calculation, an expression in Python is enough, as the
`expressions` guide shows.  Define a hazard when the calculation will be
reused, shared, or run from other tools: a hazard file names the calculation
and its inputs, records the output type and nodata value, and documents the
units and classes where everyone who runs it can read them.

## A hazard file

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
import geoai

catalog = geoai.Catalog.load(["flood.scm"])
flood = catalog["flood"]
print(flood, flood.source)
result = flood.evaluate(depth="depth.tif", threshold=0.5)
print(result.stats())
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

## pixelwise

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

## Scheme around pixelwise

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

## Testing on a few pixels

Before running a hazard on real data, give it a row of pixels whose answers
you know, including missing values, values on each threshold, and extremes:

```python
import numpy as np
from geoai import Grid, Raster

depths = [[np.nan, 0.0, 0.5, 0.51, 1.0, 1.01, 50.0]]
row = Raster.from_numpy(np.array(depths, "float32"), Grid(7, 1))
got = flood.evaluate(depth=row, threshold=0.5).to_numpy()[0].tolist()
assert got == [255, 0, 0, 1, 1, 2, 2], got
```

A 32-bit raster stores most decimals approximately, so test values near a
threshold on both sides, as the `expressions` guide explains.

## Errors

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

## Making a hazard available

Save the file in the user's hazard folder, `~/.config/geoai/hazards` on
Linux and macOS, so that `Catalog.load()` and the `geoai` command find it in
every later run, or pass its path to `Catalog.load`.  A file there whose
hazard has the name of a built-in hazard replaces it.  A file that fails to
load makes every `Catalog.load()` fail until it is fixed or removed, so test
a file from its own path before moving it there.

## Hazards defined in Python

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
