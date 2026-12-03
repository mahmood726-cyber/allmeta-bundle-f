#!/usr/bin/env python3
"""Verify this bundle archive (Python 3, standard library only).

Checks:
 1. every file listed in MANIFEST.sha256 exists and has the listed SHA-256;
 2. no file outside .git/ is missing from MANIFEST.sha256 (MANIFEST.sha256 itself excepted);
 3. for every tool in SOURCES.json, the file count under tools/<folder>/ equals the recorded count,
    and the git tree hash recomputed from the files equals the recorded tree of the pinned commit
    (so each tools/ folder is byte-identical to that commit of the per-tool archive).
Exit 0 and print BUNDLE PASS when everything holds; otherwise print each problem and exit 1.

Usage: python verify_bundle.py [bundle_dir]   (default: the folder holding this script)
"""
import hashlib
import json
import os
import sys

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__)))
problems = []


def walk_files(base):
    out = []
    for root, dirs, files in os.walk(base):
        rel_root = os.path.relpath(root, ROOT).replace(os.sep, '/')
        if rel_root == '.git' or rel_root.startswith('.git/'):
            continue
        dirs[:] = [d for d in dirs if not (rel_root == '.' and d == '.git')]
        for f in files:
            p = os.path.relpath(os.path.join(root, f), ROOT).replace(os.sep, '/')
            out.append(p)
    return out


def sha256(path):
    h = hashlib.sha256()
    with open(os.path.join(ROOT, path), 'rb') as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


# 1 + 2: manifest
manifest = {}
try:
    with open(os.path.join(ROOT, 'MANIFEST.sha256'), 'r', encoding='utf-8', newline='') as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip('\n')
            if not line:
                continue
            if len(line) < 67 or line[64:66] != '  ':
                problems.append(f'MANIFEST.sha256 line {n}: malformed')
                continue
            manifest[line[66:]] = line[:64]
except OSError as e:
    problems.append(f'cannot read MANIFEST.sha256: {e}')

present = set(walk_files(ROOT)) - {'MANIFEST.sha256'}
for p in sorted(set(manifest) - present):
    problems.append(f'missing file: {p}')
for p in sorted(present - set(manifest)):
    problems.append(f'file not in MANIFEST.sha256: {p}')
for p in sorted(set(manifest) & present):
    if sha256(p) != manifest[p]:
        problems.append(f'hash mismatch: {p}')


# 3: per-tool counts and git tree hashes
def git_tree(abs_dir, rel_dir, executables):
    entries = []
    for name in os.listdir(abs_dir):
        full = os.path.join(abs_dir, name)
        rel = f'{rel_dir}/{name}' if rel_dir else name
        if os.path.isdir(full):
            entries.append((name, b'40000', bytes.fromhex(git_tree(full, rel, executables)), True))
        else:
            with open(full, 'rb') as fh:
                data = fh.read()
            blob = hashlib.sha1(b'blob %d\0' % len(data) + data).digest()
            mode = b'100755' if rel in executables else b'100644'
            entries.append((name, mode, blob, False))
    # git sorts tree entries by name, with directories compared as name + '/'
    entries.sort(key=lambda e: e[0].encode('utf-8') + (b'/' if e[3] else b''))
    body = b''.join(m + b' ' + n.encode('utf-8') + b'\0' + h for n, m, h, _ in entries)
    return hashlib.sha1(b'tree %d\0' % len(body) + body).hexdigest()


try:
    with open(os.path.join(ROOT, 'SOURCES.json'), 'r', encoding='utf-8') as fh:
        sources = json.load(fh)
except (OSError, ValueError) as e:
    sources = None
    problems.append(f'cannot read SOURCES.json: {e}')

if sources is not None:
    tools = sources.get('tools', [])
    if not tools:
        problems.append('SOURCES.json lists no tools')
    for t in tools:
        folder = t['folder']
        base = os.path.join(ROOT, 'tools', folder)
        if not os.path.isdir(base):
            problems.append(f'tools/{folder}: folder missing')
            continue
        n = sum(len(fs) for _, _, fs in os.walk(base))
        if n != t['file_count']:
            problems.append(f'tools/{folder}: {n} files, SOURCES.json records {t["file_count"]}')
        tree = git_tree(base, '', set(t.get('executable_files', [])))
        if tree != t['tree_sha']:
            problems.append(f'tools/{folder}: tree {tree} != pinned tree {t["tree_sha"]}')
    folders = {t['folder'] for t in tools}
    tools_dir = os.path.join(ROOT, 'tools')
    if os.path.isdir(tools_dir):
        for d in sorted(os.listdir(tools_dir)):
            if d not in folders:
                problems.append(f'tools/{d}: not listed in SOURCES.json')

if problems:
    for p in problems:
        print('PROBLEM:', p)
    print(f'BUNDLE FAIL ({len(problems)} problem(s))')
    sys.exit(1)
print(f'BUNDLE PASS: {len(manifest)} files hashed; '
      f'{len(sources["tools"])} tool folder(s) match their pinned git trees')
