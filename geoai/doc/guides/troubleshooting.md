<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Troubleshooting

What an error message means and how to fix it, and how to recognize a result
that is wrong without any error.

## Errors

Errors of geoai raise `geoai.GeoaiError`, whose message lists each cause,
outermost first.  Errors about Python types raise `TypeError`.

### Reading files

| Message contains | Cause | Fix |
| --- | --- | --- |
| `no lzw end code found` | A tiled LZW file that geoai decodes wrongly | Rewrite it, as the `inputs` guide shows |
| `compression method Unknown(34887) is unsupported` | LERC compression | Rewrite it |
| `64-bit integer and 16-bit floating-point samples are not supported` | Such a sample type | Rewrite it as 32-bit floats |
| `expected a single grayscale band` | Several bands, or RGB | Rewrite the band needed |
| `required tag ModelPixelScaleTag not found` | A rotated or south-up grid | `gdalwarp` it to north up |
| `unsupported file format` | Not a TIFF, whatever its name | Convert it with rasterio |
| `No such file or directory` | A wrong path, or one relative to another folder | Check the path and the working folder |

### Computing

| Message contains | Cause | Fix |
| --- | --- | --- |
| `missing value, and no nodata to write instead` | A missing pixel, at the coordinates given | Pass `nodata` to `compute`, or test `missing` first |
| `the layer has no grid of its own` | A layer of constants only | Pass a grid to `compute` |
| `does not fit in u8` or `in f32` | A value outside the output type | Clamp with `minimum` and `maximum`, or use `f32` |
| `nodata ... does not fit in u8` | A nodata value the type cannot hold | An integer from 0 to 255 |
| `unknown sample type` | A `dtype` other than `u8` and `f32` | One of those two |
| `` `min` expects at least two operands `` | `minimum` or `maximum` of one operand | Give two or more |
| `a condition has a truth value at each pixel` | `and`, `or`, `not`, `if`, or `0 < a < 1` on a condition | `&`, `\|`, `~`, `if_`, `(0 < a) & (a < 1)` |
| `expected a layer, an expression, a number, or None, found Cond` | A condition used as a value | `if_(condition, 1, 0)` |
| `'Expr' object has no attribute 'compute'` | Computing an expression | `pixelwise(expression).compute()` |
| `cannot bind ... to an expression` | An expression in the dict of `pixelwise` | Pass it through `pixelwise` first |
| `unbound name`, `unknown operator`, `unknown condition` | A Scheme expression using an unlisted name or an unsupported form | See the `defining-hazards` guide |

### Hazards

| Message contains | Cause | Fix |
| --- | --- | --- |
| `unknown hazard` (KeyError) | No hazard of that name was loaded | `list(geoai.Catalog.load())`, or pass its file |
| `requires input`, `has no input`, `bound more than once` | Wrong input names | `hazard.inputs` |
| `expected a layer or the path of a raster file, found <Expr ...>` | An expression as an input | `pixelwise` it first |
| `expected a layer or the path of a raster file, found None` | `None` for an optional input | Leave the input out |
| `expected a finite number` | A number input given NaN, infinity, or text | A number |
| `is in EPSG:..., but the output is in EPSG:...` | Inputs in different CRSs | Reproject, as the `interop` guide shows |
| `no raster input to take the output grid from` | Only numbers or constants as inputs | Pass a grid as the first argument |
| `can only be used from the thread that created it` | A hazard shared between threads | Load the catalog in each thread |
| `cannot load hazards from FILE` | A hazard file that does not load, maybe in the user's folder | Fix or remove the file; `Catalog.builtin()` meanwhile |

### Converting and writing

| Message contains | Cause | Fix |
| --- | --- | --- |
| `expected a 2-D numpy array of uint8 or float32` | Another array type or shape | `array.astype("float32")` |
| `array has shape (a, b), but the grid has ...` | Shape not `(height, width)` | Check `grid.shape` |
| `'Layer' object is not an instance of 'Raster'` | Writing a layer | Compute it first |
| `expected a .tif or .tiff file extension` | Another extension | `.tif` |
| `Can't extract str to Vec` | `Catalog.load("file.scm")` | `Catalog.load(["file.scm"])` |
| `OverflowError` | A negative grid size, or an EPSG code above 65535 | Check the numbers |

## Results that are wrong without an error

geoai checks little, so most mistakes give a plausible result.  When a
result looks off, these are the usual causes:

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Nearly every pixel missing, or in a "no data" class | An input does not cover the output, or is in another CRS | Compare the grids, and `sample` a point that should have data |
| Nearly every pixel in the lowest or highest class | Input in other units, such as g instead of cm/s² | The percentiles of the input |
| A minimum of -9999, -3.4e38, or -32768, or a low mean | An undeclared nodata value counted as data | Mark it missing with `if_(x == -9999, None, x)` |
| Values off by a round factor, such as 100 | A scale factor that geoai ignores, or other units | `rasterio`'s `scales` and `offsets`, and the source's documentation |
| A total multiplied by 4, 100, or more | Counts computed on a finer grid, so repeated | Aggregate, or use densities, as the `recipes` guide shows |
| Features shifted by one pixel | Grids offset by a fraction of a pixel | Compare the origins |
| Fewer valid pixels after writing than computed | A computed value equal to `nodata` | Choose another nodata value |
| A threshold misses values exactly on it | 32-bit storage of decimals | Put the threshold between values |
| Missing pixels where a `cond` should give a value | A condition on a missing value, not guarded | Test `missing` first |
| Areas a few percent too high | A fixed km per degree on a geographic grid | Area by row, as the `results` guide shows |
| Class 0 inside a clipped area, not nodata | The input was masked instead of the result | Mask the result |
| A built-in hazard behaves differently than documented | A file in the user's folder replaces it | `hazard.source` |
| No CRS on a file that has one | A CRS without an EPSG code | Check it with rasterio |

Two quick checks catch most of these before a run:

```python
import numpy as np
import geoai

for path in ("pga.tif", "pga_g.tif", "pga_9999.tif"):
    values = geoai.read(path).compute(nodata=float("nan")).to_numpy()
    valid = values[~np.isnan(values)]
    print(path, geoai.read_grid(path).crs, np.percentile(valid, [0, 50, 100]).round(3))
```

Here `pga_g.tif` holds PGA in g, 980 times smaller than the cm/s² the
earthquake hazard expects, and `pga_9999.tif` has -9999 where data is
missing without declaring it.
