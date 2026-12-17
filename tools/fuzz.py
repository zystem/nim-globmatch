"""Build and run the libFuzzer target of globmatch.

usage: fuzz.py SECONDS [CORPUS_DIR]

Builds tests/fuzz/fuzz_match.nim through C with clang
(-fsanitize=fuzzer,address,undefined), runs it for SECONDS on a copy of the
seed corpus (tests/fuzz/corpus) and the saved crashes (tests/fuzz/crashes),
and writes a JUnit XML report to build/junit-fuzz.xml. The exit code is the
verdict: 0 only when the run ended without a crash and the report says so.
Never switches a sanitizer or a check off; a crash input is copied to
build/fuzz-crashes/ and must be mended in the code and added to
tests/fuzz/crashes/.
"""
import pathlib
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
SAN = "-fsanitize=fuzzer,address,undefined"


def build(binary: pathlib.Path) -> None:
    subprocess.run(
        ["nim", "c", "--cc:clang", "--mm:orc", "-d:useMalloc", "-d:nosignalhandler",
         "--noMain:on", "--debugger:native", "-d:danger", "--panics:on",
         "-t:" + SAN, "-l:" + SAN,
         "--nimcache:" + str(BUILD / "nimcache" / "fuzz"),
         "--path:" + str(ROOT / "src"), "--hints:off",
         "--out:" + str(binary), str(ROOT / "tests" / "fuzz" / "fuzz_match.nim")],
        check=True)


def report(path: pathlib.Path, seconds: int, elapsed: float, code: int,
           runs: int, crashes: list) -> None:
    suite = ET.Element("testsuite", name="fuzz", tests="1",
                       failures=str(1 if code != 0 or crashes else 0),
                       time=f"{elapsed:.1f}")
    case = ET.SubElement(suite, "testcase", name="fuzz_match",
                         time=f"{elapsed:.1f}")
    case.set("classname", f"fuzz.{runs}_runs_in_{elapsed:.0f}_of_{seconds}_s")
    if code != 0 or crashes:
        f = ET.SubElement(case, "failure", message=f"exit code {code}")
        f.text = "\n".join(str(c) for c in crashes)
    root = ET.Element("testsuites")
    root.append(suite)
    path.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def main(argv: list) -> int:
    if len(argv) not in (2, 3):
        print(__doc__, file=sys.stderr)
        return 2
    seconds = int(argv[1])
    corpus = pathlib.Path(argv[2]) if len(argv) == 3 else BUILD / "fuzz-corpus"
    BUILD.mkdir(exist_ok=True)
    binary = BUILD / "fuzz_match"
    build(binary)
    corpus.mkdir(parents=True, exist_ok=True)
    for seed in (ROOT / "tests" / "fuzz" / "corpus").iterdir():
        shutil.copy(seed, corpus / seed.name)
    crashes_dir = ROOT / "tests" / "fuzz" / "crashes"
    out_dir = BUILD / "fuzz-crashes"
    shutil.rmtree(out_dir, ignore_errors=True)
    out_dir.mkdir()
    args = [str(binary), f"-max_total_time={seconds}", "-max_len=512",
            "-timeout=5", f"-artifact_prefix={out_dir}/", str(corpus)]
    if crashes_dir.is_dir():
        args.append(str(crashes_dir))
    t0 = time.monotonic()
    p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True)
    elapsed = time.monotonic() - t0
    sys.stdout.write(p.stdout[-4000:])
    m = re.findall(r"Done (\d+) runs", p.stdout)
    runs = int(m[-1]) if m else 0
    crashes = sorted(out_dir.iterdir())
    report(BUILD / "junit-fuzz.xml", seconds, elapsed, p.returncode, runs, crashes)
    print(f"fuzz: {runs} runs in {elapsed:.0f} s of {seconds} s, "
          f"exit {p.returncode}, {len(crashes)} crash files")
    return 1 if p.returncode != 0 or crashes else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
