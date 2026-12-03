# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Hazards from catalogs and from Python functions."""

import threading

import pytest
from conftest import row

import geoai
from geoai import GeoaiError, Input, cond, optional

FLOOD = """
    (define-hazard (flood depth (threshold number))
      (type u8)
      (nodata 255)
      (pixelwise (depth threshold)
        (cond ((> depth ,(* 2 threshold)) 2)
              ((> depth threshold) 1)
              (else 0))))"""


@pytest.fixture
def catalog(tmp_path):
    (tmp_path / "flood.scm").write_text(FLOOD)
    return geoai.Catalog.load([tmp_path], user=False)


def test_catalogs_hold_builtin_and_loaded_hazards(catalog, tmp_path):
    assert list(catalog) == ["earthquake", "flood"]
    assert "flood" in catalog and len(catalog) == 2
    flood = catalog["flood"]
    assert flood.source == str(tmp_path / "flood.scm")
    assert catalog["earthquake"].source == "built-in"
    assert flood.inputs == [Input("depth"), Input("threshold", "number")]
    assert (flood.type, flood.nodata, flood.description) == ("u8", 255, "flood")
    with pytest.raises(KeyError, match="unknown hazard `fire`"):
        catalog["fire"]


def test_scheme_hazards_evaluate(catalog):
    depth = row([0.5, 1.5, 2.5, float("nan")])
    flood = catalog["flood"].evaluate(depth=depth, threshold=1)
    assert flood.to_numpy()[0].tolist() == [0, 1, 2, 255]
    assert flood.grid == depth.grid


def test_inputs_are_checked(catalog):
    flood = catalog["flood"]
    depth = row([1])
    with pytest.raises(GeoaiError, match="requires input `threshold`"):
        flood.evaluate(depth=depth)
    with pytest.raises(GeoaiError, match="has no input `speed`"):
        flood.evaluate(depth=depth, threshold=1, speed=2)
    with pytest.raises(GeoaiError, match="invalid value for input `threshold`"):
        flood.evaluate(depth=depth, threshold="high")
    with pytest.raises(GeoaiError, match="no raster input to take the output grid"):
        geoai.Catalog.builtin()["earthquake"].evaluate(pga=geoai.constant(1))


def test_python_hazards_evaluate():
    @geoai.hazard(type="u8", inputs=["depth", Input("threshold", "number")], nodata=9)
    def flood(depth, threshold):
        assert isinstance(depth, geoai.Layer) and threshold == 1
        return cond((depth > 2 * threshold, 2), (depth > threshold, 1), else_=0)

    assert flood.name == "flood" and flood.source is None
    result = flood.evaluate(depth=row([0.5, 1.5, 2.5, float("nan")]), threshold=1)
    assert result.to_numpy()[0].tolist() == [0, 1, 2, 9]


def test_python_hazards_take_their_inputs_from_the_signature():
    @geoai.hazard
    def total(a, b=None):
        return a if b is None else a + b

    assert total.inputs == [Input("a"), optional("b")]
    assert total.evaluate(a=row([1, 2])).to_numpy().tolist() == [[1, 2]]
    assert total.evaluate(a=row([1, 2]), b=row([3, 4])).to_numpy().tolist() == [[4, 6]]


def test_python_hazards_can_join_a_catalog(catalog):
    @geoai.hazard(name="flood")
    def replacement(depth):
        return depth

    catalog.add(replacement)
    assert catalog["flood"].inputs == [Input("depth")]


def test_python_hazard_errors_keep_the_exception():
    @geoai.hazard
    def broken(a):
        raise ValueError("no luck")

    with pytest.raises(
        GeoaiError, match="cannot compute hazard `broken`: ValueError: no luck"
    ) as raised:
        broken.evaluate(a=row([1]))
    assert isinstance(raised.value.__cause__, ValueError)

    @geoai.hazard
    def wrong(a):
        return 1

    with pytest.raises(GeoaiError, match="expected the body to return a layer"):
        wrong.evaluate(a=row([1]))


def test_python_hazards_are_validated():
    with pytest.raises(
        GeoaiError, match="in hazard `h`: input `a` is declared more than once"
    ):
        geoai.hazard(name="h", inputs=["a", "a"])(lambda a, b: a)
    with pytest.raises(GeoaiError, match="nodata 300 does not fit in u8"):
        geoai.hazard(type="u8", nodata=300)(lambda a: a)


def test_hazards_stay_on_their_thread():
    catalog = geoai.Catalog.builtin()
    errors = []

    def use():
        try:
            _ = catalog["earthquake"].name
        except GeoaiError as error:
            errors.append(error)

    thread = threading.Thread(target=use)
    thread.start()
    thread.join()
    assert "only be used from the thread that created it" in str(errors[0])
    assert catalog["earthquake"].name == "earthquake"
