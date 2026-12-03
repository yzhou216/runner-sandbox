# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Helpers shared by the tests."""

from pathlib import Path

import numpy as np
import pytest

import geoai

DATA = Path(__file__).resolve().parents[2] / "tests" / "data"


@pytest.fixture
def data():
    """Directory of the test data, skipping the test if Git LFS has not
    fetched it."""
    if (DATA / "PGA_250y.tif").read_bytes().startswith(b"version https://git-lfs"):
        pytest.skip("the test data has not been fetched; run git lfs pull")
    return DATA


def row(values, dtype=np.float32, nodata=None):
    """Raster of a single row of pixels holding ``values``."""
    array = np.array([values], dtype=dtype)
    return geoai.Raster.from_numpy(array, geoai.Grid(len(values), 1), nodata)


def values(layer, dtype="f32", nodata=None):
    """Values of ``layer`` along the row of pixels it was computed from."""
    return layer.compute(dtype=dtype, nodata=nodata).to_numpy()[0].tolist()
