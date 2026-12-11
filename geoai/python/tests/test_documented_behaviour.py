# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Behaviour that the guides document, including limitations and bugs.

When one of these tests fails, the behaviour has changed, perhaps because a
bug was fixed: update the guide section that the test names, and then the
test.
"""

import re
import threading

import numpy as np
import pytest
from conftest import row, values

import geoai
from geoai import Crs, GeoaiError, Grid, Raster, cond, if_, missing, pixelwise


def raises(guide, pattern, function, *arguments, **keywords):
    """Check that ``function`` raises an error matching ``pattern``, as
    ``guide`` documents."""
    try:
        function(*arguments, **keywords)
    except GeoaiError as error:
        assert re.search(pattern, str(error)), (
            f"the error changed; update {guide}: {error}"
        )
    else:
        pytest.fail(f"no longer an error; update {guide}")


def write_tiff(path, array, **profile):
    """Write ``array`` with rasterio, skipping the test without it."""
    rasterio = pytest.importorskip("rasterio")
    from rasterio.transform import from_origin

    bands = array if array.ndim == 3 else array[np.newaxis]
    settings = {
        "driver": "GTiff",
        "width": bands.shape[2],
        "height": bands.shape[1],
        "count": bands.shape[0],
        "dtype": bands.dtype,
        "crs": "EPSG:4326",
        "transform": from_origin(120, 15, 0.01, 0.01),
        **profile,
    }
    with rasterio.open(path, "w", **settings) as file:
        file.write(bands)
    return path


def test_u8_drops_fractions_and_rejects_values_out_of_range():
    guide = "the expressions guide, Output types"
    assert values(row([1.9, -0.4, 255]), dtype="u8") == [1, 0, 255], guide
    raises(guide, "does not fit in u8", values, row([256]), dtype="u8")


def test_a_value_too_large_for_f32_is_an_error():
    guide = "the expressions guide, Numbers and precision"
    raises(guide, "does not fit in f32", values, pixelwise(row([3e38]) * 10))


def test_a_value_equal_to_nodata_reads_back_as_missing(tmp_path):
    path = tmp_path / "result.tif"
    geoai.write(row([5, 7]).compute(nodata=7), path)
    assert values(geoai.read(path), nodata=-1) == [5, -1], (
        "update the expressions guide, Output types"
    )


def test_missing_conditions_give_missing_results():
    guide = "the expressions guide, Missing values, rule 4"
    x = row([np.nan, 1])
    assert values(pixelwise(cond((x < 5, 1), else_=2)), nodata=-1) == [-1, 1], guide
    assert values(pixelwise(if_(x < 5, 1, 2)), nodata=-1) == [-1, 1], guide


def test_and_and_or_are_decided_from_left_to_right():
    guide = "the table of the expressions guide, Missing values, rule 5"
    a = row([np.nan]) > 0
    false, true = row([1]) > 5, row([1]) < 5

    def truth(condition):
        return values(pixelwise(if_(condition, 1, 0)), nodata=-1)[0]

    assert [truth(a & false), truth(false & a)] == [-1, 0], guide
    assert [truth(a | false), truth(false | a)] == [-1, -1], guide
    assert [truth(a & true), truth(true & a)] == [-1, -1], guide
    assert [truth(a | true), truth(true | a)] == [-1, 1], guide
    assert [truth(missing(row([np.nan]))), truth(missing(row([1])))] == [1, 0], guide


def test_from_numpy_ignores_the_mask_of_a_masked_array():
    array = np.ma.array([[1, 2]], mask=[[False, True]], dtype="float32")
    raster = Raster.from_numpy(array, Grid(2, 1))
    assert values(raster) == [1, 2], "update the interop guide, numpy"


def test_pixelwise_layers_have_no_crs_so_hazards_do_not_check_them():
    guide = "the hazards guide, Running a hazard, and the grids guide, CRSs"
    earthquake = geoai.Catalog.load()["earthquake"]
    wgs84 = Grid(3, 1, origin=(120, 15), pixel_size=(0.1, 0.1), crs=Crs.WGS84)
    utm = Grid(3, 1, origin=(5e5, 1.6e6), pixel_size=(10, 10), crs=Crs.projected(32651))
    pga = Raster.from_numpy(np.array([[100, 200, 400]], "float32"), utm)
    raises(guide, "reprojection", earthquake.evaluate, wgs84, pga=pga)
    assert pixelwise(pga * 1).crs is None, guide
    earthquake.evaluate(wgs84, pga=pixelwise(pga * 1))


def test_an_optional_input_is_left_out_not_none():
    earthquake = geoai.Catalog.load()["earthquake"]
    pga = row([100, 200, 400])
    assert earthquake.evaluate(pga=pga).to_numpy().tolist() == [[3, 4, 5]]
    guide = "the hazards guide, Running a hazard"
    raises(guide, "found None", earthquake.evaluate, pga=pga, land=None)


def test_a_hazard_works_only_in_the_thread_that_loaded_it():
    earthquake = geoai.Catalog.load()["earthquake"]
    errors = []

    def evaluate():
        try:
            earthquake.evaluate(pga=row([100]))
        except GeoaiError as error:
            errors.append(str(error))

    thread = threading.Thread(target=evaluate)
    thread.start()
    thread.join()
    assert errors and "thread" in errors[0], (
        "update the hazards guide, Running a hazard, and the troubleshooting "
        "guide, Hazards"
    )


def test_zstd_is_read_and_lerc_is_not(tmp_path):
    guide = "the inputs guide, What geoai reads, and the troubleshooting guide"
    values = np.arange(16, dtype="float32").reshape(4, 4)
    path = write_tiff(tmp_path / "zstd.tif", values, compress="zstd")
    assert geoai.read(path).compute().to_numpy().tolist() == values.tolist(), guide
    path = write_tiff(tmp_path / "lerc.tif", values, compress="lerc")
    raises(guide, r"Unknown\(34887\) is unsupported", geoai.read, path)


def test_tiled_lzw_with_partial_tiles_can_fail(tmp_path):
    array = np.full((1000, 1000), 3, "uint8")
    tiles = {"tiled": True, "blockxsize": 256, "blockysize": 256}
    path = write_tiff(tmp_path / "tiled.tif", array, compress="lzw", **tiles)
    guide = "the inputs guide, What geoai reads, and the troubleshooting guide"
    raises(guide, "lzw end code", geoai.read, path)
    path = write_tiff(tmp_path / "strips.tif", array, compress="lzw")
    assert values(geoai.read(path), dtype="u8")[:3] == [3, 3, 3], guide


def test_scale_and_offset_are_ignored(tmp_path):
    path = write_tiff(tmp_path / "scaled.tif", np.array([[5000]], "uint16"))
    with pytest.importorskip("rasterio").open(path, "r+") as file:
        file.scales, file.offsets = (0.0001,), (1.0,)
    assert values(geoai.read(path)) == [5000], (
        "update the inputs guide, Units and scale factors"
    )


def test_a_crs_without_an_epsg_code_reads_as_unknown(tmp_path):
    crs = "+proj=aea +lat_1=10 +lat_2=20 +lon_0=100 +datum=WGS84"
    path = write_tiff(tmp_path / "custom.tif", np.ones((2, 2), "float32"), crs=crs)
    assert geoai.read(path).crs is None, "update the inputs guide, CRS"


def test_64_bit_integers_and_several_bands_are_not_read(tmp_path):
    guide = "the inputs guide, What geoai reads, and the troubleshooting guide"
    path = write_tiff(tmp_path / "int64.tif", np.ones((2, 2), "int64"))
    raises(guide, "64-bit integer", geoai.read, path)
    path = write_tiff(tmp_path / "rgb.tif", np.ones((3, 2, 2), "uint8"))
    raises(guide, "single grayscale band", geoai.read, path)


def test_write_makes_lzw_strips(tmp_path):
    path = tmp_path / "written.tif"
    geoai.write(Raster.from_numpy(np.ones((5, 5), "float32"), Grid(5, 5)), path)
    with pytest.importorskip("rasterio").open(path) as file:
        layout = (file.compression.name, file.profile.get("tiled", False))
    assert layout == ("lzw", False), (
        "update the interop guide, rasterio: writing other files, and the "
        "reporting guide, Saving"
    )
