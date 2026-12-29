#!/usr/bin/env python3
"""Builds the fuzz target of tests/fuzz/ for ClusterFuzzLite (the same target `tools/fuzz.py` runs by itself).

usage: clusterfuzzlite.py build

It runs inside the image of .clusterfuzzlite/Dockerfile and reads what ClusterFuzzLite sets:
OUT (where the target goes), SANITIZER (address or undefined), CC, CFLAGS, LIB_FUZZING_ENGINE.
It writes to OUT:
  fuzz_match                   the libFuzzer binary
  fuzz_match_seed_corpus.zip   tests/fuzz/corpus/ and the saved crashes of tests/fuzz/crashes/
  fuzz_match.options           max_len and timeout, the same as `tools/fuzz.py` uses
Nothing runs through a shell; the compiler gets an argument list. No network is used: the
package has no dependency to fetch.
"""
import os
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FUZZ = ROOT / "tests" / "fuzz"
TARGET = "fuzz_match"
SANITIZERS = ("address", "undefined")
OPTIONS = "[libfuzzer]\nmax_len = 512\ntimeout = 5\n"


def sanitizer_flag(sanitizer):
    """The -fsanitize value for ClusterFuzzLite's SANITIZER; others (memory) are refused."""
    if sanitizer not in SANITIZERS:
        raise ValueError("the sanitizer %r is not supported: use address or undefined" % sanitizer)
    return sanitizer


def nim_command(env, out, nimcache):
    san = sanitizer_flag(env.get("SANITIZER", "address"))
    cc = env.get("CC", "clang")
    cflags = env.get("CFLAGS", "")
    link = env.get("LIB_FUZZING_ENGINE", "-fsanitize=fuzzer")
    passc = cflags + " -fsanitize=" + san + (" -fno-sanitize-recover=undefined" if san == "undefined" else "")
    return ["nim", "c", "--cc:clang", "--clang.exe:" + cc, "--clang.linkerexe:" + cc,
            "--noMain:on", "--mm:orc", "-d:useMalloc", "-d:danger", "--panics:on",
            "-d:nosignalhandler", "--debugger:native", "--path:" + str(ROOT / "src"),
            "--nimcache:" + str(nimcache), "--hints:off", "--verbosity:0",
            "--passC:" + passc, "--passL:" + link + " -fsanitize=" + san,
            "--out:" + str(out / TARGET), str(FUZZ / (TARGET + ".nim"))]


def seed_zip(path, folders):
    """Writes the zip at `path` from (prefix, folder) pairs; returns how many files it holds."""
    n = 0
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for prefix, folder in folders:
            if folder.is_dir():
                for f in sorted(folder.iterdir()):
                    if f.is_file():
                        z.write(f, prefix + "-" + f.name)
                        n += 1
    return n


def build(env):
    out = Path(env["OUT"])
    out.mkdir(parents=True, exist_ok=True)
    work = Path(env.get("WORK", "/tmp"))
    done = subprocess.run(nim_command(env, out, work / "nimcache" / TARGET), cwd=ROOT)
    if done.returncode != 0:
        print("build of %s failed" % TARGET, file=sys.stderr)
        return 1
    n = seed_zip(out / (TARGET + "_seed_corpus.zip"),
                 [("corpus", FUZZ / "corpus"), ("crash", FUZZ / "crashes")])
    (out / (TARGET + ".options")).write_text(OPTIONS)
    print("%s: built, %d seed file(s)" % (TARGET, n))
    return 0


def main(argv):
    if len(argv) != 2 or argv[1] != "build":
        print(__doc__, file=sys.stderr)
        return 2
    if not os.environ.get("OUT"):
        print("OUT is not set: this runs inside the ClusterFuzzLite image", file=sys.stderr)
        return 2
    return build(os.environ)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
