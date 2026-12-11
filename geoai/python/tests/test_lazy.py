# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Files over an eighth of the memory budget, read a tile or strip at a time
as they are sampled, which give the samples of the files decoded whole.

The files are written by GDAL, through rasterio, in the tiles, strips,
compressions, and predictors that it writes; the tests are skipped without
rasterio.
"""

import numpy as np
import pytest

import geoai
from geoai import GeoaiError, Grid

rasterio = pytest.importorskip("rasterio")

#: Pixels across and down the files, which no tile or strip divides
WIDTH, HEIGHT = 101, 67

#: Budget under which every file is read lazily, and its results computed
LAZY = "40kB"

DTYPES = ["uint8", "int8", "uint16", "int16", "uint32", "int32", "float32", "float64"]

LAYOUTS = {
    "tiles": {"tiled": True, "blockxsize": 16, "blockysize": 16},
    "wide tiles": {"tiled": True, "blockxsize": 32, "blockysize": 16},
    "strips": {"tiled": False, "blockysize": 5},
}


def samples(dtype):
    """Pseudorandom samples of ``dtype``, any value of an integer type, and
    some infinite or not a number."""
    generator = np.random.default_rng(DTYPES.index(dtype))
    shape = (HEIGHT, WIDTH)
    if np.dtype(dtype).kind == "f":
        values = (generator.normal(size=shape) * 1000).astype(dtype)
        values.flat[[7, 70, 700]] = [np.nan, np.inf, -np.inf]
        return values
    info = np.iinfo(dtype)
    return generator.integers(
        info.min, info.max, size=shape, endpoint=True, dtype=dtype
    )


def cases():
    for dtype in DTYPES:
        predictors = [1, 2, 3] if np.dtype(dtype).kind == "f" else [1, 2]
        for layout in LAYOUTS:
            for compress in ["lzw", "deflate", "zstd"]:
                for predictor in predictors:
                    yield dtype, layout, compress, predictor


@pytest.mark.parametrize("dtype, layout, compress, predictor", list(cases()))
def test_files_read_as_sampled_give_the_samples_decoded_whole(
    tmp_path, monkeypatch, dtype, layout, compress, predictor
):
    values = samples(dtype)
    # The nodata value, which a few samples hold
    nodata = values.flat[5].item()
    values.flat[[100, -1]] = nodata
    path = tmp_path / "image.tif"
    profile = {
        "driver": "GTiff",
        "width": WIDTH,
        "height": HEIGHT,
        "count": 1,
        "dtype": dtype,
        "crs": "EPSG:4326",
        "transform": rasterio.transform.from_origin(10, 50, 0.5, 0.25),
        "nodata": nodata,
        "compress": compress,
        "predictor": predictor,
    }
    with rasterio.open(path, "w", **profile, **LAYOUTS[layout]) as out:
        out.write(values, 1)

    try:
        whole = geoai.read(path)
    except GeoaiError as error:
        # The tiff crate fails to decode some LZW tiles that cross the right
        # edge, which GDAL reads; read lazily, they fail as they are sampled
        assert compress == "lzw" and "no lzw end code found" in str(error)
        monkeypatch.setenv("GEOAI_MAX_MEMORY", LAZY)
        with pytest.raises(GeoaiError, match="cannot decode tile .*: no lzw end code"):
            geoai.read(path).compute(nodata=-1)
        return
    monkeypatch.setenv("GEOAI_MAX_MEMORY", LAZY)
    lazy = geoai.read(path)
    grid = whole.grid
    assert lazy.grid == grid
    (west, north), (width, height) = grid.origin, grid.pixel_size
    computed = []
    for other in [
        grid,
        # Two pixels beyond each edge, shifted by a third of a pixel
        Grid(
            WIDTH + 4,
            HEIGHT + 4,
            origin=(west - 2 * width + width / 3, north + 2 * height),
            pixel_size=(width, height),
            crs=grid.crs,
        ),
        # Coarser
        Grid(
            WIDTH // 3,
            HEIGHT // 3,
            origin=(west, north),
            pixel_size=(width * 3, height * 3),
        ),
    ]:
        computed.append(
            (whole.compute(other, nodata=-1), lazy.compute(other, nodata=-1))
        )
    computed.append((None, lazy.compute(nodata=-1)))
    # The rasters and their copies are larger than the budget
    monkeypatch.delenv("GEOAI_MAX_MEMORY")
    for expected, raster in computed[:-1]:
        assert np.array_equal(raster.to_numpy(), expected.to_numpy())

    # And both give the samples that rasterio reads
    expected = values.astype(np.float32)
    missing = (values == nodata) | ~np.isfinite(values)
    expected[missing] = -1
    assert np.array_equal(computed[-1][1].to_numpy(), expected)
    for row, column in [(0, 0), (HEIGHT - 1, WIDTH - 1), (40, 99), (66, 17)]:
        x, y = west + (column + 0.5) * width, north - (row + 0.5) * height
        value = None if missing[row, column] else float(values[row, column])
        assert lazy.sample(x, y) == value
    assert lazy.sample(west - 0.1, north - 0.1) is None
