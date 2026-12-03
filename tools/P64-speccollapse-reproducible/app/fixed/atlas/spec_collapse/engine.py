"""Per-specification meta-analysis engine.

Implements the tau^2 estimators and CI methods that MultiverseMA enumerates,
then a small Cartesian spec grid over (estimator x CI method x outlier handling).
Each spec returns one pooled estimate, its variance, and a 2-sided CI.

Statistical conventions (cross-checked against advanced-stats.md):
  - Pool on the log scale; back-transform is the caller's concern.
  - HKSJ q-floor: when Q < k-1 the raw HKSJ scale q narrows the CI below DL;
    we floor q at 1.0 (== max(1, Q/(k-1))) and use t_{k-1}, never z.
  - REML via the standard Viechtbauer fixed-point iteration, tau^2 clamped >= 0.
  - PM (Paule-Mandel) by bracketed root-find of the generalised-Q estimating eqn.
"""

from __future__ import annotations

import math
from itertools import product

from scipy import optimize, stats

# --------------------------------------------------------------------------
# tau^2 estimators
# --------------------------------------------------------------------------


def _fe_mean(yi, vi):
    w = [1.0 / v for v in vi]
    sw = sum(w)
    return sum(wi * y for wi, y in zip(w, yi)) / sw, w, sw


def tau2_dl(yi, vi):
    """DerSimonian-Laird. Closed form."""
    k = len(yi)
    if k < 2:
        return 0.0
    ybar, w, sw = _fe_mean(yi, vi)
    Q = sum(wi * (y - ybar) ** 2 for wi, y in zip(w, yi))
    sw2 = sum(wi * wi for wi in w)
    C = sw - sw2 / sw
    if C <= 0:
        return 0.0
    return max(0.0, (Q - (k - 1)) / C)


def _generalised_q(tau2, yi, vi):
    """Sum w_i (y_i - ybar)^2 with w_i = 1/(v_i + tau2). Used by PM."""
    w = [1.0 / (v + tau2) for v in vi]
    sw = sum(w)
    ybar = sum(wi * y for wi, y in zip(w, yi)) / sw
    return sum(wi * (y - ybar) ** 2 for wi, y in zip(w, yi))


def tau2_pm(yi, vi):
    """Paule-Mandel: solve generalised Q(tau2) = k - 1."""
    k = len(yi)
    if k < 2:
        return 0.0
    target = k - 1
    if _generalised_q(0.0, yi, vi) <= target:
        return 0.0
    f = lambda t: _generalised_q(t, yi, vi) - target
    hi = max(vi) * 10 + 1.0
    # expand bracket until sign change (f is monotone decreasing in tau2)
    for _ in range(60):
        if f(hi) < 0:
            break
        hi *= 2
    try:
        return float(optimize.brentq(f, 0.0, hi, xtol=1e-10, maxiter=200))
    except ValueError:
        return tau2_dl(yi, vi)


def tau2_reml(yi, vi, tol=1e-9, max_iter=200):
    """REML via Viechtbauer fixed-point iteration, seeded from DL."""
    k = len(yi)
    if k < 2:
        return 0.0
    tau2 = tau2_dl(yi, vi)
    for _ in range(max_iter):
        w = [1.0 / (v + tau2) for v in vi]
        sw = sum(w)
        ybar = sum(wi * y for wi, y in zip(w, yi)) / sw
        sw2 = sum(wi * wi for wi in w)
        num = sum(wi * wi * ((y - ybar) ** 2 + 1.0 / sw - v)
                  for wi, y, v in zip(w, yi, vi))
        new = num / sw2
        new = max(0.0, new)
        if abs(new - tau2) < tol:
            tau2 = new
            break
        tau2 = new
    return tau2


TAU2_ESTIMATORS = {"DL": tau2_dl, "REML": tau2_reml, "PM": tau2_pm}
_EST_NAME = {f: n for n, f in TAU2_ESTIMATORS.items()}

# --------------------------------------------------------------------------
# pooling + CI
# --------------------------------------------------------------------------


def re_pool(yi, vi, tau2):
    """Random-effects pooled estimate and its inverse-variance (Wald) variance."""
    w = [1.0 / (v + tau2) for v in vi]
    sw = sum(w)
    theta = sum(wi * y for wi, y in zip(w, yi)) / sw
    var_wald = 1.0 / sw
    return theta, var_wald, w, sw


def ci_wald(theta, var_wald, cl=0.95):
    z = stats.norm.ppf(0.5 + cl / 2)
    half = z * math.sqrt(var_wald)
    return theta - half, theta + half, var_wald


def ci_hksj(yi, vi, theta, tau2, cl=0.95):
    """Hartung-Knapp-Sidik-Jonkman with the q>=1 floor and t_{k-1}.

    HKSJ is undefined for k<2 (no between-study df); fall back to Wald there.
    """
    k = len(yi)
    if k < 2:
        var_wald = 1.0 / sum(1.0 / (v + tau2) for v in vi)
        return ci_wald(theta, var_wald, cl)
    w = [1.0 / (v + tau2) for v in vi]
    sw = sum(w)
    q = sum(wi * (y - theta) ** 2 for wi, y in zip(w, yi)) / (k - 1)
    q = max(1.0, q)  # floor: never narrower than DL/Wald  (advanced-stats.md)
    var_hksj = q / sw
    tcrit = stats.t.ppf(0.5 + cl / 2, k - 1)
    half = tcrit * math.sqrt(var_hksj)
    return theta - half, theta + half, var_hksj


CI_METHODS = ("Wald", "HKSJ")

# --------------------------------------------------------------------------
# outlier-handling dimension
# --------------------------------------------------------------------------


def _outlier_variants(yi, vi):
    """Yield (label, yi, vi) for: keep all, drop most extreme, drop 2 extreme.

    'Extreme' = largest standardised deviation from the FE mean. Mirrors the
    leave-k-out outlier dimension MultiverseMA exposes.
    """
    yield "keep_all", list(yi), list(vi)
    k = len(yi)
    if k <= 3:
        return
    ybar, _, _ = _fe_mean(yi, vi)
    order = sorted(range(k), key=lambda i: abs(yi[i] - ybar) / math.sqrt(vi[i]),
                   reverse=True)
    drop1 = set(order[:1])
    yield ("drop_1_extreme",
           [yi[i] for i in range(k) if i not in drop1],
           [vi[i] for i in range(k) if i not in drop1])
    if k > 4:
        drop2 = set(order[:2])
        yield ("drop_2_extreme",
               [yi[i] for i in range(k) if i not in drop2],
               [vi[i] for i in range(k) if i not in drop2])


# --------------------------------------------------------------------------
# publication-bias dimension: Duval-Tweedie trim-and-fill (L0)
# --------------------------------------------------------------------------


def _reg_fit(y, x, v, t2):
    w = [1.0 / (vi + t2) for vi in v]
    S0 = sum(w); S1 = sum(wi * xi for wi, xi in zip(w, x)); S2 = sum(wi * xi * xi for wi, xi in zip(w, x))
    Sy = sum(wi * yi for wi, yi in zip(w, y)); Sxy = sum(wi * xi * yi for wi, xi, yi in zip(w, x, y))
    T0 = sum(wi * wi for wi in w); T1 = sum(wi * wi * xi for wi, xi in zip(w, x))
    T2 = sum(wi * wi * xi * xi for wi, xi in zip(w, x))
    D = S0 * S2 - S1 * S1
    if not D > 1e-12 * S0 * S2:
        return None
    b1 = (S0 * Sxy - S1 * Sy) / D
    b0 = (Sy - b1 * S1) / S0
    e = [yi - b0 - b1 * xi for yi, xi in zip(y, x)]
    Q = sum(wi * ei * ei for wi, ei in zip(w, e))
    Q2 = sum(wi * wi * ei * ei for wi, ei in zip(w, e))
    return dict(b1=b1, Q=Q, Q2=Q2, w=w, S0=S0, S1=S1, S2=S2, D=D, trP=S0 - (S2 * T0 - 2 * S1 * T1 + S0 * T2) / D)


def _reg_trpp(f, x):
    s = 0.0
    for i, xi in enumerate(x):
        for j, xj in enumerate(x):
            h = (f["S2"] - f["S1"] * (xi + xj) + f["S0"] * xi * xj) / f["D"]
            p = (f["w"][i] if i == j else 0.0) - f["w"][i] * f["w"][j] * h
            s += p * p
    return s


def _reg_slope(y, v, est_name):
    """Slope of the regression of y on sqrt(v) with tau^2 from the same estimator: metafor::trimfill's side rule."""
    df = len(y) - 2
    x = [math.sqrt(vi) for vi in v]
    f = _reg_fit(y, x, v, 0.0)
    if f is None:
        return 0.0
    t2 = 0.0
    if est_name == "DL":
        t2 = max(0.0, (f["Q"] - df) / f["trP"]) if df > 0 else 0.0
    elif est_name == "PM":
        if f["Q"] > df:
            lo, hi = 0.0, 1.0
            for _ in range(200):
                if _reg_fit(y, x, v, hi)["Q"] <= df:
                    break
                hi *= 2
            for _ in range(200):
                m = (lo + hi) / 2
                if _reg_fit(y, x, v, m)["Q"] > df:
                    lo = m
                else:
                    hi = m
            t2 = (lo + hi) / 2
    else:
        t2 = max(0.0, (f["Q"] - df) / f["trP"]) if df > 0 else 0.0
        for _ in range(1000):
            c = _reg_fit(y, x, v, t2)
            nw = max(0.0, t2 + (c["Q2"] - c["trP"]) / _reg_trpp(c, x))
            if abs(nw - t2) < 1e-11:
                t2 = nw
                break
            t2 = nw
    return _reg_fit(y, x, v, t2)["b1"]


def trim_and_fill(y, v, est):
    """Return (y_filled, v_filled) after Duval-Tweedie L0 trim-and-fill, as metafor::trimfill.rma.uni.

    Side: sign of the regression of y on sqrt(v) with the same tau^2 estimator (slope < 0 -> right).
    Iterate on z = s*y sorted ascending: pool the k - k0 smallest (the trimmed set) -> beta; signed ranks of z - beta;
    k0 = max(0, round((4*Sr - k(k+1)) / (2k-1))). Imputed values reflect the k0 largest about beta.
    """
    k = len(y)
    if k < 3:
        return list(y), list(v)
    y = [float(a) for a in y]
    v = [float(a) for a in v]
    side = "right" if _reg_slope(y, v, _EST_NAME[est]) < 0 else "left"
    s = 1.0 if side == "left" else -1.0
    order = sorted(range(k), key=lambda i: s * y[i])
    z = [s * y[i] for i in order]
    vz = [v[i] for i in order]
    k0, sav, beta, iters = 0, -1, 0.0, 0
    while k0 != sav and k0 < k and iters < 100:
        sav = k0
        iters += 1
        zt, vt = z[:k - k0], vz[:k - k0]
        beta = re_pool(zt, vt, est(zt, vt))[0]
        ranks = sorted(range(k), key=lambda i: abs(z[i] - beta))
        rank = [0] * k
        for r, i in enumerate(ranks):
            rank[i] = r + 1
        Sr = sum(rank[i] for i in range(k) if z[i] - beta > 0)
        k0 = max(0, int(math.floor((4 * Sr - k * (k + 1)) / (2 * k - 1) + 0.5)))
    k0 = min(k0, k - 1)
    yf, vf = list(y), list(v)
    for t in range(k - k0, k):
        yf.append(s * (2 * beta - z[t]))
        vf.append(vz[t])
    return yf, vf


def _re_loglik(y, v, theta, tau2):
    """ML log-likelihood of the random-effects model (for AIC weighting)."""
    return -0.5 * sum(math.log(2 * math.pi * (vi + tau2)) + (yi - theta) ** 2 / (vi + tau2)
                      for yi, vi in zip(y, v))


# --------------------------------------------------------------------------
# spec enumeration
# --------------------------------------------------------------------------


class Spec(dict):
    """One specification result. Keys: spec_id, estimator, ci_method, outlier,
    pub_bias, theta, var, ci_low, ci_high, tau2, k, loglik, significant."""


PUB_BIAS = ("raw", "trim_fill")


def enumerate_specs(yi, vi, cl=0.95, pub_bias=True):
    """Cartesian product: outlier x estimator x publication-bias x CI method.

    With pub_bias=True the grid is 3 x 3 x 2 x 2 = up to 36 specs (trim-and-fill
    variants are skipped where the subset has k<3). Returns a list of Spec;
    `significant` = CI excludes 0.
    """
    specs = []
    sid = 0
    pb_opts = PUB_BIAS if pub_bias else ("raw",)
    for olabel, y, v in _outlier_variants(yi, vi):
        for est_name, est in TAU2_ESTIMATORS.items():
            for pb in pb_opts:
                if pb == "trim_fill":
                    if len(y) < 3:
                        continue
                    yy, vv = trim_and_fill(y, v, est)
                else:
                    yy, vv = y, v
                tau2 = est(yy, vv)
                theta, var_wald, _, _ = re_pool(yy, vv, tau2)
                ll = _re_loglik(yy, vv, theta, tau2)
                for cim in CI_METHODS:
                    if cim == "Wald":
                        lo, hi, var = ci_wald(theta, var_wald, cl)
                    else:
                        lo, hi, var = ci_hksj(yy, vv, theta, tau2, cl)
                    sid += 1
                    specs.append(Spec(
                        spec_id=sid, estimator=est_name, ci_method=cim,
                        outlier=olabel, pub_bias=pb, theta=theta, var=var,
                        ci_low=lo, ci_high=hi, tau2=tau2, k=len(yy), loglik=ll,
                        significant=(lo > 0 or hi < 0),
                    ))
    return specs
