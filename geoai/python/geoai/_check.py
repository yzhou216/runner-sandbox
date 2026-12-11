# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Description of raster files before geoai uses them, flagging what looks
wrong.

For each file: its grid, CRS, bounds, size on the ground, share of missing
pixels, and the distribution of its values.  For each pair of files: whether
they share a CRS, how far they overlap, and how their areas and pixel sizes
compare.  Lines starting with ``!`` are warnings.  The files are only read.

A file of more than ``LARGEST`` pixels is described from its header alone:
geoai reads a file whole, and describing its values takes about
``BYTES_PER_PIXEL`` bytes of memory per pixel.
"""

import math

import geoai

# Values that commonly mark missing data when a file does not declare it
SENTINELS = (-9999, -999, -32768, -3.4028234663852886e38, 255, 65535)

# Most pixels whose values are described, and the memory each takes to read,
# compute as floats, and convert to numpy, measured on an 8-bit file
LARGEST = 100_000_000
BYTES_PER_PIXEL = 14


def check(paths):
    """Print the description of each file and of each pair of files."""
    grids = {}
    for path in paths:
        try:
            grids[path] = describe(path)
        except geoai.GeoaiError as error:
            print(f"{path}\n  ! geoai cannot read it: {error}")
    names = list(grids)
    for i, a in enumerate(names):
        for b in names[i + 1 :]:
            compare(a, grids[a], b, grids[b])


def describe(path):
    """Print what the file at ``path`` holds, and return its grid."""
    import numpy as np

    grid = geoai.read_grid(path)
    bounds, crs = grid.bounds, grid.crs
    unit = "m" if crs and crs.is_projected else "degrees" if crs else "units"
    print(path)
    print(f"  crs: {crs if crs else 'unknown'}")
    print(
        f"  size: {grid.width} x {grid.height} pixels of"
        f" {grid.pixel_size[0]:.6g} x {grid.pixel_size[1]:.6g} {unit}"
    )
    print(
        f"  bounds: west {bounds.west:.6g}, south {bounds.south:.6g},"
        f" east {bounds.east:.6g}, north {bounds.north:.6g}"
    )
    print(f"  extent: {extent(grid)}")
    warnings = []
    pixels = grid.width * grid.height
    if pixels > LARGEST:
        memory = pixels * BYTES_PER_PIXEL / 1e9
        print(f"  pixels: {pixels:,}, too many to read here")
        warnings.append(
            f"reading every pixel would take about {memory:,.0f} GB of memory:"
            " do not read it whole with geoai or numpy.  Describe its values"
            " from a reduced view or a window read with rasterio, as the"
            " interop guide shows"
        )
        valid = None
    else:
        values = geoai.read(path).compute(nodata=float("nan")).to_numpy()
        valid = values[~np.isnan(values)]
        missing = 1 - valid.size / values.size
        print(f"  missing: {missing:.1%} of pixels")
    if crs is None:
        warnings.append("unknown CRS: geoai cannot check it against the others")
    elif not crs.is_projected and not (
        -180 <= bounds.west <= bounds.east <= 360
        and -90 <= bounds.south <= bounds.north <= 90
    ):
        warnings.append(
            "bounds are outside longitude and latitude,"
            " so the CRS label is probably wrong"
        )
    if valid is not None and valid.size == 0:
        warnings.append("every pixel is missing")
    elif valid is not None:
        warnings += distribution(valid)
        if missing > 0.9:
            warnings.append("more than 90% of pixels are missing")
    for warning in warnings:
        print(f"  ! {warning}")
    return grid


def distribution(valid):
    """Print the distribution of the valid values, and return warnings."""
    import numpy as np

    q = np.percentile(valid, [0, 1, 50, 99, 100])
    print(
        f"  values: min {q[0]:.6g}, 1% {q[1]:.6g}, median {q[2]:.6g},"
        f" 99% {q[3]:.6g}, max {q[4]:.6g}"
    )
    distinct = np.unique(valid)
    integers = bool(np.all(valid == np.round(valid)))
    if distinct.size <= 12:
        listed = ", ".join(f"{value:g}" for value in distinct)
        print(f"  distinct values ({distinct.size}): {listed}")
        if integers:
            print("  looks categorical: classes or a mask, not a measurement")
    else:
        kind = "all integers" if integers else "continuous"
        print(f"  distinct values: {distinct.size}, {kind}")
        if integers:
            print(
                "  stored as integers: if this is a measurement, check the"
                " source for a scale factor, which geoai does not apply"
            )
    warnings = []
    if distinct.size == 1:
        warnings.append(
            f"every valid pixel is {distinct[0]:g}: a mask, or a constant by mistake?"
        )
    for sentinel in SENTINELS:
        share = float(np.mean(valid == sentinel))
        if share > 0 and (sentinel < 0 or share > 0.05):
            warnings.append(
                f"{share:.1%} of pixels are {sentinel:g}, a common nodata"
                " marker the file does not declare"
            )
    return warnings


def compare(name_a, a, name_b, b):
    """Print how the grids ``a`` and ``b`` of two files line up."""
    print(f"{name_a} vs {name_b}")
    if a.crs != b.crs:
        print(f"  ! different CRS ({a.crs} vs {b.crs}): reproject one first")
        return
    ab, bb = a.bounds, b.bounds
    width = min(ab.east, bb.east) - max(ab.west, bb.west)
    height = min(ab.north, bb.north) - max(ab.south, bb.south)
    if width <= 0 or height <= 0:
        print("  ! no overlap: these files cover different places")
        return
    area_a = (ab.east - ab.west) * (ab.north - ab.south)
    area_b = (bb.east - bb.west) * (bb.north - bb.south)
    overlap = width * height
    print(
        f"  overlap: {overlap / area_a:.0%} of {name_a},"
        f" {overlap / area_b:.0%} of {name_b}"
    )
    ratio = max(area_a, area_b) / min(area_a, area_b)
    if ratio >= 100:
        print(
            f"  ! one covers {ratio:,.0f} times the area of the other:"
            " different scales of study, such as a town and a country"
        )
    for name, area, other in ((name_a, area_a, name_b), (name_b, area_b, name_a)):
        if overlap / area < 0.9:
            print(
                f"  ! {other} covers only {overlap / area:.0%} of {name}: on"
                f" {name}'s grid, the result is missing outside the overlap,"
                f" or computed without {other} if it is optional"
            )
    ratio = a.pixel_size[0] / b.pixel_size[0]
    if not math.isclose(ratio, 1, rel_tol=1e-6):
        print(
            f"  pixel size ratio {ratio:.3g}: the coarser file is repeated or"
            " skipped to match the output grid"
        )
        if max(ratio, 1 / ratio) >= 10:
            print("  ! pixel sizes differ tenfold or more")


def extent(grid):
    """Size of ``grid`` and its pixels on the ground, and where it lies."""
    b = grid.bounds
    if grid.crs is None:
        return "unknown: no CRS"
    if grid.crs.is_projected:
        width, height = (b.east - b.west) / 1000, (b.north - b.south) / 1000
        pixel = grid.pixel_size[0]
        where = f"in EPSG:{grid.crs.code}"
    else:
        # Kilometres per degree, east to west at the middle latitude
        middle = (b.south + b.north) / 2
        km_x, km_y = 111.32 * math.cos(math.radians(middle)), 110.57
        width, height = (b.east - b.west) * km_x, (b.north - b.south) * km_y
        pixel = grid.pixel_size[0] * km_x * 1000
        longitude = (b.west + b.east) / 2
        where = (
            f"centered near {abs(longitude):.2f}°{'E' if longitude >= 0 else 'W'},"
            f" {abs(middle):.2f}°{'N' if middle >= 0 else 'S'}"
        )
    return (
        f"about {number(width)} x {number(height)} km,"
        f" pixels about {number(pixel)} m, {where}"
    )


def number(value):
    """``value`` rounded to three significant digits, without exponents."""
    if value == 0:
        return "0"
    digits = max(0, 2 - math.floor(math.log10(abs(value))))
    return f"{round(value, digits):,.{digits}f}"
