"""Line coverage of src/globmatch.nim by the tests: usage coverage.py [MIN_PERCENT].

Builds the tests with gcov instrumentation, runs them, reads gcov's JSON
output (not its text), writes build/coverage.json and fails when the share of
executed lines is below MIN_PERCENT (default 80) or when the tests fail.
The lines are those gcov maps back from the generated C to the .nim file,
so the figure is a measure of line coverage, not an exact statement count.
Needs nim, a C compiler and gcov.
"""
import json
import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
TARGET = "src/globmatch.nim"


def run(args, **kw):
    return subprocess.run(args, check=True, **kw)


def main(argv):
    if len(argv) > 2:
        print(__doc__, file=sys.stderr)
        return 2
    minimum = float(argv[1]) if len(argv) == 2 else 80.0
    build = ROOT / "build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        nimcache = pathlib.Path(tmp) / "nimcache"
        exe = pathlib.Path(tmp) / "test_cov"
        junit = pathlib.Path(tmp) / "junit.xml"
        run(["nim", "c", "--lineDir:on", "--passC:--coverage",
             "--passL:--coverage", f"--nimcache:{nimcache}", "--path:src",
             f"--out:{exe}", "tests/test_globmatch.nim"], cwd=ROOT)
        env = dict(os.environ, GLOBMATCH_JUNIT=str(junit))
        run([str(exe)], cwd=tmp, env=env)
        run([sys.executable, "-I", str(ROOT / "tools/check_junit.py"),
             str(junit), "30"])
        total = hit = 0
        seen = {}
        for gcda in sorted(nimcache.glob("*.gcda")):
            out = run(["gcov", "--json-format", "--stdout", "-o", str(nimcache),
                       str(gcda)], capture_output=True, text=True,
                      cwd=tmp).stdout
            for line in out.splitlines():
                for f in json.loads(line).get("files", []):
                    if not f["file"].endswith(TARGET):
                        continue
                    for ln in f["lines"]:
                        n = ln["line_number"]
                        seen[n] = max(seen.get(n, 0), ln["count"])
        total = len(seen)
        hit = sum(1 for c in seen.values() if c > 0)
    if total == 0:
        print(f"no lines of {TARGET} in the gcov output", file=sys.stderr)
        return 1
    percent = 100.0 * hit / total
    (build / "coverage.json").write_text(json.dumps(
        {"file": TARGET, "lines": total, "executed": hit,
         "percent": round(percent, 2)}, indent=2) + "\n")
    print(f"{TARGET}: {hit} of {total} lines executed, {percent:.2f}%")
    if percent < minimum:
        print(f"below the minimum of {minimum}%", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
