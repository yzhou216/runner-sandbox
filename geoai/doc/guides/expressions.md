<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Expressions

How to write calculations on layers in Python, how geoai treats missing
values in them, and what to do about the operations it lacks.

## Layers, expressions, and conditions

Operators on layers build an expression, which computes nothing.
`pixelwise` turns an expression into a layer, and only a layer can be
computed.  `compute` raises an error at the first missing pixel unless it is
given `nodata`, the value to write there: pass `nodata=float("nan")` for
`f32`, or a value outside the data, such as 255, for `u8`.

```python
import geoai
from geoai import if_, missing, pixelwise

pga = geoai.read("pga.tif")
expression = pga / 980.665                 # an Expr: no compute method
in_g = pixelwise(expression)               # a Layer
print(expression, in_g.compute(nodata=-1).stats())
```

| Kind | Made by | Used for |
| --- | --- | --- |
| `Layer` | `read`, `constant`, `pixelwise`, and every `Raster` | Computing, sampling, as an operand |
| `Expr` | `+ - * /`, unary `-`, `minimum`, `maximum`, `if_`, `cond` | An operand, or the argument of `pixelwise` |
| `Cond` | `< <= > >= == !=`, `missing`, combined with `& \| ~` | The condition of `if_` and `cond` |

Each layer is sampled once per pixel however often an expression uses it, and
nothing runs in Python per pixel, so expressions are fast: summing 100 terms
over 4 million pixels takes about a quarter of a second.  Building an
expression is free, so recompute with new thresholds in a loop rather than
looking for a cleverer formula.

`repr` shows an expression as geoai sees it, with its inputs named `_0`,
`_1`, and so on, which helps when a result is unexpected:

```python
print(repr(if_(missing(pga), 0, pga * 2)))
```

## Operators

- **Arithmetic:** `+`, `-`, `*`, and `/` between layers, expressions, and
  numbers, in either order, including numpy scalars such as
  `numpy.float32(2)`.  `minimum(a, b, ...)` and `maximum(a, b, ...)` take two
  or more operands; fewer is an error when `pixelwise` runs.
- **Comparisons:** `<`, `<=`, `>`, `>=`, `==`, and `!=` give a condition.
  Combine conditions with `&` (and), `|` (or), and `~` (not), with
  parentheses: `(pga > 50) & (pga < 150)`.
- **Choices:** `if_(condition, then, else_)`, and
  `cond((condition, value), ..., else_=value)`, which takes the value of the
  first clause whose condition holds.  `else_` is required.
- **`None`** stands for a value missing everywhere; `constant(value)` is a
  layer with one value everywhere.

Python's `and`, `or`, `not`, `if`, and chained comparisons such as
`0 < a < 1` need a single truth value, and raise `TypeError` on a condition.

geoai has no power, absolute value, rounding, modulo, square root,
logarithm, or other functions.  Some are short expressions; the rest need
numpy:

```python
import numpy as np
import geoai
from geoai import Raster, maximum, minimum, pixelwise

absolute = maximum(pga, -pga)
clipped = minimum(maximum(pga, 100), 200)   # limit to 100..200
squared = pga * pga

# Anything else: compute, apply numpy, and bring the array back
values = pga.compute(nodata=float("nan"))
logged = Raster.from_numpy(np.log10(values.to_numpy()), values.grid)
print(pixelwise(clipped).compute(nodata=-1).stats(), logged.stats())
```

## Missing values

A value is missing where an input has no data, outside an input's grid,
where `None` stands in an expression, and wherever arithmetic gives a value
that is not a finite number, such as a division by zero.  Then:

1. **Arithmetic with a missing operand is missing.**  `pga * 2` is missing
   wherever `pga` is.

2. **A comparison with a missing operand is missing,** neither true nor
   false.  `pga != 100` is missing, not true, where `pga` is missing.

3. **`missing(x)` is the one condition that is never missing:** it holds
   where `x` is missing and fails elsewhere.

4. **`if_` and `cond` give a missing result when the deciding condition is
   missing.**  They do not fall through to `else_`.  So test `missing`
   first:

   ```python
   from geoai import cond, missing, pixelwise

   unguarded = pixelwise(cond((pga < 150, 1), else_=2))
   guarded = pixelwise(cond((missing(pga), 0), (pga < 150, 1), else_=2))
   print(unguarded.compute(nodata=255, dtype="u8").stats(),
         guarded.compute(dtype="u8").stats())
   ```

5. **`&` and `|` stop at the first operand that decides them, from left to
   right,** and a missing operand decides too.  For `&`, a false or missing
   operand decides; for `|`, a true or missing one:

   | `a` | `b` | `a & b` | `b & a` | `a \| b` | `b \| a` |
   | --- | --- | --- | --- | --- | --- |
   | missing | false | missing | false | missing | missing |
   | missing | true | missing | missing | missing | true |

   Put the test that guards against missing values first:
   `missing(pga) | (pga > 300)` holds where `pga` is missing, while
   `(pga > 300) | missing(pga)` is missing there.

To treat missing values as a number, fill them first:
`if_(missing(depth), 0, depth)`.  To mark a value as missing, choose `None`:
`if_(raw == -9999, None, raw)`.

When the result is computed, a missing pixel takes the `nodata` value given
to `compute`.  Without one, `compute` raises an error giving the coordinates
of a missing pixel, which is a useful check when nothing should be missing.

## Numbers and precision

Calculations run on 64-bit floats, but files and `f32` results hold 32-bit
floats, which store most decimals approximately: a pixel written as 0.7 holds
0.69999999, so `depth >= 0.7` fails there.  Put thresholds between the values
that matter rather than on them, such as `depth >= 0.65`.

Integer files are read exactly, so thresholds on whole numbers, such as
`landslide >= 4` on classes from 1 to 5, are exact.

A result too large for its output type is an error when computed, naming the
pixel: more than about 3.4e38 for `f32`, or outside 0 to 255 for `u8`.

### Scaled integers

Some files store a measurement as integers with a scale factor and an
offset: the value meant is `sample * scale + offset`.  geoai does not apply
them, so expressions see the stored integers.  The `stored:` line of
`python -m geoai check` shows the scale and offset, and flags them.  For a
file with scale 0.0001, such as an index from 0 to 1 stored as 0 to 10,000,
either convert thresholds to stored units, which keeps them exact:

```python
import numpy as np
from geoai import Grid, Raster

samples = np.array([[0, 4999, 5000, 5001, 10000]], "float32")
stored = Raster.from_numpy(samples, Grid(5, 1))
scale, offset = 0.0001, 0.0
threshold = round((0.5 - offset) / scale)            # 5000 stored units
above_half = pixelwise(if_(stored > threshold, 1, 0))
print(above_half.compute(dtype="u8").to_numpy())     # [[0 0 0 1 1]]
```

Round the converted threshold: `0.7 / 0.0001` is 6999.999999999999 in
floating point, so `stored >= 0.7 / scale` would also keep 6999.

or scale the layer first, then compare as with any 32-bit value:

```python
index = pixelwise(stored * scale + offset)
print(index.compute().to_numpy())                    # [[0. 0.4999 0.5 0.5001 1.]]
```

Say which you did, and keep stored units out of a report: an index above
0.5, not above 5000.

## Output types

`compute(dtype="u8")` stores integers from 0 to 255, dropping the fractional
part: 1.9 becomes 1 and -0.4 becomes 0.  Values below 0 or above 255 are an
error.  `dtype="f32"`, the default, stores 32-bit floats.  These are the only
two types.

Choose a `nodata` value that the result can never take, and that the type
can hold: 255 for classes from 0 to a few, -9999 or NaN for `f32`.  A
computed value equal to `nodata` is written as is and then counts as
missing, without any error.

## Expressions written in Scheme

`pixelwise` also accepts the expression in Scheme, the language of hazard
files, with a dict of the layers, numbers, or `None` that its names stand
for:

```python
from geoai import pixelwise

capped = pixelwise({"pga": pga, "cap": 300}, "(min pga cap)")
classes = pixelwise({"pga": pga},
                    "(cond ((missing? pga) 0) ((< pga 150) 1) (else 2))")
print(capped.compute(nodata=-1).stats(), classes.compute(dtype="u8").stats())
```

The forms are those of `pixelwise` in hazard files, as "Writing a hazard"
in the `hazards` guide lists: `!=` does not exist there, so write
`(not (= a b))`.  A dict value must be a layer, a finite number, or `None`,
not an expression: pass an expression through `pixelwise` first.

## Traps that give no error

- A condition on a missing value is missing, so `cond` and `if_` give a
  missing result there: test `missing(x)` first.
- A computed value equal to the `nodata` value is saved, then read back as
  missing.
- A threshold on a 32-bit value such as 0.7 misses pixels holding 0.7.
- A scale factor in the file is not applied: thresholds compare with the
  stored integers.
- A layer made by `pixelwise` has no CRS, so a hazard does not check it.
- `geoai.write` replaces an existing file without warning.
