"""Regression tests (P48 validation): studies with missing or zero variance.

Requirement (metafor rma(method="EE") behaviour, the R comparator):
- a study with a missing effect or a missing variance is omitted from the pool, it does not dominate it
  and does not turn the pooled value into NaN;
- a study with variance <= 0 has infinite weight, so the inverse-variance pooled value is undefined (NaN),
  which the classifier then counts as a failure;
- a study with infinite variance gets weight 0.
"""

from __future__ import annotations

import math

import numpy as np

from repro_floor_atlas.precision_floor import _pool_fixed_effect


def _ref(yi, vi):
    w = 1.0 / np.asarray(vi)
    return float(np.sum(w * np.asarray(yi)) / np.sum(w))


def test_missing_variance_study_is_omitted_not_dominant():
    yi = np.array([0.10, 0.20, 1.30])
    vi = np.array([0.04, 0.02, np.nan])
    got = _pool_fixed_effect(yi, vi)
    assert abs(got - _ref(yi[:2], vi[:2])) < 1e-12
    assert abs(got - 1.30) > 0.5  # the old behaviour returned the missing-variance study's own effect


def test_missing_effect_study_is_omitted_not_nan():
    yi = np.array([0.10, np.nan, 0.30])
    vi = np.array([0.04, 0.02, 0.05])
    got = _pool_fixed_effect(yi, vi)
    assert math.isfinite(got)
    assert abs(got - _ref(yi[[0, 2]], vi[[0, 2]])) < 1e-12


def test_zero_variance_makes_pool_undefined():
    yi = np.array([0.10, 0.20])
    vi = np.array([0.0, 0.02])
    assert math.isnan(_pool_fixed_effect(yi, vi))


def test_infinite_variance_gets_zero_weight():
    yi = np.array([0.10, 0.20, 5.0])
    vi = np.array([0.04, 0.02, np.inf])
    assert abs(_pool_fixed_effect(yi, vi) - _ref(yi[:2], vi[:2])) < 1e-12


def test_no_valid_study_is_undefined():
    assert math.isnan(_pool_fixed_effect(np.array([np.nan]), np.array([0.1])))
