# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Layers and hazards written to files a band of rows at a time, which give
the files of the rasters computed whole."""

import numpy as np
import pytest

import geoai
from geoai import Crs, GeoaiError, Grid

#: Grid of three strips of 1 MB of f32 samples, which a budget of 2 MB, a
#: quarter of it for the bands, writes a strip at a time
GRID = Grid(1000, 700, origin=(100, 15), pixel_size=(0.01, 0.02), crs=Crs.WGS84)


def same(first, second):
    """Whether the files ``first`` and ``second`` hold the same bytes."""
    return first.read_bytes() == second.read_bytes()


def depths():
    """Raster of depths on ``GRID``, missing where they are 0."""
    array = (np.arange(GRID.width * GRID.height) % 997).astype(np.float32)
    return geoai.Raster.from_numpy(array.reshape(GRID.shape), GRID, nodata=0)


def test_layers_are_written_as_their_rasters(tmp_path, monkeypatch):
    depth = depths()
    layer = geoai.pixelwise(depth * 2 + 1)
    geoai.write(layer.compute(nodata=-1), tmp_path / "raster.tif")
    classes = geoai.pixelwise(geoai.cond((depth < 300, 1), else_=2))
    geoai.write(classes.compute(dtype="u8", nodata=0), tmp_path / "classes.tif")
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "2MB")
    geoai.write(layer, tmp_path / "layer.tif", description="raster", nodata=-1)
    geoai.write(
        classes, tmp_path / "bands.tif", description="classes", dtype="u8", nodata=0
    )
    assert same(tmp_path / "layer.tif", tmp_path / "raster.tif")
    assert same(tmp_path / "bands.tif", tmp_path / "classes.tif")
    assert sorted(path.name for path in tmp_path.iterdir()) == [
        "bands.tif",
        "classes.tif",
        "layer.tif",
        "raster.tif",
    ]


def test_layers_are_written_on_any_grid(tmp_path):
    grid = Grid(3, 2, origin=(10, 20), crs=Crs.WGS84)
    geoai.write(geoai.constant(7), tmp_path / "seven.tif", grid=grid, dtype="u8")
    seven = geoai.read(tmp_path / "seven.tif")
    assert seven.grid == grid
    assert seven.compute(dtype="u8").to_numpy().tolist() == [[7, 7, 7], [7, 7, 7]]
    # A layer read from a file is written on its own grid, as f32
    geoai.write(geoai.pixelwise(seven + 1), tmp_path / "eight.tif")
    eight = geoai.read(tmp_path / "eight.tif").compute()
    assert eight.grid == grid
    assert eight.dtype == "f32"
    assert eight.to_numpy().tolist() == [[8, 8, 8], [8, 8, 8]]


def test_write_checks_its_arguments(tmp_path):
    with pytest.raises(GeoaiError, match="no grid of its own; pass the grid"):
        geoai.write(geoai.constant(1), tmp_path / "out.tif")
    with pytest.raises(GeoaiError, match="nodata 300 does not fit in u8"):
        geoai.write(
            geoai.constant(1), tmp_path / "out.tif", grid=GRID, dtype="u8", nodata=300
        )
    with pytest.raises(GeoaiError, match="unknown sample type `i16`"):
        geoai.write(geoai.constant(1), tmp_path / "out.tif", grid=GRID, dtype="i16")
    # A raster is written as it is
    with pytest.raises(ValueError, match="a raster is written as it is"):
        geoai.write(depths(), tmp_path / "out.tif", dtype="f32")
    with pytest.raises(TypeError):
        geoai.write(geoai.constant(1) + 1, tmp_path / "out.tif", grid=GRID)
    assert list(tmp_path.iterdir()) == []


def test_failed_writes_leave_no_file(tmp_path, monkeypatch):
    path = tmp_path / "depth.tif"
    # Missing values, the first of them in the first band
    missing = geoai.pixelwise(depths() * 1)
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "2MB")
    # An error of the computation, not of the file
    with pytest.raises(GeoaiError, match="^at .*: missing value, and no nodata"):
        geoai.write(missing, path)
    assert list(tmp_path.iterdir()) == []
    geoai.write(geoai.constant(1), path, grid=Grid(2, 1))
    before = path.read_bytes()
    with pytest.raises(GeoaiError, match="missing value"):
        geoai.write(missing, path)
    assert list(tmp_path.iterdir()) == [path]
    assert path.read_bytes() == before


def test_layers_may_be_written_over_the_files_they_read(tmp_path, monkeypatch):
    path = tmp_path / "depth.tif"
    geoai.write(depths(), path)
    expected = geoai.pixelwise(depths() * 2).compute(nodata=-1).to_numpy()
    # The file, of 2.8 MB, is read a strip at a time
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "2MB")
    depth = geoai.read(path)
    geoai.write(geoai.pixelwise(depth * 2), path, nodata=-1)
    assert list(tmp_path.iterdir()) == [path]
    monkeypatch.delenv("GEOAI_MAX_MEMORY")
    assert np.array_equal(geoai.read(path).compute(nodata=-1).to_numpy(), expected)
    # The layer goes on reading the file it opened
    assert depth.sample(100.015, 14.99) == 1


def test_hazards_are_evaluated_to_files(tmp_path, monkeypatch):
    @geoai.hazard(description="twice the depth", nodata=-1)
    def double(depth):
        return depth * 2

    depth = depths()
    raster = double.evaluate(depth=depth)
    geoai.write(raster, tmp_path / "evaluated.tif", description="twice the depth")
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "2MB")
    double.evaluate_to(tmp_path / "streamed.tif", depth=depth)
    assert same(tmp_path / "streamed.tif", tmp_path / "evaluated.tif")

    # The path and the grid are positional, so an input may be named path
    @geoai.hazard
    def copy(path):
        return path

    copy.evaluate_to(tmp_path / "copy.tif", Grid(2, 1), path=geoai.constant(3))
    assert geoai.read(tmp_path / "copy.tif").compute().to_numpy().tolist() == [[3, 3]]
    # Checked before the inputs are read
    with pytest.raises(GeoaiError, match="expected a .tif or .tiff file extension"):
        copy.evaluate_to(tmp_path / "copy.png", path="missing.tif")


def test_built_in_hazards_are_evaluated_to_files(data, tmp_path, monkeypatch):
    earthquake = geoai.Catalog.builtin()["earthquake"]
    pga = data / "PGA_250y.tif"
    geoai.write(
        earthquake.evaluate(pga=pga),
        tmp_path / "evaluated.tif",
        description=earthquake.description,
    )
    # The input, of 313 MB, is read a tile at a time
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "40MB")
    earthquake.evaluate_to(tmp_path / "streamed.tif", pga=pga)
    assert same(tmp_path / "streamed.tif", tmp_path / "evaluated.tif")
