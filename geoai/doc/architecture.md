<!--
SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>

SPDX-License-Identifier: 0BSD OR CC0-1.0
-->

# Architecture

geoai computes hazard rasters from geospatial inputs and writes them as
GeoTIFF files.  Hazards are written in Scheme, so they can be added or changed
without rebuilding geoai.  The [glossary](glossary.md) explains the terms used
here.

## Modules

Each module is the file or directory of the same name under `src/`.

- `geo`: georeferencing types shared by every input and output, independent
  of any file format, and the `Layer` trait through which all raster data is
  sampled.
- `raster`: rasters held in memory, and their computation from a layer at
  every pixel of a grid.
- `storage`: files in the local filesystem, named by a path, or in an
  object store such as S3, named by a URL, whatever their format.
- `format`: one module per file format, converting between files and the
  types in `geo` and `raster`.  Files are recognized by their content when
  read and by their extension when written.
- `memory`: the memory that geoai may use, `GEOAI_MAX_MEMORY` or else half
  the memory available, and the check that an allocation in proportion to a
  raster fits in it, made before allocating, which fails with a
  `memory::MemoryLimit` error (`geoai.MemoryLimitError` in Python).
- `sexp`: S-expressions, Scheme values as plain data, the form in which
  hazard signatures and `pixelwise` expressions reach Rust.
- `pixelwise`: layers computed pixel by pixel by an expression over other
  layers, the per-pixel language of hazards.
- `hazard`: hazards as a signature, which names the inputs and describes the
  output, and a body, which computes a layer from the input values.  A hazard
  knows neither where its values come from nor the language of its body.
- `script`: the Scheme front end.  It runs each hazard file in a Steel
  engine of its own, turns each `define-hazard` into a hazard whose body is a
  Scheme procedure, and provides `pixelwise` to that procedure.
- `catalog`: hazards by name, from the built-in files in `hazards/`, the user
  directory, and paths given on the command line.
- `cli`: one module per subcommand, each a short recipe that combines the
  modules above, and `hazards` for the options they share.  It and the
  `geoai` binary need the default `cli` feature.
- `python`: the Python front end, a crate of its own in `python/` built with
  maturin.  It wraps the types above as Python objects, lowers expressions
  built with Python operators to the S-expressions of `pixelwise`, and
  implements `hazard::Body` for hazards defined by Python functions.

`src/cli/run.rs` follows a computation from start to finish, and
`hazards/earthquake.scm` is a complete hazard.

## Data flow

```text
hazard file         --script-->  Hazard: signature and body
input files         --format-->  one Value per input
Values              --body---->  Layer
Layer, output grid  --raster-->  Raster
Raster              --format-->  GeoTIFF
Layer, output grid  --format-->  GeoTIFF, a band of rows at a time
```

Each stage depends only on what earlier stages produce.  The `format`
stages read and write files through `storage`, so no hazard or format knows
where a file is kept.  A new file format requires no change to any hazard,
a new kind of storage requires none to any format, a new hazard requires no
change to geoai, and another language could define hazards by implementing
`hazard::Body`.

The body runs once each time a hazard is computed and only builds a layer.
The layer is then sampled at the center of every output pixel in parallel,
and a layer built by `pixelwise` is evaluated in Rust, so no Scheme code runs
per pixel.  `geoai run` and `Hazard.evaluate_to` in Python sample it into
the output file as they write it, through `format::write_layer`, without
holding the whole raster in memory.

## Memory

Rasters can be far larger than the computer's memory, so before decoding an
image, computing a result in memory, or copying one to numpy, geoai checks
the bytes it needs against the budget of `memory::Budget`.  If they exceed
it, it fails with a `memory::MemoryLimit` error before allocating anything.
Of the budget, up to half is for the tiles that large files decode as they
are read, as many as computations sweeping their rows use again, an eighth
for the few tiles that each thread keeps beside them, a quarter, but at most
1 GiB, for the rows that a computation holds at once, and the rest for
everything else.  Neither tiles nor rows take more than they need, since
more would not be faster, so a large budget does not make geoai use more
memory.

An image that takes at most an eighth of the budget is decoded whole when
read.  A larger one is read as a lazy layer (`format::geotiff::lazy`), which
decodes each tile or strip when a sample first falls in it.  Decoded chunks
are kept in one cache that all lazy layers share, which drops the chunks
used least recently.  It holds two rows of chunks of each open lazy layer
for each thread, since the threads of a computation sample rows far apart,
but at most half the budget.  A larger cache would only help a computation
that samples chunks again long after, such as a second pass over a file,
and decoding them again takes little time beside sampling them.  Each thread
remembers the last few chunks it sampled, so most samples take no lock.
Decoders, which one thread at a time may use, are kept in a pool per layer,
all reading the one open file, so a layer goes on reading the file it opened
even if its path comes to name another.  A chunk that cannot be decoded
leaves its samples missing, and `Layer::check` reports its error, which
fails the computation.

`format::write_layer` writes a layer without holding its raster: it
computes a band of rows, as many as fit in a quarter of the budget and in
1 GiB,
writes it as strips, and computes the next.  The strips are those that the
tiff crate writes, of about 1 MB, so the file is the one that writing the
raster computed whole would give, byte for byte; `format::geotiff::Writer`
compresses them itself, since the tiff crate compresses only an image
written whole.  A file whose samples take more than 2 GiB is written as a
BigTIFF.  `storage::Location::write_with` writes every local file to a
hidden temporary file beside its target, and every object to a temporary
file that it then uploads, so the result replaces the target only once
complete and a failed write leaves no partial file.  An object that is read
is downloaded to a temporary file, which lazy layers read as they read a
local file.  `raster::Stats::of_layer` likewise computes
statistics a band at a time, which is how `geoai info` describes a file of
any size.

## Where changes belong

- A file format: a module under `src/format/`, recognized in `src/format.rs`.
- A kind of storage, such as another object store: `store` in
  `src/storage.rs`, and a feature of the `object_store` crate.
- A kind of input: a variant of `hazard::Kind` and `hazard::Value`, read in
  `src/cli/run.rs` and converted for Scheme in `src/script/primitives.rs`.
- A form of input or a declaration: a rule in the `%procedure` or
  `%define-hazard` macro of `src/script/prelude.scm`, and a case in `input`
  or `declare` of `src/hazard/definition.rs`.  The macro and the Rust code
  must accept the same forms.
- A sample type of the output: a variant of `hazard::SampleType`, an
  implementation of `format::geotiff::Sample`, and a case in
  `src/cli/run.rs`.
- A Scheme procedure implemented in Rust: `src/script/primitives.rs`.
- A per-pixel operator: `src/pixelwise/expression.rs` and
  `src/pixelwise/parse.rs`.
- A built-in hazard: a file in `hazards/`, listed in `BUILTIN` of
  `src/catalog.rs`.
- A Python operation: a function or method in the module of `python/src/`
  for its type, registered in `python/src/lib.rs` if a function, with its
  signature in `python/geoai/__init__.pyi`.  A per-pixel operator also needs
  an operator or function in `python/src/expr.rs` that builds it.
