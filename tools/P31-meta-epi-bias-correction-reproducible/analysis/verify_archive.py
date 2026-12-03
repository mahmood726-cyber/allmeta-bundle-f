"""Fail-closed archive verifier.
  python analysis/verify_archive.py            verify
  python analysis/verify_archive.py --build    (re)write SOURCE_SHA256.json and app/app-manifest.json (archive builders only)
Checks: SHA-256 inventory of every file; app snapshots match their git-blob manifest (commits b84f90a / 0ca6f4f);
app/original + bench/patches/*.patch == app/fixed byte for byte (needs git); expected counts present; allmeta release and DOI filled;
metadata titles agree; no CR bytes in text files authored here."""
import hashlib, json, subprocess, sys, tempfile, shutil
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
SKIP_DIRS = {'.git', '.validate-work'}
INV = ROOT / 'SOURCE_SHA256.json'; MAN = ROOT / 'app' / 'app-manifest.json'
COMMITS = {'original': 'b84f90a8c74a06b73a8a021128b53e105b133dca', 'fixed': '0ca6f4f6cb39e034c620ae33846cdcabdb08e18b'}
TITLE = 'Meta-epidemiological bias-correction pipeline: clean re-run, independent checks and corrections'

def sha(p): return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def blob(raw): return hashlib.sha1(b'blob ' + str(len(raw)).encode() + bytes([0]) + raw).hexdigest()
def files():
    return sorted(p for p in ROOT.rglob('*') if p.is_file() and not (set(p.relative_to(ROOT).parts) & SKIP_DIRS)
                  and p not in (INV,))

def build():
    man = {}
    for s in COMMITS:
        d = ROOT / 'app' / s
        man[s] = {'commit': COMMITS[s], 'files': {p.relative_to(d).as_posix(): {'sha256': sha(p), 'git_blob': blob(p.read_bytes())}
                                                 for p in sorted(d.rglob('*')) if p.is_file()}}
    MAN.write_text(json.dumps(man, indent=1, sort_keys=True) + '\n', encoding='utf-8', newline='\n')
    inv = {p.relative_to(ROOT).as_posix(): sha(p) for p in files()}
    INV.write_text(json.dumps(inv, indent=1, sort_keys=True) + '\n', encoding='utf-8', newline='\n')
    print(f'built: {len(inv)} files inventoried')

def verify():
    inv = json.loads(INV.read_text(encoding='utf-8'))
    present = {p.relative_to(ROOT).as_posix() for p in files()}
    assert present == set(inv), 'inventory differs: ' + repr(sorted(present ^ set(inv))[:8])
    for rel, h in inv.items():
        assert sha(ROOT / rel) == h, 'SHA-256 mismatch: ' + rel
    man = json.loads(MAN.read_text(encoding='utf-8'))
    for s, c in COMMITS.items():
        assert man[s]['commit'] == c, 'manifest commit ' + s
        d = ROOT / 'app' / s
        have = {p.relative_to(d).as_posix() for p in d.rglob('*') if p.is_file()}
        assert have == set(man[s]['files']), f'app/{s}: file set differs from manifest'
        for rel, x in man[s]['files'].items():
            raw = (d / rel).read_bytes()
            assert hashlib.sha256(raw).hexdigest() == x['sha256'] and blob(raw) == x['git_blob'], f'app/{s}/{rel} differs'
    # patch replay: original + patches == fixed
    with tempfile.TemporaryDirectory(prefix='p31-replay-') as tmp:
        w = Path(tmp) / 'w'; shutil.copytree(ROOT / 'app' / 'original', w)
        run = lambda *a: subprocess.run(['git', '-c', 'core.autocrlf=false', '-C', str(w), *a], capture_output=True, text=True)
        assert run('init', '-q').returncode == 0
        for pf in sorted((ROOT / 'bench' / 'patches').glob('*.patch')):
            r = run('apply', str(pf)); assert r.returncode == 0, 'patch does not apply: ' + pf.name + r.stderr
        a = {p.relative_to(w).as_posix(): sha(p) for p in w.rglob('*') if p.is_file() and '.git' not in p.relative_to(w).parts}
        b = {rel: x['sha256'] for rel, x in man['fixed']['files'].items()}
        assert a == b, 'app/original + patches != app/fixed: ' + repr(sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k))[:5])
    exp = (ROOT / 'expected' / 'paper_values.csv').read_text(encoding='utf-8')
    for k in ['original_passed,17383', 'original_checks,17383', 'fixed_passed,1357', 'fixed_checks,1357']:
        assert k in exp, 'expected value missing: ' + k
    for name in ['README.md', 'CITATION.cff', '.zenodo.json']:
        t = (ROOT / name).read_text(encoding='utf-8')
        assert 'v1.10.0' in t and '10.5281/zenodo.24515927' in t and '<ALLMETA' not in t, 'allmeta release and DOI missing in ' + name
    assert json.loads((ROOT / '.zenodo.json').read_text(encoding='utf-8'))['title'] == TITLE
    assert ('title: "' + TITLE + '"') in (ROOT / 'CITATION.cff').read_text(encoding='utf-8')
    for p in [ROOT / x for x in ['README.md', 'CITATION.cff', '.zenodo.json', 'validate.R', 'PREREG.md']] + sorted((ROOT / 'analysis').glob('*')):
        assert b'\r' not in p.read_bytes(), 'CR byte in ' + p.relative_to(ROOT).as_posix()
    print(f'ARCHIVE PASS: {len(inv)} files match SOURCE_SHA256.json; app/original ({len(man["original"]["files"])} files) and '
          f'app/fixed ({len(man["fixed"]["files"])} files) match their git blobs; original + patches == fixed; allmeta release and DOI filled')

if __name__ == '__main__':
    build() if '--build' in sys.argv else verify()
