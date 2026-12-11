# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Places: longitude and latitude converted to a layer's CRS, and zones read
from GeoJSON polygons."""

import json

import numpy as np
import pytest

import geoai
from geoai import Crs, GeoaiError, Grid, if_, pixelwise

UTM47 = Crs.projected(32647)


def test_lonlat_converts_to_utm_and_back():
    # From PROJ 9.8.1, through pyproj
    x, y = UTM47.from_lonlat(99.8325, 19.9105)
    assert (x, y) == pytest.approx((587_135.335, 2_201_792.878), abs=0.01)
    assert UTM47.to_lonlat(x, y) == pytest.approx((99.8325, 19.9105), abs=1e-8)
    assert Crs.WGS84.from_lonlat(99.8, 19.9) == (99.8, 19.9)


def test_other_crs_are_refused():
    with pytest.raises(GeoaiError, match="EPSG:3857"):
        Crs.projected(3857).from_lonlat(0.0, 0.0)


def square(west, south, side):
    return [[west, south], [west + side, south], [west + side, south + side],
            [west, south + side], [west, south]]


def collection(*geometries):
    return {
        "type": "FeatureCollection",
        "features": [{"type": "Feature", "properties": {}, "geometry": g} for g in geometries],
    }


def test_zones_are_numbered_in_feature_order():
    # A square with a hole, nothing, and two separate squares
    holed = {"type": "Polygon", "coordinates": [square(0, 0, 10), square(4, 4, 2)]}
    parts = {"type": "MultiPolygon", "coordinates": [[square(20, 0, 5)], [square(30, 0, 5)]]}
    zone = geoai.zones(collection(holed, None, parts), Crs.WGS84)
    assert zone.crs == Crs.WGS84
    assert zone.sample(1, 1) == 1
    assert zone.sample(5, 5) is None
    assert zone.sample(22, 2) == 3
    assert zone.sample(31, 2) == 3
    assert zone.sample(27, 2) is None


def test_zones_convert_lonlat_to_the_crs(tmp_path):
    path = tmp_path / "zone.geojson"
    path.write_text(json.dumps(collection(
        {"type": "Polygon", "coordinates": [square(99.0, 19.0, 1.0)]})))
    zone = geoai.zones(path, UTM47)
    assert zone.sample(*UTM47.from_lonlat(99.5, 19.5)) == 1
    assert zone.sample(*UTM47.from_lonlat(98.9, 19.5)) is None


def test_zones_in_the_declared_crs_are_used_as_they_are():
    geojson = collection({"type": "Polygon", "coordinates": [square(500_000, 0, 1000)]})
    geojson["crs"] = {"type": "name", "properties": {"name": "urn:ogc:def:crs:EPSG::32647"}}
    assert geoai.zones(geojson, UTM47).sample(500_500, 500) == 1
    with pytest.raises(ValueError, match="cannot convert"):
        geoai.zones(geojson, Crs.projected(32648))


def test_only_polygons_are_zones():
    line = {"type": "LineString", "coordinates": [[0, 0], [1, 1]]}
    with pytest.raises(ValueError, match="LineString"):
        geoai.zones(collection(line), Crs.WGS84)


def test_zones_combine_with_other_layers():
    grid = Grid(10, 10, origin=(0.0, 10.0), crs=Crs.WGS84)
    values = geoai.Raster.from_numpy(np.full((10, 10), 7, np.float32), grid)
    zone = geoai.zones(collection({"type": "Polygon", "coordinates": [square(0, 5, 5)]}), Crs.WGS84)
    kept = pixelwise(if_(zone == 1, values, None)).compute(grid, nodata=-1).to_numpy()
    assert (kept == 7).sum() == 25
    assert (kept[:5, :5] == 7).all(), "rows run from north to south"
