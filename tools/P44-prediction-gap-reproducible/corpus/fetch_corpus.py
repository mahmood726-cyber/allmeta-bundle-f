"""Fetch the Pairwise70 inputs at pinned commits and verify them against the committed sha256 lists.

python -I corpus/fetch_corpus.py [--clone <existing Pairwise70 clone>] [--write]

Pairwise70 (https://github.com/mahmood726-cyber/Pairwise70) is Cochrane-derived; its licence position for
redistribution has not been settled, so this archive commits only this script and the hashes, never the files.
Without --write, any missing, extra or changed file makes the script exit 1 (fail closed).

C501 = commit cdc933f (initial commit, 501 .rda). data/ was not changed again until de39438 (2026-04-08), so C501 is the
corpus the source repository saw when it produced its first results (61c7cc3, 2026-03-24).
C595 = commit c9115b3 (595 .rda). data/ is byte-identical to de39438, the corpus present when the committed
data/output summary was regenerated (7de650c, 2026-04-23).
(Adapted read-only from the P40 lane's fetch script; same pinned commits.)
"""
import hashlib, io, subprocess, sys, tarfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
URL = "https://github.com/mahmood726-cyber/Pairwise70.git"
SETS = {"501": "cdc933f739307a57340a377c7c68a1815476f825", "595": "c9115b3acde1a0c4df2834de3b57ce1f74322f85"}


def git(*args, cwd=None):
    return subprocess.run(["git", "-c", "core.autocrlf=false", *args], cwd=cwd, check=True, capture_output=True).stdout


def main():
    args = sys.argv[1:]
    clone = Path(args[args.index("--clone") + 1]) if "--clone" in args else HERE / "_clone"
    if not (clone / ".git").exists():
        git("clone", "--quiet", URL, str(clone))
    problems = 0
    for name, sha in SETS.items():
        dest = HERE / ("data" + name)
        blob = git("archive", "--format=tar", sha, "data", cwd=str(clone))
        dest.mkdir(exist_ok=True)
        for old in dest.glob("*.rda"):
            old.unlink()
        with tarfile.open(fileobj=io.BytesIO(blob)) as tf:
            for m in tf.getmembers():
                if m.isfile() and m.name.startswith("data/") and m.name.endswith(".rda") and "/" not in m.name[5:]:
                    (dest / m.name[5:]).write_bytes(tf.extractfile(m).read())
        got = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(dest.glob("*.rda"))}
        lst = HERE / ("inputs_%s.sha256" % name)
        if "--write" in args:
            with open(lst, "w", newline="\n", encoding="utf-8") as fh:
                fh.write("# Pairwise70 commit %s, data/*.rda\n" % sha)
                for n, h in got.items():
                    fh.write("%s  %s\n" % (h, n))
            print("C%s: wrote %d hashes" % (name, len(got)))
            continue
        want = {}
        for line in open(lst, encoding="utf-8"):
            if line.startswith("#") or not line.strip():
                continue
            h, n = line.rstrip("\n").split("  ", 1)
            want[n] = h
        bad = sorted(n for n in set(want) | set(got) if want.get(n) != got.get(n))
        problems += len(bad)
        print("C%s: %d files, %d verified, %d problems%s" % (name, len(got), len(got) - len(bad), len(bad),
                                                           (" e.g. " + bad[0]) if bad else ""))
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
