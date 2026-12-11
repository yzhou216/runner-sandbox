<!--
SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Inputs

Which raster files geoai reads, how to read what `python -m geoai check`
says about them, and how to handle what geoai does not apply or cannot
read.

geoai computes with whatever it is given.  A file in the wrong units, with
an undeclared nodata value, a scale factor, or from the wrong place gives a
plausible result without any error, so check every input before a run.

## What geoai reads

geoai reads GeoTIFF files of any size, recognized by their content whatever
their names.  It reads a large file a tile at a time as it is sampled, as
the `large-files` guide explains.  A file is named by a path, or by a URL
such as `s3://bucket/pga.tif` or `https://example.org/pga.tif`, which geoai
downloads to a temporary file first.  S3 takes its endpoint and credentials
from environment variables such as `AWS_ENDPOINT`, `AWS_ACCESS_KEY_ID`, and
`AWS_SECRET_ACCESS_KEY`.

| | Read | Not read |
| --- | --- | --- |
| Bands | One | Several, including RGB |
| Sample types | 8, 16, and 32-bit integers, signed or not; 32 and 64-bit floats | 64-bit integers; 16-bit floats |
| Compression | None, LZW, Deflate, PackBits, JPEG, ZSTD | LERC; some tiled LZW files |
| Georeferencing | Pixel scale and tie point, north up | Rotated or south-up grids (a transformation matrix) |
| CRS | An EPSG code | A CRS without one, which reads as unknown |
| Metadata | Nodata value, band description | Scale and offset, which geoai ignores |

Some tiled files compressed with LZW fail with `no lzw end code found`;
others read fine.  Cloud-optimized GeoTIFFs, BigTIFFs, and files with
overviews are read at full resolution.

## Check every input

From a shell, describe every input of a run together, so that they are also
compared:

```sh
python -m geoai check pga.tif pga_9999.tif land.tif
```

```text
pga.tif
  crs: EPSG:4326
  size: 500 x 500 pixels of 0.005 x 0.005 degrees
  bounds: west 120, south 13, east 122.5, north 15.5
  extent: about 270 x 276 km, pixels about 539 m, centered near 121.25°E, 14.25°N
  stored: f32, nodata -9999; LZW, in strips
  description: pga
  missing: 13.3% of pixels
  values: min 52.6312, 1% 57.5255, median 177.111, 99% 441.277, max 450
  distinct values: 28819, continuous
pga_9999.tif
  ...
  stored: f32, no nodata value; LZW, in strips
  values: min -9999, 1% -9999, median 153.984, 99% 439.965, max 450
  ! 13.3% of pixels are -9999, a common nodata marker the file does not declare
pga.tif vs land.tif
  same grid
```

Lines starting with `!` are warnings.  Read each line against what the file
should hold:

| Line | What to check |
| --- | --- |
| `crs`, `bounds`, `extent` | The right place, at the scale of the study: a village and a whole region do not belong in one run unless the user means to cut one out of the other |
| `stored` | The sample type, the nodata value, any scale and offset, and the compression; `! samples are stored scaled` means the values printed are not those the source means |
| `description` | The band description, often the quantity or its units |
| `pixels`, `values below are from 1 pixel in N x N` | A large file, described from a reduced view: the share missing and the distribution are estimates |
| `missing` | A file 99% missing, or with nothing missing where the sea should be, is suspect.  Missing pixels are not a land mask: data often stops short of the coast, or runs out to sea, so use a boundary for land |
| `values`, `distinct values` | A measurement is continuous; classes and masks hold a few integers; the range must fit the units.  From a reduced view, `distinct values in the sample` can miss a rare class: count the whole file, as the `large-files` guide shows, before saying which classes a file holds |
| `vs` lines | Whether two files share a CRS, how far they overlap, whether their pixels line up, and how their pixel sizes compare |

A pair whose pixels line up but whose grids differ, such as two national
layers one pixel apart, gives a result on whichever grid the computation
uses: choose one and say which.  A pair whose pixels are offset by a
fraction of a pixel shifts one of them by up to half a pixel.

## Scale and offset

Some files store a fraction as an integer: 5000 for 0.5, declared in the
file as a scale of 0.0001.  `check` prints the scale and offset on the
`stored` line; geoai ignores them, so every value it computes with is the
stored integer.  Either convert each threshold to stored units, or convert
the values, and say which in the report:

```python
import geoai
from geoai import if_, pixelwise

# From a check line such as "stored: u16, nodata 65535, scale 0.0001, offset 0".
# population.tif, which has no scale, stands in for such a file here.
scale, offset = 0.0001, 0.0
index = geoai.read("population.tif")

stored = (0.5 - offset) / scale                  # 0.5 is 5000 when stored
above = pixelwise(if_(index > stored, 1, 0))     # threshold in stored units
values = pixelwise(index * scale + offset)       # or the values themselves
print(stored, above.compute(dtype="u8").stats().mean)
```

A file geoai writes keeps neither the scale nor the 16-bit type: write the
converted values as `f32`, or a mask or classes as `u8`.

## Missing data

A pixel is missing where it holds the file's nodata value, or a value that
is not a finite number, such as NaN.  Everything else counts as data:

- **An undeclared nodata value is data.**  `check` flags a share of -9999,
  -3.4e38, -32768, 255, or 65535 that the file does not declare.  Declare it
  in the computation:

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

## Units

GeoTIFF files do not store units.  Find them in the source's documentation
or the band description, then check the range.  Common mix-ups differ by a
round factor: g and cm/s² (about 980), m and cm or mm (100 or 1000), m/s and
km/h (3.6), a fraction and a percentage (100).  Peak ground acceleration in
cm/s² runs from a few to rarely above 1000; in g, from 0 to rarely above 1.
When neither the file nor its source gives the units, ask the user.

## What a layer means

- **Name each quantity as its source does.**  Hazard, exposure,
  vulnerability, and risk differ: a landslide vulnerability layer does not
  show where landslides are likely.
- **An index is not a count.**  A population density index from 0 to 1, or
  a sensitivity score, cannot be summed into a number of people.  A count,
  such as people per pixel, sums; a rate or an index is averaged.
- **Know which way each layer runs.**  Before combining layers, say which
  way you take each one, such as higher meaning more vulnerable, and ask
  when no legend or source says: a layer named after a weakness may be
  stored as a capacity.
- **Some layers are constant over districts.**  A layer made from district
  statistics holds one value across each district, so its detail is the
  districts', not the pixels'.  A window of it with very few distinct values
  over many kilometers shows this.

## CRS

geoai knows a CRS by its EPSG code.  A file whose CRS has no EPSG code, or
none at all, reads with no CRS, and geoai then checks nothing about it.  To
give a file the CRS it should have, compute it onto a grid that carries the
CRS:

```python
import geoai

layer = geoai.read("pga.tif")
labeled = layer.compute(layer.grid.with_crs(geoai.Crs.WGS84), nodata=-9999)
```

This only labels the coordinates; it does not move them.  geoai does not
reproject rasters: files in different CRSs need reprojection with rasterio,
which needs the user's agreement to install, as the `interop` guide shows.
Points and polygons in longitude and latitude are converted by geoai itself,
as the `zones` guide shows.

## Files geoai cannot read

`check` prints why geoai cannot read a file.  Two kinds of reasons call for
different answers:

- **A damaged file**, such as `invalid code in LZW stream` in a file of
  strips: some bytes are wrong, and no reader decodes them.  Report it, and
  ask for a fresh copy.  geoai decodes a small file whole, so it fails at
  `read`; a large one fails only when a damaged tile or strip is sampled.

- **A file in a form geoai does not read**: several bands, LERC, a tiled
  LZW file that fails, 64-bit integers, or a rotated grid.  Rewriting it as
  a single-band GeoTIFF with DEFLATE compression in strips fixes all of
  these, but needs GDAL or rasterio, so ask the user before installing
  either.  With GDAL's command-line tools:

  ```sh
  gdal_translate -b 1 -co COMPRESS=DEFLATE -co TILED=NO input.tif output.tif
  gdalwarp input.tif north_up.tif   # rotated or south-up, kept in its CRS
  ```

  The `interop` guide shows the same with rasterio.
