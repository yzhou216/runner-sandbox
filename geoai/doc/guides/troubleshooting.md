<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Troubleshooting

What an error message means and how to fix it, and how to recognize a result
that is wrong without any error.

## Errors

Errors of geoai raise `geoai.GeoaiError`, whose message lists each cause,
outermost first.  Errors about Python types raise `TypeError` or
`AttributeError`.  `geoai.MemoryLimitError` is a `GeoaiError` raised before
geoai allocates more memory than it may use.

### Reading files

| Message contains | Cause | Fix |
| --- | --- | --- |
| `no lzw end code found` | Some tiled LZW files, which geoai decodes wrongly | Ask the user for a copy in another compression, as the `inputs` guide shows |
| `invalid code in LZW stream` | Data that is not valid LZW: usually a damaged file | Ask the user for a new copy; the rest of the file may still read in windows |
| `compression method Unknown(34887) is unsupported` | LERC compression | Ask for a copy in another compression |
| `64-bit integer and 16-bit floating-point samples are not supported` | Such a sample type | Ask for a copy as 32-bit floats |
| `expected a single grayscale band` | Several bands, or RGB | Ask for the band needed as its own file |
| `required tag ModelPixelScaleTag not found` | A rotated or south-up grid | Ask for a north-up copy |
| `unsupported file format` | Not a TIFF, whatever its name | Check what the file is |
| `No such file or directory` | A wrong path, or one relative to another folder | Check the path and the working folder |
| `ModuleNotFoundError: No module named 'rasterio'` | Code written for a package that is not installed | geoai reads every file it supports by itself, large ones included, as the `large-files` guide shows; install other packages only if the user agrees |

`python -m geoai check FILE` reports a file that geoai cannot read, with
the reason.

### Computing

| Message contains | Cause | Fix |
| --- | --- | --- |
| `MemoryLimitError: ... needs ... but geoai may use about ...` | A result, or a copy to numpy, larger than geoai's memory budget | Compute less at once: write it with `write` or `evaluate_to`, or compute a window or a reduced view, as the `large-files` guide shows.  Raise `GEOAI_MAX_MEMORY` only if nothing smaller answers the task, and only once the user agrees |
| `'geoai.Layer' object has no attribute 'to_numpy'` or `'stats'` | A layer, such as one from `read`, is not computed | `layer.compute(grid, nodata=...)` first, on a window or a reduced view if large |
| `'geoai.Expr' object has no attribute 'compute'` | Computing an expression | `pixelwise(expression).compute()` |
| `missing value, and no nodata to write instead` | A missing pixel, at the coordinates given | Pass `nodata` to `compute` or `write`, or test `missing` first |
| `the layer has no grid of its own` | A layer of constants or zones only | Pass a grid to `compute` |
| `does not fit in u8` or `in f32` | A value outside the output type, at the coordinates given | Clamp with `minimum` and `maximum`, or use `f32` |
| `nodata ... does not fit in u8` | A nodata value the type cannot hold | An integer from 0 to 255 |
| `unknown sample type` | A `dtype` other than `u8` and `f32` | One of those two |
| `` `min` expects at least two operands `` | `minimum` or `maximum` of one operand | Give two or more |
| `a condition has a truth value at each pixel` | `and`, `or`, `not`, `if`, or `0 < a < 1` on a condition | `&`, `\|`, `~`, `if_`, `(0 < a) & (a < 1)` |
| `expected a layer, an expression, a number, or None, found Cond` | A condition used as a value | `if_(condition, 1, 0)` |
| `cannot bind ... to an expression` | An expression in the dict of `pixelwise` | Pass it through `pixelwise` first |
| `unbound name`, `unknown operator`, `unknown condition` | A Scheme expression using an unlisted name or an unsupported form | See "Writing a hazard" in the `hazards` guide |
| `geoai converts longitude and latitude only to and from EPSG:4326 and the WGS 84 UTM zones` | `from_lonlat` or `zones` on another CRS | Ask the user; another CRS needs a package such as pyproj |

### Hazards

| Message contains | Cause | Fix |
| --- | --- | --- |
| `unknown hazard` (KeyError) | No hazard of that name was loaded | `list(geoai.Catalog.load())`, or pass its file |
| `requires input`, `has no input`, `bound more than once` | Wrong input names | `hazard.inputs` |
| `expected a layer or the path of a raster file, found <Expr ...>` | An expression as an input | `pixelwise` it first |
| `expected a layer or the path of a raster file, found None` | `None` for an optional input | Leave the input out |
| `expected a finite number` | A number input given NaN, infinity, or text | A number |
| `is in EPSG:..., but the output is in EPSG:...` | Inputs in different CRSs | Compute on the grid of the input in the CRS wanted, and reproject the other first, as the `interop` guide shows |
| `no raster input to take the output grid from` | Only numbers or constants as inputs | Pass a grid as the first argument |
| `can only be used from the thread that created it` | A hazard shared between threads | Load the catalog in each thread |
| `cannot load hazards from FILE` | A hazard file that does not load, maybe in the user's folder | Tell the user; `Catalog.builtin()` meanwhile |

### Converting and writing

| Message contains | Cause | Fix |
| --- | --- | --- |
| `expected a 2-D numpy array of uint8 or float32` | Another array type or shape | `array.astype("float32")` |
| `array has shape (a, b), but the grid has ...` | Shape not `(height, width)` | Check `grid.shape` |
| `'Expr' object is not an instance of 'Layer'` | Writing an expression | `geoai.write(pixelwise(expression), ...)` |
| `expected a .tif or .tiff file extension` | Another extension | `.tif` |
| `Can't extract str to Vec` | `Catalog.load("file.scm")` | `Catalog.load(["file.scm"])` |
| `OverflowError` | A negative grid size, or an EPSG code above 65535 | Check the numbers |

## Results that are wrong without an error

geoai checks little, so most mistakes give a plausible result.  When a
result looks off, these are the usual causes:

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Nearly every pixel missing, or in a "no data" class | An input does not cover the output, or is in another CRS | The overlap lines of `geoai check`, and `sample` a point that should have data |
| `sample` returns `None` at a place that has data | Coordinates in another CRS than the layer's, such as longitude and latitude on a UTM layer | `layer.crs.from_lonlat(lon, lat)` first, as the `zones` guide shows |
| Nearly every pixel in the lowest or highest class | Input in other units, such as g instead of cm/s² | The values line of `geoai check` |
| Values off by a round factor, such as 10,000 | A scale factor, which geoai does not apply, or other units | The `stored:` line of `geoai check` shows the scale and offset |
| A minimum of -9999, -3.4e38, or -32768, or a low mean | An undeclared nodata value counted as data | Mark it missing with `if_(x == -9999, None, x)` |
| A total multiplied by 4, 100, or more | Counts computed on a finer grid, so repeated | Aggregate, or use densities, as the `recipes` guide shows |
| A total of people from a layer of values between 0 and 1 | An index or a density summed as if it were a count | Read what the layer holds before adding it up |
| Features shifted by one pixel | Grids whose pixels do not line up, or that start a pixel apart | The line of `geoai check` on whether the pixels line up |
| Fewer valid pixels after writing than computed | A computed value equal to `nodata` | Choose another nodata value |
| A threshold misses values exactly on it | 32-bit storage of decimals | Put the threshold between values, as the `expressions` guide shows |
| Missing pixels where a `cond` should give a value | A condition on a missing value, not guarded | Test `missing` first |
| Areas a few percent too high | A fixed km per degree on a geographic grid | Area by row, as the `reporting` guide shows |
| A province, district, or polygon a third too large or small | Polygons drawn by hand-written code, or coordinates in the wrong CRS | `geoai.zones`, as the `zones` guide shows |
| Class 0 inside a clipped area, not nodata | The input was masked instead of the result | Mask the result |
| A built-in hazard behaves differently than documented | A file in the user's folder replaces it | `hazard.source` |
| No CRS on a file that has one | A CRS without an EPSG code: `check` prints `crs: unknown` | Ask the user which CRS it is |
| A statistic of a reduced view far from the exact one | A rare class, an extreme, or a small area estimated from one pixel in many | Compute it exactly, in bands, as the `large-files` guide shows |

Describe every input together before a run; `check` catches most of these:

```sh
python -m geoai check pga.tif pga_g.tif pga_9999.tif land.tif
```

Here `pga_g.tif` holds PGA in g, 980 times smaller than the cm/s² the
earthquake hazard expects, and `pga_9999.tif` has -9999 where data is
missing without declaring it, which `check` flags.
