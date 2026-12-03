'use strict';
// node harness/run_app.cjs <original|fixed> [--mc]
// Runs the ATLAS page engine and the ALLMETA page engine on corpus/corpus.json plus the first 20 datasets of every MC-B
// scenario (captured/<engine>_<variant>.json); with --mc also MC-A and MC-B (results/mc_<engine>_<variant>.json).
const fs = require('node:fs');
const path = require('node:path');
const { loadPage } = require('./page.cjs');

const variant = process.argv[2];
if (!['original', 'fixed'].includes(variant)) throw new Error('variant must be original or fixed');
const doMC = process.argv.includes('--mc');
const ROOT = path.resolve(__dirname, '..');
const rd = (f) => JSON.parse(fs.readFileSync(path.join(ROOT, f), 'utf8'));
const wr = (f, x) => { fs.mkdirSync(path.dirname(path.join(ROOT, f)), { recursive: true }); fs.writeFileSync(path.join(ROOT, f), JSON.stringify(x)); };

const atlas = loadPage(path.join(ROOT, 'app', variant, 'atlas', 'index.html'));
const allm = loadPage(path.join(ROOT, 'app', variant, 'allmeta', 'spec-collapse', 'index.html'));

function runAtlas(yi, vi) {
  atlas.ctx.__in = { yi, vi };
  const specs = atlas.run('enumerate(__in.yi, __in.vi)');
  const a = atlas.run('aggregates(enumerate(__in.yi, __in.vi))');
  return {
    specs: specs.map(s => ({ theta: s.theta, v: s.v, lo: s.lo, hi: s.hi, k: s.k })),
    n: a.n, pct: a.pctSig,
    naive: { theta: a.ivre.theta, lo: a.ivre.lo, hi: a.ivre.hi, verdict: a.ivre.sig ? 'robust' : 'fragile' },
    wl: { theta: a.wl.theta, lo: a.wl.lo, hi: a.wl.hi, verdict: a.wl.sig ? 'robust' : 'fragile' }
  };
}
function runAllmeta(yi, vi) {
  allm.ctx.__in = yi.map((y, i) => ({ est: y, se: Math.sqrt(vi[i]) }));
  const o = allm.run('AlmSpecCollapse.analyze(__in, {scheme: "uniform"})');
  return {
    specs: o.specs.map(s => ({ theta: s.theta, v: s.var, lo: s.ciLo, hi: s.ciHi, k: s.k,
      label: [s.estimator, s.ci_method, s.outlier, s.trimfill ? 'tf' : 'raw'].join('|') })),
    n: o.specs.length, pct: o.concordance.pctSig, concordVerdict: o.concordance.verdict,
    naive: { theta: o.naive.theta, lo: o.naive.ciLo, hi: o.naive.ciHi, verdict: o.naive.verdict },
    wl: { theta: o.weighted.theta, lo: o.weighted.ciLo, hi: o.weighted.ciHi, verdict: o.weighted.verdict }
  };
}

const corpus = rd('corpus/corpus.json');
const mcb = rd('corpus/mc_b.json');
const items = corpus.map(d => ({ id: d.id, yi: d.yi, vi: d.vi }));
for (const s of mcb) for (let r = 0; r < 20; r++)
  items.push({ id: `MCB${s.scenario}_r${String(r + 1).padStart(2, '0')}`, yi: s.reps[r].yi, vi: s.reps[r].vi });

const capA = {}, capB = {};
for (const it of items) { capA[it.id] = runAllmeta(it.yi, it.vi); capB[it.id] = runAtlas(it.yi, it.vi); }
wr(`captured/allmeta_${variant}.json`, { variant, loaded: allm.loaded, items: capA });
wr(`captured/atlas_${variant}.json`, { variant, loaded: atlas.loaded, items: capB });
console.log(`captured ${items.length} items for allmeta and atlas (${variant}); allmeta loaded: ${allm.loaded.join(', ')}`);

if (doMC) {
  const cov = (lo, hi, mu) => (lo <= mu && mu <= hi) ? 1 : 0;
  // MC-A: specs constructed from known-variance fixed-effect subsets (input construction, not an app computation)
  const A = rd('corpus/mc_a.json');
  const feSpec = (y, idx) => { let sw = 0, s = 0; for (const i of idx) { sw += 1 / A.vi[i]; s += y[i] / A.vi[i]; }
    const th = s / sw, v = 1 / sw, h = 1.959963984540054 * Math.sqrt(v);
    return { theta: th, var: v, v, k: idx.length, sig: (th - h > 0 || th + h < 0) }; };
  const resA = { allmeta: {}, atlas: {} };
  for (const design of ['A1', 'A2']) {
    const c = { allmeta: { naive: 0, wl: 0 }, atlas: { naive: 0, wl: 0 } };
    for (const y of A.y) {
      const specs = design === 'A1' ? Array.from({ length: 36 }, () => feSpec(y, A.subsets[0])) : A.subsets.map(s => feSpec(y, s));
      allm.ctx.__s = specs;
      const n = allm.run('AlmSpecCollapse.naiveIvre(__s)'), w = allm.run('AlmSpecCollapse.weightedLikelihood(__s)');
      c.allmeta.naive += cov(n.ciLo, n.ciHi, 0); c.allmeta.wl += cov(w.ciLo, w.ciHi, 0);
      atlas.ctx.__s = specs;
      const a = atlas.run('aggregates(__s)');
      c.atlas.naive += cov(a.ivre.lo, a.ivre.hi, 0); c.atlas.wl += cov(a.wl.lo, a.wl.hi, 0);
    }
    for (const e of ['allmeta', 'atlas']) resA[e][design] = { R: A.y.length, naive_covered: c[e].naive, wl_covered: c[e].wl };
  }
  // MC-B: full multiverse per scenario
  const resB = { allmeta: [], atlas: [] };
  for (const s of mcb) {
    const acc = { allmeta: { naive: 0, wl: 0, single: 0, concord_robust: 0, wn: 0, ww: 0, ws: 0 },
                  atlas: { naive: 0, wl: 0, single: 0, concord_robust: 0, wn: 0, ww: 0, ws: 0 } };
    for (const r of s.reps) {
      const oa = runAllmeta(r.yi, r.vi), ob = runAtlas(r.yi, r.vi);
      const sa = oa.specs.find(z => z.label === 'REML|HKSJ|none|raw');
      const sb = ob.specs[5]; // ATLAS loop order: keep all, DL(raw W,H, tf W,H), REML raw Wald = 4, REML raw HKSJ = 5
      for (const [e, o, sg] of [['allmeta', oa, sa], ['atlas', ob, sb]]) {
        const q = acc[e];
        q.naive += cov(o.naive.lo, o.naive.hi, s.mu); q.wl += cov(o.wl.lo, o.wl.hi, s.mu); q.single += cov(sg.lo, sg.hi, s.mu);
        q.concord_robust += (o.pct >= 95 ? 1 : 0);
        q.wn += o.naive.hi - o.naive.lo; q.ww += o.wl.hi - o.wl.lo; q.ws += sg.hi - sg.lo;
      }
    }
    for (const e of ['allmeta', 'atlas']) {
      const q = acc[e], R = s.reps.length;
      resB[e].push({ scenario: s.scenario, k: s.k, tau2: s.tau2, R, naive_covered: q.naive, wl_covered: q.wl,
        single_covered: q.single, concord_robust: q.concord_robust,
        mean_width_naive: q.wn / R, mean_width_wl: q.ww / R, mean_width_single: q.ws / R });
    }
  }
  for (const e of ['allmeta', 'atlas']) wr(`results/mc_${e}_${variant}.json`, { variant, mc_a: resA[e], mc_b: resB[e] });
  console.log('MC written');
}
