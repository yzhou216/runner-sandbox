# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""The memory budget, which GEOAI_MAX_MEMORY sets."""

import numpy as np
import pytest
from conftest import row

import geoai
from geoai import GeoaiError, Grid, MemoryLimitError

#: Grid whose f32 result needs 40 GB, more than the tests allow
HUGE = Grid(100_000, 100_000)


def test_memory_limit_errors_are_geoai_and_memory_errors():
    assert issubclass(MemoryLimitError, GeoaiError)
    assert issubclass(MemoryLimitError, MemoryError)
    error = MemoryLimitError("too large")
    assert isinstance(error, GeoaiError)
    assert isinstance(error, MemoryError)
    assert isinstance(error, RuntimeError)


def test_results_over_the_budget_raise_before_computing(monkeypatch):
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "1GB")
    with pytest.raises(MemoryLimitError) as raised:
        geoai.constant(1).compute(HUGE)
    assert str(raised.value) == (
        "the result needs 40.0 GB, but geoai may use about 1.0 GB "
        "(GEOAI_MAX_MEMORY=1GB): write the result to a file with geoai.write or "
        "Hazard.evaluate_to instead, or compute a window or a coarser grid"
    )
    with pytest.raises(MemoryLimitError, match=r"needs 10\.0 GB"):
        geoai.constant(1).compute(HUGE, dtype="u8")


def test_results_within_the_budget_compute(monkeypatch):
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "400B")
    stats = geoai.constant(2).compute(Grid(10, 10)).stats()
    assert (stats.count, stats.mean) == (100, 2)
    with pytest.raises(MemoryLimitError, match="needs 404 bytes"):
        geoai.constant(2).compute(Grid(101, 1))


def test_hazards_over_the_budget_raise(monkeypatch):
    @geoai.hazard
    def double(depth):
        return depth * 2

    monkeypatch.setenv("GEOAI_MAX_MEMORY", "1GB")
    with pytest.raises(MemoryLimitError, match="the result needs 40.0 GB"):
        double.evaluate(HUGE, depth=geoai.constant(1))
    earthquake = geoai.Catalog.builtin()["earthquake"]
    with pytest.raises(MemoryLimitError, match="^cannot compute hazard `earthquake`"):
        earthquake.evaluate(HUGE, pga=geoai.constant(100))


def test_numpy_copies_over_the_budget_raise(monkeypatch):
    raster = row([1, 2, 3, 4])
    # The copy, together with the raster
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "32")
    assert raster.to_numpy().tolist() == [[1, 2, 3, 4]]
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "31")
    with pytest.raises(MemoryLimitError) as raised:
        raster.to_numpy()
    assert str(raised.value).startswith(
        "the raster with its numpy copy needs 32 bytes, but geoai may use about "
        "31 bytes (GEOAI_MAX_MEMORY=31)"
    )


def test_arrays_over_the_budget_are_not_copied(monkeypatch):
    array = np.ones((2, 4), np.float32)
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "32")
    assert geoai.Raster.from_numpy(array, Grid(4, 2)).stats().count == 8
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "31")
    with pytest.raises(MemoryLimitError, match="^the raster needs 32 bytes"):
        geoai.Raster.from_numpy(array, Grid(4, 2))


def test_rows_over_the_budget_are_not_written(tmp_path, monkeypatch):
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "100MB")
    # A single row of 600 MB
    with pytest.raises(MemoryLimitError, match="^a row of the result needs 600.0 MB"):
        geoai.write(
            geoai.constant(1),
            tmp_path / "row.tif",
            grid=Grid(150_000_000, 2),
            nodata=-1,
        )
    assert list(tmp_path.iterdir()) == []


def test_invalid_budgets_raise(monkeypatch):
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "lots")
    with pytest.raises(GeoaiError, match='GEOAI_MAX_MEMORY is "lots", not a size'):
        geoai.constant(1).compute(Grid(1, 1))


def test_files_whose_tiles_are_over_the_budget_are_not_read(data, monkeypatch):
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "1kB")
    with pytest.raises(
        MemoryLimitError, match="a tile of the decoded image needs 262.1 kB"
    ):
        geoai.read(data / "PGA_250y.tif")


def test_files_over_the_budget_are_read_as_sampled(data, monkeypatch):
    # The image takes 313 MB, more than an eighth of the budget
    path = data / "PGA_250y.tif"
    whole = geoai.read(path)
    monkeypatch.setenv("GEOAI_MAX_MEMORY", "100MB")
    lazy = geoai.read(path)
    assert lazy.grid == whole.grid
    assert lazy.crs == whole.crs
    grid = whole.grid
    (west, north), (width, height) = grid.origin, grid.pixel_size
    coarse = Grid(
        grid.width // 9,
        grid.height // 9,
        origin=(west + width / 3, north),
        pixel_size=(width * 9, height * 9),
        crs=grid.crs,
    )
    expected = whole.compute(coarse, nodata=-1).to_numpy()
    assert (expected != -1).any()
    assert (expected == -1).any()
    assert np.array_equal(lazy.compute(coarse, nodata=-1).to_numpy(), expected)
    with pytest.raises(MemoryLimitError, match="the result needs 313.0 MB"):
        lazy.compute()
