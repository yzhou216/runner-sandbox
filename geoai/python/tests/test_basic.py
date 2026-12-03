# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Georeferencing types, rasters, and files."""

import threading

import numpy as np
import pytest
from conftest import row

import geoai
from geoai import Crs, GeoaiError, Grid


def test_module_imports():
    assert issubclass(GeoaiError, RuntimeError)
    assert issubclass(geoai.Raster, geoai.Layer)
    assert issubclass(geoai.Layer, geoai.Expr)


def test_crs():
    assert Crs.geographic(4326) == Crs.WGS84
    assert Crs.projected(4326) != Crs.WGS84
    assert Crs.projected(32610).code == 32610
    assert Crs.projected(32610).is_projected
    assert str(Crs.WGS84) == "EPSG:4326"
    assert len({Crs.WGS84, Crs.geographic(4326)}) == 1


def test_grids_are_immutable():
    grid = Grid(4, 2)
    moved = grid.with_origin(10, 20).with_pixel_size(0.5, 2).with_crs(Crs.WGS84)
    assert grid == Grid(4, 2)
    assert moved.origin == (10, 20)
    assert moved.pixel_size == (0.5, 2)
    assert moved.crs == Crs.WGS84
    assert moved.shape == (2, 4)
    bounds = moved.bounds
    assert (bounds.west, bounds.south, bounds.east, bounds.north) == (10, 16, 12, 20)


def test_constant_computes_on_any_grid():
    raster = geoai.constant(7).compute(Grid(3, 2), dtype="u8")
    assert raster.dtype == "u8"
    assert raster.to_numpy().tolist() == [[7, 7, 7], [7, 7, 7]]
    stats = raster.stats()
    assert (stats.count, stats.min, stats.max, stats.mean) == (6, 7, 7, 7)


def test_numpy_round_trip():
    array = np.arange(6, dtype=np.float32).reshape(2, 3)
    raster = geoai.Raster.from_numpy(array, Grid(3, 2), nodata=0)
    assert raster.nodata == 0.0
    assert raster.grid == Grid(3, 2)
    assert np.array_equal(raster.to_numpy(), array)
    assert raster.stats().count == 5
    # Rows run south from the origin
    assert raster.sample(0.5, -0.5) is None
    assert raster.sample(1.5, -0.5) == 1
    assert raster.sample(1.5, 0.5) is None


def test_numpy_arrays_must_match_the_grid():
    with pytest.raises(GeoaiError, match="shape \\(2, 3\\)"):
        geoai.Raster.from_numpy(np.zeros((2, 3), np.uint8), Grid(2, 3))
    with pytest.raises(TypeError, match="uint8 or float32, found a 2-D array of int64"):
        geoai.Raster.from_numpy(np.zeros((2, 3), np.int64), Grid(3, 2))
    with pytest.raises(GeoaiError, match="nodata 300 does not fit in u8"):
        geoai.Raster.from_numpy(np.zeros((1, 1), np.uint8), Grid(1, 1), 300)


def test_rasters_are_layers():
    raster = row([1, 2, 3])
    assert raster.compute(dtype="u8").to_numpy().tolist() == [[1, 2, 3]]


def test_missing_values_need_nodata():
    layer = row([1, 2], nodata=2)
    with pytest.raises(GeoaiError, match="missing value, and no nodata"):
        layer.compute()
    assert layer.compute(nodata=-1).to_numpy().tolist() == [[1, -1]]


def test_compute_checks_its_arguments():
    with pytest.raises(GeoaiError, match="no grid of its own"):
        geoai.constant(1).compute()
    with pytest.raises(GeoaiError, match="unknown sample type `i16`"):
        geoai.constant(1).compute(Grid(1, 1), dtype="i16")
    with pytest.raises(GeoaiError, match="nodata -1 does not fit in u8"):
        geoai.constant(1).compute(Grid(1, 1), dtype="u8", nodata=-1)
    with pytest.raises(GeoaiError, match="256 does not fit in u8"):
        geoai.constant(256).compute(Grid(1, 1), dtype="u8")


def test_files_round_trip(tmp_path):
    grid = Grid(3, 1, origin=(100, 50), pixel_size=(2, 2), crs=Crs.WGS84)
    raster = geoai.Raster.from_numpy(np.array([[1, 2, 255]], np.uint8), grid, 255)
    path = tmp_path / "classes.tif"
    geoai.write(raster, path, description="classes")
    assert geoai.read_grid(path) == grid
    layer = geoai.read(str(path))
    assert layer.grid == grid
    assert layer.crs == Crs.WGS84
    assert layer.compute(dtype="u8", nodata=0).to_numpy().tolist() == [[1, 2, 0]]


def test_files_are_named_by_paths_or_urls(tmp_path):
    path = tmp_path / "classes.tif"
    geoai.write(row([1, 2], dtype=np.uint8), path.as_uri())
    assert geoai.read(path).compute(dtype="u8").to_numpy().tolist() == [[1, 2]]
    assert geoai.read_grid(path.as_uri()) == geoai.read_grid(path)
    with pytest.raises(GeoaiError, match="Unable to recognise URL"):
        geoai.read("ftp://example.org/classes.tif")
    with pytest.raises(TypeError, match="expected a path or a URL, found int"):
        geoai.read(1)


def test_errors_keep_their_causes(tmp_path):
    with pytest.raises(GeoaiError, match="cannot read .*missing.tif: .*"):
        geoai.read(tmp_path / "missing.tif")
    with pytest.raises(GeoaiError, match="expected a .tif or .tiff file extension"):
        geoai.write(row([1]).compute(), tmp_path / "out.png")


def test_compute_lets_other_threads_run():
    # A grid large enough that computing it takes a while
    layer = geoai.constant(1) + geoai.constant(2)
    pixelwise = geoai.pixelwise(layer)
    results = []
    thread = threading.Thread(
        target=lambda: results.append(pixelwise.compute(Grid(2000, 2000)).stats())
    )
    thread.start()
    thread.join()
    assert results[0].mean == 3
