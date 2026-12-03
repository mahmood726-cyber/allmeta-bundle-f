"""Run the app's own engine (repro-floor-atlas scripts/run_atlas.py + report.render_dashboard) on the corpus.

python harness/run_app.py <app_dir> <metaaudit_pkg_dir> <data_dir> <out_dir> <label>

<app_dir> is a snapshot such as app/original (contains src/, scripts/). The app is executed as a child process with
PYTHONPATH=<app_dir>/src and METAAUDIT_DIR=<metaaudit_pkg_dir>, exactly as its README documents. Writes
<out_dir>/atlas-<label>.csv and <out_dir>/dashboard-<label>.html (the app's own renderer applied to that CSV).
"""
import os, subprocess, sys
from pathlib import Path


def main():
    app, ma, data, out = (Path(a).resolve() for a in sys.argv[1:5])
    label = sys.argv[5]
    out.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ)
    env["PYTHONPATH"] = str(app / "src")
    env["METAAUDIT_DIR"] = str(ma)
    env["PAIRWISE70_DIR"] = str(data)
    csv = out / ("atlas-%s.csv" % label)
    r = subprocess.run([sys.executable, str(app / "scripts" / "run_atlas.py"), "--data-dir", str(data), "--out", str(csv)],
                       env=env)
    if r.returncode != 0:
        sys.exit("run_atlas.py exit %d" % r.returncode)
    code = ("import sys; from repro_floor_atlas.report import render_dashboard; "
            "render_dashboard(sys.argv[1], sys.argv[2])")
    r = subprocess.run([sys.executable, "-c", code, str(csv), str(out / ("dashboard-%s.html" % label))], env=env)
    if r.returncode != 0:
        sys.exit("render_dashboard exit %d" % r.returncode)
    print("OK", csv)


if __name__ == "__main__":
    main()
