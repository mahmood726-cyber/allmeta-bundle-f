"""Run the prediction-gap engine (the repository's own Python modules, unchanged) on a Pairwise70 corpus.

python -I harness/run_app.py capture <variant_dir> <corpus_dir> <out.json>
    variant_dir holds src/__init__.py, src/loader.py, src/pipeline.py of one app state. For every .rda file:
    the app's load_review() (kind: load_error / no_primary / k_lt_3 / eligible), and for eligible reviews the app's
    compute_prediction_interval() and classify_discordance() at full precision, plus the extracted yi / sei.
python -I harness/run_app.py main <variant_dir> <corpus_dir> <out_dir>
    Runs the variant's own run_pipeline(pairwise_dir=<corpus>, output_dir=<out_dir>) in a temporary copy of the
    variant; stdout, return code, prediction_gap_results.csv and prediction_gap_summary.json land in out_dir.

The capture JSON contains per-study values derived from Pairwise70 and must stay out of git (work/ is ignored).
"""
import json, math, os, shutil, subprocess, sys, tempfile
sys.dont_write_bytecode = True   # never write __pycache__ into the app snapshots
from pathlib import Path

PINNED = {"python": "3.13.13", "numpy": "2.5.4", "scipy": "1.18.1", "pandas": "3.1.0", "pyreadr": "0.5.9"}
KEYS = ("theta", "se", "tau2", "I2", "ci_lo", "ci_hi", "pi_lo", "pi_hi", "pi_width", "ci_width", "pi_ci_ratio", "p_value")


def check_versions():
    import numpy, scipy, pandas, pyreadr
    got = {"python": "%d.%d.%d" % sys.version_info[:3], "numpy": numpy.__version__, "scipy": scipy.__version__,
           "pandas": pandas.__version__, "pyreadr": pyreadr.__version__}
    bad = {k: (got[k], v) for k, v in PINNED.items() if got[k] != v}
    if bad:
        sys.exit("version check FAILED (got, pinned): %r" % bad)
    return got


def num(x):
    x = float(x)
    if math.isinf(x):
        return "inf" if x > 0 else "-inf"
    if math.isnan(x):
        return "nan"
    return x


def capture(vdir, corpus):
    vdir = Path(vdir).resolve()
    sys.path.insert(0, str(vdir))
    from src import loader as L, pipeline as P   # the variant's own modules
    assert Path(L.__file__).resolve().parent == vdir / "src", L.__file__
    rows = []
    for rda in sorted(Path(corpus).glob("*.rda")):
        row = {"file": rda.name}
        try:
            rv = L.load_review(str(rda))
        except Exception as e:  # the app's load_all_reviews() prints a warning and skips these
            row.update(kind="load_error", error="%s: %s" % (type(e).__name__, e))
            rows.append(row)
            continue
        if rv is None:
            row["kind"] = "no_primary"
        elif rv.k < 3:
            row.update(kind="k_lt_3", k=int(rv.k))
        else:
            r = P.compute_prediction_interval(rv.yi, rv.sei)
            if r is None:
                row.update(kind="no_result", k=int(rv.k))
            else:
                row.update(kind="eligible", review_id=rv.review_id, analysis_name=rv.analysis_name, k=int(r["k"]),
                           scale=rv.scale, yi=[num(v) for v in rv.yi], sei=[num(v) for v in rv.sei],
                           cls=P.classify_discordance(r, rv.scale), **{k: num(r[k]) for k in KEYS})
        rows.append(row)
    return rows


def run_main(vdir, corpus, outdir):
    vdir = Path(vdir).resolve(); outdir = Path(outdir).resolve(); corpus = Path(corpus).resolve()
    outdir.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix="p44main_"))
    try:
        work = tmp / "app"
        shutil.copytree(vdir, work)
        code = ("import sys; sys.path.insert(0, %r); from src.pipeline import run_pipeline; "
                "run_pipeline(pairwise_dir=%r, output_dir=%r)") % (str(work), str(corpus), str(outdir))
        env = {k: v for k, v in os.environ.items() if k != "PAIRWISE70_DATA_DIR"}
        env["PYTHONIOENCODING"] = "utf-8"
        r = subprocess.run([sys.executable, "-I", "-B", "-c", code], cwd=str(work), env=env, capture_output=True, text=True,
                           encoding="utf-8", errors="replace")
        (outdir / "stdout.txt").write_text(r.stdout.replace(str(corpus), "<corpus>"), encoding="utf-8", newline="\n")
        (outdir / "stderr.txt").write_text(r.stderr, encoding="utf-8", newline="\n")
        (outdir / "returncode.txt").write_text(str(r.returncode), encoding="utf-8", newline="\n")
        print("main rc=%d (%s on %s)" % (r.returncode, vdir.name, corpus.name))
        return r.returncode
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    mode, vdir, corpus, out = sys.argv[1:5]
    vers = check_versions()
    if mode == "main":
        sys.exit(run_main(vdir, corpus, out))
    rows = capture(vdir, corpus)
    res = {"mode": mode, "variant": Path(vdir).name, "versions": vers, "corpus_files": len(rows), "rows": rows}
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(res, fh, sort_keys=True, separators=(",", ":"))
    kinds = {}
    for r in rows:
        kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
    print("capture %s: %d files %s -> %s" % (Path(vdir).name, len(rows), kinds, out))
