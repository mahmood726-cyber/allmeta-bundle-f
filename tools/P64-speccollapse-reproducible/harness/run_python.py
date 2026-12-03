"""python -P harness/run_python.py <original|fixed> [--mc]
Runs the ATLAS Python engine (app/<variant>/atlas/spec_collapse/engine.py + aggregators.py) on the same items as
run_app.cjs. No statistics are computed here."""
import importlib.util, json, math, os, sys

variant = sys.argv[1]
assert variant in ("original", "fixed")
do_mc = "--mc" in sys.argv
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PKG = os.path.join(ROOT, "app", variant, "atlas", "spec_collapse")


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(PKG, name + ".py"))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m


engine, agg = load("engine"), load("aggregators")
rd = lambda f: json.load(open(os.path.join(ROOT, f), encoding="utf-8"))


def wr(f, x):
    p = os.path.join(ROOT, f); os.makedirs(os.path.dirname(p), exist_ok=True)
    json.dump(x, open(p, "w", encoding="utf-8"))


def run(yi, vi):
    specs = engine.enumerate_specs(yi, vi)
    n, w, c = agg.naive_ivre_pool(specs), agg.weighted_likelihood(specs), agg.naive_concordance(specs)
    return {
        "specs": [{"theta": s["theta"], "v": s["var"], "lo": s["ci_low"], "hi": s["ci_high"], "k": s["k"],
                   "label": "|".join([s["outlier"], s["estimator"], s["pub_bias"], s["ci_method"]])} for s in specs],
        "n": len(specs), "pct": c["pct_significant"],
        "naive": {"theta": n["theta"], "lo": n["ci_low"], "hi": n["ci_high"], "verdict": n["verdict"]},
        "wl": {"theta": w["theta"], "lo": w["ci_low"], "hi": w["ci_high"], "verdict": w["verdict"]},
    }


corpus, mcb = rd("corpus/corpus.json"), rd("corpus/mc_b.json")
items = [(d["id"], d["yi"], d["vi"]) for d in corpus]
for s in mcb:
    for r in range(20):
        items.append(("MCB%d_r%02d" % (s["scenario"], r + 1), s["reps"][r]["yi"], s["reps"][r]["vi"]))
cap = {i: run(y, v) for i, y, v in items}
wr("captured/python_%s.json" % variant, {"variant": variant, "items": cap})
print("captured %d items for python (%s)" % (len(items), variant))

if do_mc:
    cov = lambda lo, hi, mu: 1 if lo <= mu <= hi else 0
    A = rd("corpus/mc_a.json")

    def fe(y, idx):
        sw = sum(1 / A["vi"][i] for i in idx); th = sum(y[i] / A["vi"][i] for i in idx) / sw
        return {"theta": th, "var": 1 / sw, "k": len(idx)}

    res_a = {}
    for design in ("A1", "A2"):
        cn = cw = 0
        for y in A["y"]:
            specs = [fe(y, A["subsets"][0])] * 36 if design == "A1" else [fe(y, s) for s in A["subsets"]]
            n, w = agg.naive_ivre_pool(specs), agg.weighted_likelihood(specs)
            cn += cov(n["ci_low"], n["ci_high"], 0); cw += cov(w["ci_low"], w["ci_high"], 0)
        res_a[design] = {"R": len(A["y"]), "naive_covered": cn, "wl_covered": cw}
    res_b = []
    for s in mcb:
        q = dict(naive=0, wl=0, single=0, concord_robust=0, wn=0.0, ww=0.0, ws=0.0)
        for r in s["reps"]:
            o = run(r["yi"], r["vi"])
            sg = next(z for z in o["specs"] if z["label"] == "keep_all|REML|raw|HKSJ")
            q["naive"] += cov(o["naive"]["lo"], o["naive"]["hi"], s["mu"]); q["wl"] += cov(o["wl"]["lo"], o["wl"]["hi"], s["mu"])
            q["single"] += cov(sg["lo"], sg["hi"], s["mu"]); q["concord_robust"] += 1 if o["pct"] >= 95 else 0
            q["wn"] += o["naive"]["hi"] - o["naive"]["lo"]; q["ww"] += o["wl"]["hi"] - o["wl"]["lo"]; q["ws"] += sg["hi"] - sg["lo"]
        R = len(s["reps"])
        res_b.append({"scenario": s["scenario"], "k": s["k"], "tau2": s["tau2"], "R": R, "naive_covered": q["naive"],
                      "wl_covered": q["wl"], "single_covered": q["single"], "concord_robust": q["concord_robust"],
                      "mean_width_naive": q["wn"] / R, "mean_width_wl": q["ww"] / R, "mean_width_single": q["ws"] / R})
        print("scenario", s["scenario"], "done", flush=True)
    wr("results/mc_python_%s.json" % variant, {"variant": variant, "mc_a": res_a, "mc_b": res_b})
    print("MC written")
