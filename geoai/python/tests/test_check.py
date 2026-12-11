# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""``python -m geoai check``, which describes raster files."""

import numpy as np

import geoai
from geoai import Crs, Grid, Raster, _check


def write(path, values, nodata=None):
    grid = Grid(
        values.shape[1],
        values.shape[0],
        origin=(120, 15),
        pixel_size=(0.01, 0.01),
        crs=Crs.WGS84,
    )
    geoai.write(Raster.from_numpy(values, grid, nodata), path)
    return str(path)


def test_a_file_is_described_with_its_values(tmp_path, capsys):
    values = np.array([[1, 2], [3, -9999]], "float32")
    _check.check([write(tmp_path / "a.tif", values)])
    out = capsys.readouterr().out
    assert "crs: EPSG:4326" in out
    assert "values: min -9999" in out
    assert "-9999, a common nodata marker" in out


def test_a_large_file_is_described_from_its_header(tmp_path, capsys, monkeypatch):
    monkeypatch.setattr(_check, "LARGEST", 3)
    a = write(tmp_path / "a.tif", np.ones((2, 2), "float32"))
    b = write(tmp_path / "b.tif", np.ones((2, 3), "float32"))
    monkeypatch.setattr(geoai, "read", None)  # reading the pixels would fail
    _check.check([a, b])
    out = capsys.readouterr().out
    assert "pixels: 4, too many to read here" in out
    assert "GB of memory" in out and "interop guide" in out
    assert "values:" not in out
    assert f"{a} vs {b}" in out  # grids are still compared


def test_an_unreadable_file_is_reported(tmp_path, capsys):
    path = tmp_path / "text.tif"
    path.write_text("not a TIFF")
    _check.check([str(path)])
    assert "geoai cannot read it" in capsys.readouterr().out
