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


def write_at(path, values, origin):
    grid = Grid(values.shape[1], values.shape[0], origin=origin, pixel_size=(0.01, 0.01), crs=Crs.WGS84)
    geoai.write(Raster.from_numpy(values, grid), path)
    return str(path)


def test_a_large_file_is_described_from_a_reduced_view(tmp_path, capsys, monkeypatch):
    monkeypatch.setattr(_check, "LARGEST", 3)
    monkeypatch.setattr(_check, "SAMPLED", 4)
    values = np.arange(16, dtype="float32").reshape(4, 4)
    _check.check([write(tmp_path / "a.tif", values)])
    out = capsys.readouterr().out
    assert "pixels: 16" in out
    assert "values below are from 1 pixel in 2 x 2 (4 pixels)" in out
    assert "values: min 5" in out  # the centers of the 2 x 2 blocks
    assert "rasterio" not in out


def test_values_seen_in_a_sample_are_not_said_to_be_all(tmp_path, capsys, monkeypatch):
    monkeypatch.setattr(_check, "LARGEST", 3)
    monkeypatch.setattr(_check, "SAMPLED", 4)
    classes = np.ones((4, 4), "uint8")
    classes[0, 0] = 5  # a rare class, which the sample misses
    _check.check([write(tmp_path / "a.tif", classes)])
    out = capsys.readouterr().out
    assert "distinct values in the sample (1): 1" in out
    assert "count the whole file" in out
    assert "every valid sampled pixel is 1" in out


def test_how_samples_are_stored_is_printed(tmp_path, capsys):
    _check.check([write(tmp_path / "a.tif", np.ones((2, 2), "uint8"), nodata=255)])
    out = capsys.readouterr().out
    assert "stored: u8, nodata 255; LZW, in strips" in out
    assert "description: a" in out


def test_a_scale_factor_is_flagged(tmp_path, capsys, monkeypatch):
    path = write(tmp_path / "a.tif", np.array([[5000, 6000]], "float32"))
    header = geoai._geoai._header(path) | {"sample_type": "u16", "scale": 0.0001, "offset": 0.0}
    monkeypatch.setattr(geoai._geoai, "_header", lambda _: header)
    _check.check([path])
    out = capsys.readouterr().out
    assert "scale 0.0001, offset 0" in out
    assert "! samples are stored scaled: each stands for sample x 0.0001 + 0" in out
    assert "check its source for a scale factor" not in out


def test_grids_that_do_not_line_up_are_flagged(tmp_path, capsys):
    ones = np.ones((10, 10), "float32")
    a = write_at(tmp_path / "a.tif", ones, (120.0, 15.0))
    same = write_at(tmp_path / "same.tif", ones, (120.0, 15.0))
    whole = write_at(tmp_path / "whole.tif", ones, (120.01, 15.0))
    half = write_at(tmp_path / "half.tif", ones, (120.005, 15.0))
    _check.check([a, same, whole, half])
    out = capsys.readouterr().out
    assert f"{same}\n  same grid" in out
    assert "overlap: 90% of" in out and "starts +1 columns and +0 rows" in out
    assert "! pixels are offset by 0.50 x 0.00 of a pixel" in out


def test_an_unreadable_file_is_reported(tmp_path, capsys):
    path = tmp_path / "text.tif"
    path.write_text("not a TIFF")
    _check.check([str(path)])
    assert "geoai cannot read it" in capsys.readouterr().out
