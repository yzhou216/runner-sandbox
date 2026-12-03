# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""The earthquake hazard, written in Python and run from Scheme, as in
tests/earthquake.rs."""

from collections import Counter

import numpy as np
import pytest
from conftest import row

import geoai
from geoai import cond, if_, missing, optional, pixelwise

NODATA = -9999.0

# Two pixels without data, then values on either side of each class boundary
PGA = [NODATA, NODATA, 49.9, 50.0, 149.9, 150.0, 300.0]


def earthquake(pga, land):
    """Python version of hazards/earthquake.scm."""
    return pixelwise(
        cond(
            (missing(pga), if_(missing(land), 0, 1)),
            (pga < 50, 2),
            (pga < 150, 3),
            (pga < 300, 4),
            else_=5,
        )
    )


def test_classes_follow_pga_thresholds():
    pga = row(PGA, nodata=NODATA)
    land = row([0, 1, 1, 1, 1, 1, 1], dtype=np.uint8, nodata=0)
    classes = earthquake(pga, None).compute(pga.grid, dtype="u8")
    assert classes.to_numpy()[0].tolist() == [0, 0, 2, 3, 3, 4, 5]
    classes = earthquake(pga, land).compute(pga.grid, dtype="u8")
    assert classes.to_numpy()[0].tolist() == [0, 1, 2, 3, 3, 4, 5]


def test_scheme_classes_follow_pga_thresholds():
    hazard = geoai.Catalog.builtin()["earthquake"]
    pga = row(PGA, nodata=NODATA)
    land = row([0, 1, 1, 1, 1, 1, 1], dtype=np.uint8, nodata=0)
    classes = hazard.evaluate(pga=pga)
    assert classes.to_numpy()[0].tolist() == [0, 0, 2, 3, 3, 4, 5]
    classes = hazard.evaluate(pga=pga, land=land)
    assert classes.to_numpy()[0].tolist() == [0, 1, 2, 3, 3, 4, 5]


@pytest.mark.parametrize("source", ["python", "scheme", "decorator"])
def test_reproduces_the_reference_classes(data, source):
    """The reference output has tiles the tiff crate cannot decode, so this
    compares the number of pixels in each class.  Without a land mask, the
    reference's class 1 pixels are class 0."""
    pga = geoai.read(data / "PGA_250y.tif")
    grid = geoai.read_grid(data / "hazard_earthquake.tif")
    if source == "python":
        classes = earthquake(pga, None).compute(grid, dtype="u8")
    elif source == "scheme":
        classes = geoai.Catalog.builtin()["earthquake"].evaluate(grid, pga=pga)
    else:
        hazard = geoai.hazard(type="u8", inputs=["pga", optional("land")])(earthquake)
        classes = hazard.evaluate(grid, pga=data / "PGA_250y.tif")
    counts = Counter(classes.to_numpy().ravel().tolist())
    assert counts == {
        0: 58_429_720 + 8_696_400,
        2: 61_951,
        3: 8_283_598,
        4: 2_995_352,
        5: 76_518,
    }
