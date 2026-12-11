# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Description of raster files before geoai uses them, flagging what looks
wrong.

For each file: its grid, CRS, bounds, size on the ground, how its samples
are stored (type, nodata, scale and offset, compression), the share of
missing pixels, and the distribution of its values.  For each pair of files:
whether they share a CRS, how far they overlap, whether their pixels line
up, and how their areas and pixel sizes compare.  Lines starting with ``!``
are warnings.  The files are only read.

A file of more than ``LARGEST`` pixels is described from a reduced view of
about ``SAMPLED`` pixels evenly spread over it, which geoai reads a tile at a
time, so files of any size are described quickly in little memory.
"""

import math

import geoai

# Values that commonly mark missing data when a file does not declare it
SENTINELS = (-9999, -999, -32768, -3.4028234663852886e38, 255, 65535)

# Most pixels described one by one, and how many a reduced view of a larger
# file holds
LARGEST = 20_000_000
SAMPLED = 10_000_000


def check(paths):
    """Print the description of each file and of each pair of files."""
    grids = {}
    for path in paths:
        try:
            grids[path] = describe(path)
        except geoai.GeoaiError as error:
            print(
                f"  ! geoai cannot read it: {error}.  The inputs guide shows"
                " how to rewrite it"
            )
    names = list(grids)
    for i, a in enumerate(names):
        for b in names[i + 1 :]:
            compare(a, grids[a], b, grids[b])


def describe(path):
    """Print what the file at ``path`` holds, and return its grid."""
    import numpy as np

    print(path)
    grid = geoai.read_grid(path)
    bounds, crs = grid.bounds, grid.crs
    unit = "m" if crs and crs.is_projected else "degrees" if crs else "units"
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
    warnings, scaled = stored(path)
    pixels = grid.width * grid.height
    view = grid
    if pixels > LARGEST:
        step = math.ceil(math.sqrt(pixels / SAMPLED))
        view = reduced(grid, step)
        gigabytes = pixels * 4 / 1e9
        advice = (
            ": too large to hold at once, so compute it in bands or windows,"
            " or as a reduced view (the large-files guide)"
            if gigabytes > 1
            else ""
        )
        print(f"  pixels: {pixels:,}, {gigabytes:,.1f} GB as f32{advice}")
        print(
            f"  values below are from 1 pixel in {step} x {step}"
            f" ({view.width * view.height:,} pixels), so they are estimates"
        )
    values = geoai.read(path).compute(view, nodata=float("nan")).to_numpy()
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
    if valid.size == 0:
        warnings.append("every pixel is missing")
    else:
        warnings += distribution(valid, scaled, sampled=view != grid)
        if missing > 0.9:
            warnings.append("more than 90% of pixels are missing")
    for warning in warnings:
        print(f"  ! {warning}")
    return grid


def stored(path):
    """Print how the samples of the file at ``path`` are stored, and return
    warnings and whether a scale or offset applies to them."""
    try:
        header = geoai._geoai._header(path)
    except geoai.GeoaiError:
        return [], False
    parts = [header["sample_type"]]
    if header["bands"] != 1:
        parts.append(f"{header['bands']} bands")
    parts.append(f"nodata {header['nodata']}" if header["nodata"] else "no nodata value")
    scale, offset = header["scale"], header["offset"]
    if scale not in (None, 1) or offset not in (None, 0):
        parts.append(f"scale {scale if scale is not None else 1:g}")
        parts.append(f"offset {offset if offset is not None else 0:g}")
    tile = header["tile"]
    layout = f"{tile[0]} x {tile[1]} tiles" if tile else "strips"
    print(f"  stored: {', '.join(parts)}; {header['compression']}, in {layout}")
    if header["description"]:
        print(f"  description: {header['description']}")
    warnings = []
    if header["bands"] != 1:
        warnings.append(f"{header['bands']} bands: geoai reads only single-band files")
    scaled = scale not in (None, 1) or offset not in (None, 0)
    if scaled:
        factor, shift = scale if scale is not None else 1, offset if offset is not None else 0
        warnings.append(
            f"samples are stored scaled: each stands for sample x {factor:g} +"
            f" {shift:g}, which geoai does not apply.  The values below are the"
            " stored samples: convert thresholds to them, or scale the results"
        )
    return warnings, scaled


def distribution(valid, scaled=False, sampled=False):
    """Print the distribution of the valid values, and return warnings.
    ``scaled`` says that the file declares a scale or offset, and
    ``sampled`` that the values are a reduced view of the file."""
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
        seen = "in the sample " if sampled else ""
        print(f"  distinct values {seen}({distinct.size}): {listed}")
        if sampled:
            print(
                "  a value too rare to fall in the sample is not listed: count"
                " the whole file before stating which values it holds"
            )
        if integers:
            print("  looks categorical: classes or a mask, not a measurement")
    else:
        kind = "all integers" if integers else "continuous"
        print(f"  distinct values: {distinct.size}, {kind}")
        if integers and not scaled:
            print(
                "  stored as integers: if this is a measurement, check its"
                " source for a scale factor, which the file does not declare"
            )
    warnings = []
    if distinct.size == 1:
        where = "sampled pixel" if sampled else "pixel"
        warnings.append(
            f"every valid {where} is {distinct[0]:g}: a mask, or a constant by mistake?"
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
    if a == b:
        print("  same grid")
    else:
        print(
            f"  overlap: {share(overlap / area_a)} of {name_a},"
            f" {share(overlap / area_b)} of {name_b}"
        )
        alignment(a, b)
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


def reduced(grid, step):
    """Grid of every ``step``th pixel of ``grid`` in each direction."""
    (width, height), (x, y) = grid.pixel_size, grid.origin
    return geoai.Grid(
        grid.width // step,
        grid.height // step,
        origin=(x, y),
        pixel_size=(width * step, height * step),
        crs=grid.crs,
    )


def share(fraction):
    """``fraction`` as a percentage, which reads 100% only if it is."""
    if fraction < 1 and fraction >= 0.995:
        return f"{math.floor(fraction * 10000) / 100:.2f}%"
    return f"{fraction:.0%}"


def alignment(a, b):
    """Print whether the pixels of grids ``a`` and ``b``, of one pixel size,
    line up."""
    (wa, ha), (wb, hb) = a.pixel_size, b.pixel_size
    if not (math.isclose(wa, wb, rel_tol=1e-9) and math.isclose(ha, hb, rel_tol=1e-9)):
        return
    columns = (b.origin[0] - a.origin[0]) / wa
    rows = (a.origin[1] - b.origin[1]) / ha
    whole = all(abs(n - round(n)) < 1e-6 for n in (columns, rows))
    if not whole:
        print(
            f"  ! pixels are offset by {columns % 1:.2f} x {rows % 1:.2f} of a"
            " pixel: they do not line up, so sampling one on the other's grid"
            " shifts its values by up to half a pixel"
        )
    elif (a.width, a.height) != (b.width, b.height) or columns or rows:
        print(
            f"  pixels line up, but the second starts {round(columns):+d} columns"
            f" and {round(rows):+d} rows from the first, and is"
            f" {b.width} x {b.height} pixels rather than {a.width} x {a.height}:"
            " compute on one grid, and say which"
        )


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
