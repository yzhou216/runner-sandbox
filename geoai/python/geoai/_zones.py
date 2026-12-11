# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Zones, such as provinces, read from the polygons of GeoJSON."""

import json
import re

from . import _geoai

#: Names that GeoJSON gives to longitude and latitude on WGS 84
_LONLAT = re.compile(r"(EPSG:+4326|CRS:?84)$")
_EPSG = re.compile(r"EPSG:+(\d+)$")


def zones(geojson, crs):
    """Layer of the number of the feature of ``geojson`` whose polygons
    contain each point, from 1 in the order of the features, and missing
    outside every polygon, sampled in ``crs``.

    ``geojson`` is the path of a GeoJSON file, or the object decoded from
    one: a FeatureCollection, a Feature, or a geometry.  Its coordinates are
    longitude and latitude, as GeoJSON requires, and are converted to
    ``crs``, the CRS of the layers the zones are combined with, which
    ``Crs.from_lonlat`` must support.  A file that declares ``crs`` itself,
    as older GeoJSON may, is used as it is.  Polygons and multipolygons are
    zones; a feature without a geometry is a zone of no pixels, so the
    numbers still follow the features.

    A pixel belongs to the zone that contains its center.  The layer
    combines with any other: ``pixelwise(if_(zone == 3, pga, None))`` keeps
    only the third zone, and computing the zones and a layer on the same
    grid gives statistics per zone, as the ``zones`` guide shows::

        provinces = json.load(open("provinces.geojson"))["features"]
        names = [p["properties"]["NAME_ENG1"] for p in provinces]
        zone = geoai.zones("provinces.geojson", pga.crs)
    """
    if not isinstance(geojson, dict):
        with open(geojson, encoding="utf-8") as file:
            geojson = json.load(file)
    if crs is None:
        raise ValueError("pass the CRS of the layers the zones are combined with")
    return _geoai._zones(_features(geojson), crs, _lonlat(geojson, crs))


def _features(geojson):
    """Rings of each feature of ``geojson``."""
    kind = geojson.get("type")
    if kind == "FeatureCollection":
        return [_rings(feature.get("geometry")) for feature in geojson["features"]]
    if kind == "Feature":
        return [_rings(geojson.get("geometry"))]
    return [_rings(geojson)]


def _rings(geometry):
    """Rings of a Polygon or MultiPolygon, outer boundaries and holes
    alike."""
    if geometry is None:
        return []
    kind, coordinates = geometry.get("type"), geometry.get("coordinates")
    if kind == "Polygon":
        polygons = [coordinates]
    elif kind == "MultiPolygon":
        polygons = coordinates
    elif kind == "GeometryCollection":
        return [ring for part in geometry["geometries"] for ring in _rings(part)]
    else:
        raise ValueError(f"a {kind} is not a zone: only polygons are")
    return [[(point[0], point[1]) for point in ring] for polygon in polygons for ring in polygon]


def _lonlat(geojson, crs):
    """Whether the coordinates of ``geojson`` are longitude and latitude,
    rather than already in ``crs``."""
    name = ((geojson.get("crs") or {}).get("properties") or {}).get("name", "")
    if not name or _LONLAT.search(name):
        return True
    code = _EPSG.search(name)
    if code and int(code.group(1)) == crs.code:
        return False
    raise ValueError(
        f"the GeoJSON declares its coordinates in {name}, which geoai cannot"
        f" convert to {crs}"
    )
