<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Inputs

Which raster files geoai reads, how to check what a file holds before using
it, and how to fix files that geoai cannot read or would misread.

geoai computes with whatever it is given.  A file in the wrong units, with an
undeclared nodata value, or from the wrong place gives a plausible result
without any error, so check every input before a run.

## What geoai reads

geoai reads GeoTIFF files, recognized by their content whatever their names.
A file is named by a path, or by a URL such as `s3://bucket/pga.tif` or
`https://example.org/pga.tif`, which geoai downloads to a temporary file
first.  S3 takes its endpoint and credentials from environment variables
such as `AWS_ENDPOINT`, `AWS_ACCESS_KEY_ID`, and `AWS_SECRET_ACCESS_KEY`.

| | Read | Not read |
| --- | --- | --- |
| Bands | One | Several, including RGB |
| Sample types | 8, 16, and 32-bit integers, signed or not; 32 and 64-bit floats | 64-bit integers; 16-bit floats |
| Compression | None, LZW, Deflate, PackBits, JPEG, ZSTD | LERC |
| Georeferencing | Pixel scale and tie point, north up | Rotated or south-up grids (a transformation matrix) |
| CRS | An EPSG code | A CRS without one, which reads as unknown |

Tiled files compressed with LZW whose width or height is not a multiple of
the tile size may fail with `no lzw end code found`.  Cloud-optimized
GeoTIFFs, BigTIFFs, and files with overviews are read at full resolution.

`read` decodes the whole file at once, so it needs memory for every pixel:
4 bytes per pixel for a 32-bit file.  Computing and converting to numpy need
as much again each, so plan on four to five times the size of the decoded
file.  `read_grid` reads only the grid, so check the size first:

```python
import geoai

grid = geoai.read_grid("pga.tif")
print(grid, grid.width * grid.height / 1e6, "million pixels")
```

## Check what a file holds

From a shell, `python -m geoai check FILE ...` describes each file and
compares them: grid, CRS, extent on the ground, share of missing pixels,
the distribution of values, and warnings.  A file of more than 100 million
pixels is described from its header alone, since reading it would not fit in
memory; the `interop` guide shows how to look at its values.  In Python:

```python
import numpy as np
import geoai

def describe(path):
    grid = geoai.read_grid(path)
    values = geoai.read(path).compute(nodata=float("nan")).to_numpy()
    valid = values[~np.isnan(values)]
    print(path, grid)
    print("  missing:", f"{1 - valid.size / values.size:.1%}")
    if valid.size:
        percentiles = np.percentile(valid, [0, 1, 50, 99, 100])
        print("  percentiles 0 1 50 99 100:", percentiles)
        print("  distinct values:", np.unique(valid).size)

describe("pga.tif")
describe("land.tif")
```

Read the result against what the file should hold:

- **A measurement** is continuous, with many distinct values.  **Classes
  and masks** hold a few integers.  A file named `pga` holding the integers 0
  to 5 is a hazard result, not acceleration.
- **The range fits the units.**  Common mix-ups differ by a round factor:
  g and cm/s² (about 980), m and cm or mm (100 or 1000), m/s and km/h (3.6),
  a fraction and a percentage (100).  Peak ground acceleration in cm/s²
  runs from a few to rarely above 1000; in g, from 0 to rarely above 1.
- **The extent is the right place, at the right scale.**  The bounds of a
  geographic grid are longitudes and latitudes: check that they cover the
  area of study, and that a village is not being combined with a map of a
  whole region.  The `grids` guide shows how to compare grids.
- **The missing share makes sense.**  A file that is 99 % missing, or not
  missing at all where the sea should be, is suspect.

## Missing data

A pixel is missing where it holds the file's nodata value, the GDAL nodata
tag, or a value that is not a finite number, such as NaN.  Everything else
counts as data, with three consequences:

- **An undeclared nodata value is data.**  A file that marks missing pixels
  with -9999 but does not declare it gives -9999 to every calculation, and
  drags statistics down.  Signs: a minimum of -9999, -3.4e38, or -32768, or
  a large share of exactly 0 or 255.  Declare it in the computation:

  ```python
  import geoai
  from geoai import if_, pixelwise

  raw = geoai.read("pga_9999.tif")
  pga = pixelwise(if_(raw == -9999, None, raw))   # None: missing
  print(raw.compute().stats(), pga.compute(nodata=-9999).stats())
  ```

- **A nodata value the sample type cannot hold is ignored,** such as 0.5
  declared for an 8-bit file.

- **A nodata value of 0 hides every real 0,** which matters for counts and
  masks.

## Units and scale factors

geoai ignores the scale and offset that GDAL applies to some files, often
integers storing hundredths.  Such a file gives raw values: 47 where GDAL
gives 0.47.  Find them with rasterio, and apply them in the computation:

```python
import rasterio
import geoai
from geoai import pixelwise

with rasterio.open("pga.tif") as file:
    scale, offset = file.scales[0], file.offsets[0]
pga = pixelwise(geoai.read("pga.tif") * scale + offset)
print(scale, offset)
```

Units are not stored in GeoTIFF files.  Find them in the source's
documentation or the band description, then check the range as above.

## CRS

geoai knows a CRS by its EPSG code.  A file whose CRS has no EPSG code, such
as one defined by projection parameters or an ESRI code, reads with no CRS,
as does a file without one.  geoai then checks nothing about it, so confirm
the CRS with the file's source or with rasterio.  To give a file the CRS it
should have, compute it onto a grid that carries the CRS:

```python
import geoai

layer = geoai.read("pga.tif")
labeled = layer.compute(layer.grid.with_crs(geoai.Crs.WGS84), nodata=-9999)
```

This only labels the coordinates; it does not move them.  Combining files in
different CRSs needs reprojection with rasterio, as the `interop` guide
shows.

## Files geoai cannot read

Rewrite them with rasterio, which reads nearly every raster format, as a
single-band GeoTIFF with Deflate compression in strips:

```python
import rasterio

def rewrite(source, target, band=1):
    with rasterio.open(source) as file:
        profile = file.profile | {"driver": "GTiff", "count": 1,
                                  "compress": "deflate", "tiled": False}
        for key in ("blockxsize", "blockysize", "photometric"):
            profile.pop(key, None)
        with rasterio.open(target, "w", **profile) as out:
            out.write(file.read(band), 1)

rewrite("pga.tif", "pga_rewritten.tif")
```

The same works for LERC or LZW-tiled files, one band of a multi-band file,
and other formats such as NetCDF or JPEG 2000.  With GDAL's command-line
tools:

```sh
gdal_translate -b 1 -co COMPRESS=DEFLATE -co TILED=NO input.tif output.tif
gdalwarp input.tif north_up.tif   # rotated or south-up, kept in its CRS
```

For a file too large to read whole, read a window with rasterio and pass it
to geoai with `Raster.from_numpy`, as the `interop` guide shows.
