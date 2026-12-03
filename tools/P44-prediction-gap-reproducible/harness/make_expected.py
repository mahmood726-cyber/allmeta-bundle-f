"""Write expected/paper_values.json from results/ (run once after a validate.R run; validate.R then checks against it).

python -I harness/make_expected.py
Every value carries the results file it was read from.
"""
import csv, json
from pathlib import Path

R = Path("results")
rows = lambda f: list(csv.DictReader(open(R / f, encoding="utf-8")))
gate = json.load(open(R / "gate_counts.json", encoding="utf-8"))
heads = rows("headlines.csv")
out = {
    "gate": gate,
    "gate_source": "results/gate_counts.json",
    "headlines": [{"key": "%s %s" % (h["corpus"], h["variant"]), "fraction": "%s/%s" % (h["n_false_reassurance"], h["n_significant"]),
                   "pct": float(h["pct"]), "wilson95": [float(h["wilson_lo"]), float(h["wilson_hi"])], "n_reviews": int(h["n_reviews"]),
                   "note": h["note"], "source": "results/headlines.csv"} for h in heads],
    "kinds": [{"corpus": k["corpus"], "item": k["item"].strip(), "n": int(k["n"]), "source": "results/kinds.csv"} for k in rows("kinds.csv")],
    "i2_bands": [{"corpus": b["corpus"], "variant": b["variant"], "band": b["band"], "fraction": "%s/%s" % (b["n_false_reassurance"], b["n_significant"]),
                  "pct": float(b["pct"]), "source": "results/i2_bands.csv"} for b in rows("i2_bands.csv")],
    "stated_numbers": [{"source_doc": c["source"], "corpus": c["corpus"], "claim": c["claim"], "stated": float(c["stated"]),
                        "oracle": float(c["oracle"]), "match": c["match"] == "TRUE", "source": "results/claims_vs_oracle.csv"}
                       for c in rows("claims_vs_oracle.csv")],
}
Path("expected").mkdir(exist_ok=True)
with open("expected/paper_values.json", "w", encoding="utf-8", newline="\n") as fh:
    json.dump(out, fh, indent=1)
print("expected/paper_values.json: %d headlines, %d stated numbers" % (len(out["headlines"]), len(out["stated_numbers"])))
