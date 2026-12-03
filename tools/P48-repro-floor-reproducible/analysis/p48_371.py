"""PREREG A4: of the original app's undefined focus pooled values on the pre-registered unit (unit A), how many are in
groups that merge more than one Cochrane comparison.

python -I analysis/p48_371.py <unitA atlas-original.csv> <ngrp_csv> <out_csv>
Writes counts only.
"""
import sys
import pandas as pd

AP, NG, OUT = sys.argv[1:4]
ap = pd.read_csv(AP)
ng = pd.read_csv(NG)
f = ap[(ap.scenario == 'forest_plot_extraction') & (ap.rounding_mode == 'adaptive')]
und = set(f.ma_id[pd.to_numeric(f.delta, errors='coerce').isna()])
m = ng[ng.ma_id.isin(und)]
if len(m) != len(und):
    sys.exit('undefined ids missing from ngrp: %d of %d' % (len(und) - len(m), len(und)))
o = pd.DataFrame([dict(undefined_unitA=len(und), in_merged_groups=int((m.ngrp > 1).sum()),
                       in_single_comparison_groups=int((m.ngrp == 1).sum()))])
o.to_csv(OUT, index=False)
print(o.to_string(index=False))
