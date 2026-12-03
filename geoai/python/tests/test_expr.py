# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Expressions computed at every pixel, as in tests/pixelwise.rs."""

import math

import pytest
from conftest import row, values

import geoai
from geoai import GeoaiError, cond, if_, maximum, minimum, missing, pixelwise

NAN = math.nan


def test_arithmetic_and_comparisons():
    a, b = row([1, 5]), row([2, 3])
    assert values(pixelwise(if_(a < b, a + b + 1, maximum(a, b)))) == [4, 5]


def test_operators_apply_from_left_to_right():
    a = row([1, 9, 4, 8])
    layer = pixelwise(
        cond(
            ((a == 1) | (a >= 9), 10 - a - 2),
            (a <= 4, 64 / a / 2),
            else_=minimum(a, 6, 7),
        )
    )
    assert values(layer) == [7, -1, 8, 6]


def test_reflected_and_unary_operators():
    a = row([2, 4])
    assert values(pixelwise(1 - a)) == [-1, -3]
    assert values(pixelwise(8 / a * 2)) == [8, 4]
    assert values(pixelwise(-a + +a * 3)) == [4, 8]
    assert values(pixelwise(if_((a != 2) & ~(a < 0), 1, 0))) == [0, 1]


def test_cond_takes_the_first_clause_that_holds():
    a = row([0.5, 1.5, 2.5])
    assert values(pixelwise(cond((a < 1, 10), (a < 2, 20), else_=30))) == [10, 20, 30]


def test_missing_operands_make_the_result_missing():
    a, b = row([1, NAN]), row([2, 3])
    assert values(pixelwise(a + b), nodata=-1) == [3, -1]


def test_results_that_are_not_finite_are_missing():
    assert values(pixelwise(1 / row([0, 2])), nodata=-1) == [-1, 0.5]


def test_and_stops_at_a_false_guard():
    a = row([NAN, 1, -1])
    assert values(pixelwise(if_(~missing(a) & (a > 0), 1, 0))) == [0, 1, 0]


def test_none_and_numbers_stand_for_layers():
    a = row([1, 2])
    assert values(pixelwise(if_(missing(None), a + 10, 0))) == [11, 12]
    assert values(pixelwise(row([3, 4])), nodata=0) == [3, 4]


def test_pixelwise_layers_feed_one_another():
    a = row([1, 2])
    doubled = pixelwise(a * 2)
    assert values(pixelwise(a + doubled)) == [3, 6]


def test_each_layer_is_bound_once():
    a, b = row([1]), row([2])
    assert repr(a * a + b - a) == "<Expr (- (+ (* _0 _0) _1) _0)>"
    assert repr((a < 1) & (b < 2) & missing(None)) == (
        "<Cond (and (< _0 1) (< _1 2) (missing? _2))>"
    )


def test_layers_take_the_grid_of_their_first_input():
    grid = geoai.Grid(2, 1, origin=(5, 5))
    a = geoai.Raster.from_numpy(row([1, 2]).to_numpy(), grid)
    layer = pixelwise(geoai.constant(1) + a)
    assert layer.grid == grid
    assert pixelwise(geoai.constant(1)).grid is None


def test_long_chains_are_flat():
    a = row([1])
    total = a
    for _ in range(50_000):
        total = total + 1
    assert values(pixelwise(total)) == [50_001]


def test_deep_nesting_is_an_error():
    a = row([1])
    total = a
    for _ in range(50_000):
        total = 1 + total
    with pytest.raises(GeoaiError, match="nests more than 1000 levels deep"):
        pixelwise(total)
    assert values(pixelwise(sum([1] * 999, a))) == [1000]


def test_conditions_have_no_single_truth_value():
    a = row([1])
    with pytest.raises(TypeError, match="truth value at each pixel"):
        _ = a < 1 and a > 0
    with pytest.raises(TypeError, match="truth value at each pixel"):
        _ = 0 < a < 2
    with pytest.raises(TypeError, match="truth value at each pixel"):
        if a < 1:
            pass


def test_invalid_operands_are_rejected():
    a = row([1])
    with pytest.raises(TypeError):
        _ = a + "text"
    with pytest.raises(TypeError, match="choose a value by a condition"):
        pixelwise(a < 1)
    with pytest.raises(TypeError):
        if_(a + 1, 1, 0)
    with pytest.raises(TypeError, match="expected a clause"):
        cond((a, 1), else_=0)
    with pytest.raises(GeoaiError, match="expected a finite number, found \\+inf.0"):
        pixelwise(a + math.inf)
    with pytest.raises(GeoaiError, match="`min` expects at least two operands"):
        pixelwise(minimum(a))


def test_numpy_values_defer_to_expressions():
    import numpy as np

    a = row([1, 2])
    assert values(pixelwise(np.float32(2) * a)) == [2, 4]
    with pytest.raises(TypeError):
        _ = np.array([1.0]) + a


def test_source_text_is_read_as_scheme():
    a = row([1, 5])
    layer = pixelwise(
        {"a": a, "offset": 10, "nothing": None},
        "(if (missing? nothing) (+ a offset) 0) ; a comment",
    )
    assert values(layer) == [11, 15]


def test_invalid_sources_are_rejected():
    a = row([1])
    with pytest.raises(GeoaiError, match="unbound name `b`"):
        pixelwise({"a": a}, "b")
    with pytest.raises(
        GeoaiError, match="cannot read the pixelwise expression: .*not closed"
    ):
        pixelwise({"a": a}, "(+ a 1")
    with pytest.raises(GeoaiError, match="cannot bind `cap`: expected a finite number"):
        pixelwise({"a": a, "cap": math.inf}, "a")
    with pytest.raises(TypeError, match="pass it to pixelwise first"):
        pixelwise({"a": a + 1}, "a")
