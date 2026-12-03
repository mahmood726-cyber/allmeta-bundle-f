"""Archive inventory check.  python -I verify_archive.py [--write]
--write regenerates MANIFEST.sha256; without it, every listed file must exist with the listed hash, no unlisted file may
exist, text files outside the app snapshots must not contain local absolute paths, and no Pairwise70 input (.rda) or
per-study capture may be present in the tracked tree (the corpus licence position is open; see README).
The app snapshots (app/original, app/fixed, app/fixed_eps, app/fix.patch) are verbatim source and keep the source's own paths."""
import hashlib, os, re, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SKIP_DIRS = {'.git', 'work', '__pycache__'}
SKIP_TOP = {'corpus/data595', 'corpus/_clone'}
SELF = {'MANIFEST.sha256'}
TEXT = ('.md', '.R', '.py', '.json', '.csv', '.cff', '.patch', '.txt', '.sha256', '')
LOCAL = re.compile(r'([A-Za-z]:\\?Users\\?|/home/|[CF]:/Users/|lanes[\/]p48|claude-temp)')


def files():
    for d, sub, fs in os.walk(ROOT):
        rel_d = os.path.relpath(d, ROOT).replace(os.sep, '/')
        sub[:] = sorted(s for s in sub if s not in SKIP_DIRS and (rel_d + '/' + s).lstrip('./') not in SKIP_TOP)
        for f in sorted(fs):
            rel = os.path.relpath(os.path.join(d, f), ROOT).replace(os.sep, '/')
            if rel not in SELF and not rel.endswith('.pyc'):
                yield rel


def sha(rel):
    return hashlib.sha256(open(os.path.join(ROOT, rel), 'rb').read()).hexdigest()


if '--write' in sys.argv:
    with open(os.path.join(ROOT, 'MANIFEST.sha256'), 'w', newline='\n') as fh:
        for rel in files():
            fh.write(sha(rel) + '  ' + rel + '\n')
    print('MANIFEST.sha256 written')
    sys.exit(0)

problems = []
listed = {}
for line in open(os.path.join(ROOT, 'MANIFEST.sha256'), encoding='utf-8'):
    h, rel = line.rstrip('\n').split('  ', 1)
    listed[rel] = h
present = set(files())
for rel, h in listed.items():
    if rel not in present:
        problems.append('missing: ' + rel)
    elif sha(rel) != h:
        problems.append('hash differs: ' + rel)
for rel in sorted(present - set(listed)):
    problems.append('not in manifest: ' + rel)
for rel in present:
    if rel.lower().endswith(('.rda', '.rds', '.rdata')):
        problems.append('Pairwise70-derived binary present: ' + rel)
    if rel.startswith('captured/') and rel not in ('captured/SHA256SUMS', 'captured/SHA256SUMS_unitB'):
        problems.append('capture present: ' + rel)
    snap = rel.startswith(('app/original/', 'app/fixed/', 'app/fixed_eps/')) or rel == 'app/fix.patch'
    if not snap and os.path.splitext(rel)[1] in TEXT and rel != 'verify_archive.py':
        txt = open(os.path.join(ROOT, rel), encoding='utf-8', errors='replace').read()
        if LOCAL.search(txt):
            problems.append('local absolute path in: ' + rel)
print('verify_archive: %d files listed, %d problems' % (len(listed), len(problems)))
for p in problems:
    print('  ' + p)
sys.exit(1 if problems else 0)
