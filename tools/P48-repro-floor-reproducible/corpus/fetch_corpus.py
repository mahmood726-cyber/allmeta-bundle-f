"""Fetch the Pairwise70 inputs at the pinned commit and verify them against the committed sha256 list.

python -I corpus/fetch_corpus.py [--clone <existing Pairwise70 clone>] [--write]

Pairwise70 (https://github.com/mahmood726-cyber/Pairwise70) is Cochrane-derived; its licence position for
redistribution has not been settled, so this archive commits only this script and the hashes, never the files.
Without --write, any missing, extra or changed file makes the script exit 1 (fail closed).

C595 = commit c9115b3 (595 .rda). data/ is byte-identical to de39438 (8 Apr 2026), the corpus present when the
repro-floor-atlas full run was made (commit 9decfd2, 15 Apr 2026). (Adapted from the P40/P44 lane fetch scripts;
same pinned commit.)
"""
import hashlib, io, subprocess, sys, tarfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
URL = "https://github.com/mahmood726-cyber/Pairwise70.git"
SHA = "c9115b3acde1a0c4df2834de3b57ce1f74322f85"


def git(*args, cwd=None):
    return subprocess.run(["git", "-c", "core.autocrlf=false", *args], cwd=cwd, check=True, capture_output=True).stdout


def main():
    args = sys.argv[1:]
    clone = Path(args[args.index("--clone") + 1]) if "--clone" in args else HERE / "_clone"
    if not (clone / ".git").exists():
        git("clone", "--quiet", URL, str(clone))
    dest = HERE / "data595"
    blob = git("archive", "--format=tar", SHA, "data", cwd=str(clone))
    dest.mkdir(exist_ok=True)
    for old in dest.glob("*.rda"):
        old.unlink()
    with tarfile.open(fileobj=io.BytesIO(blob)) as tf:
        for m in tf.getmembers():
            if m.isfile() and m.name.startswith("data/") and m.name.endswith(".rda") and "/" not in m.name[5:]:
                (dest / m.name[5:]).write_bytes(tf.extractfile(m).read())
    got = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(dest.glob("*.rda"))}
    lst = HERE / "inputs_595.sha256"
    if "--write" in args:
        with open(lst, "w", newline="\n", encoding="utf-8") as fh:
            fh.write("# Pairwise70 commit %s, data/*.rda\n" % SHA)
            for n, h in got.items():
                fh.write("%s  %s\n" % (h, n))
        print("C595: wrote %d hashes" % len(got))
        return
    want = {}
    for line in open(lst, encoding="utf-8"):
        if line.startswith("#") or not line.strip():
            continue
        h, n = line.rstrip("\n").split("  ", 1)
        want[n] = h
    bad = sorted(n for n in set(want) | set(got) if want.get(n) != got.get(n))
    print("C595: %d files, %d expected, %d verified, %d problems%s" % (
        len(got), len(want), len(got) - len([b for b in bad if b in got]), len(bad), (" e.g. " + bad[0]) if bad else ""))
    sys.exit(1 if bad or len(got) != 595 else 0)


if __name__ == "__main__":
    main()
