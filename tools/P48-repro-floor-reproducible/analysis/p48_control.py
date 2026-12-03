"""PREREG A4 control: for (file, Analysis.number) groups that hold ONE comparison, the unit-B rows must equal the unit-A
rows (same studies, same order). Compares the oracle and all three app captures, every column except the id.

python -I analysis/p48_control.py <unitA_work_dir> <unitB_work_dir> <ngrp_csv> <out_csv>
Writes one count row per file; no per-study or pooled value. Exit 1 if any single-comparison row differs.
"""
import sys
import pandas as pd

A, B, NG, OUT = sys.argv[1:5]
ng = pd.read_csv(NG)
single = set(ng.ma_id[ng.ngrp == 1])
rows = []
bad = 0
for f in ['oracle.csv', 'atlas-original.csv', 'atlas-fixed.csv', 'atlas-fixed_eps.csv']:
    a = pd.read_csv(A + '/' + f, dtype=str, keep_default_na=False)
    b = pd.read_csv(B + '/' + f, dtype=str, keep_default_na=False)
    a = a[a.ma_id.isin(single)].copy()
    # map the unit-B id review__G<g>.A<n> to the unit-A id review__A<n>
    b['ma_id_A'] = b.ma_id.str.replace(r'__G\d+\.A', '__A', regex=True)
    b1 = b[b.ma_id_A.isin(single)].copy()
    nunits = b1.groupby('ma_id_A').ma_id.nunique()
    if not (nunits == 1).all():
        sys.exit('a single-comparison group maps to more than one unit-B MA in ' + f)
    a = a.set_index(['ma_id', 'scenario', 'rounding_mode']).sort_index()
    b1 = b1.drop(columns=['ma_id']).rename(columns={'ma_id_A': 'ma_id'}).set_index(
        ['ma_id', 'scenario', 'rounding_mode']).sort_index()
    if len(a) != len(b1) or not a.index.equals(b1.index):
        sys.exit('row sets differ in ' + f)
    b1 = b1[a.columns]
    same = (a.values == b1.values).all(axis=1)
    rows.append(dict(file=f, single_groups=len(single), rows_unitA=len(a), rows_unitB=len(b1),
                     identical=int(same.sum()), differ=int((~same).sum())))
    bad += int((~same).sum())
    print(f, 'rows', len(a), len(b1), 'identical', int(same.sum()), 'differ', int((~same).sum()))
pd.DataFrame(rows).to_csv(OUT, index=False)
sys.exit(1 if bad else 0)
