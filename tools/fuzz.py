"""Build and run the libFuzzer target of globmatch.

usage: fuzz.py --seconds N [--corpus DIR] [--crashes DIR] [--cache DIR] [--junit FILE]

The same four flags in every repository. Builds tests/fuzz/fuzz_match.nim
through C with clang (-fsanitize=fuzzer,address,undefined) and fuzzes it for
N seconds.

  --corpus DIR   a folder that outlives the run: DIR/fuzz_match/ holds the
                 corpus. When it is empty, the seeds of tests/fuzz/corpus are
                 copied in. At the end it is merged (libFuzzer -merge=1), so
                 it does not grow without end. Default: build/fuzz-corpus.
  --crashes DIR  each failing input is written to DIR/fuzz_match/. The saved
                 crashes (tests/fuzz/crashes) and the seeds are replayed
                 first. Default: build/fuzz-crashes.
  --cache DIR    a folder that outlives the run but may be wiped at any
                 time: the Nim compiler's cache (nimcache) goes here, nowhere
                 else. A wiped cache only makes the next build slower. The
                 package has no dependency to fetch. Default: build/cache.
  --junit FILE   one test case for the target, with the properties
                 seconds_requested, seconds_measured, execs, corpus_files.
                 Default: build/junit-fuzz.xml.

The exit code is the verdict: 0 only when nothing crashed and the target
measured at least 90 % of the seconds asked. No network, no secret. Stops
when vm.mmap_rnd_bits is above 28 (an AddressSanitizer binary of an old
libasan then crashes at start). Never switches a sanitizer or a check off; a
crash input must be mended in the code and added to tests/fuzz/crashes/.
"""
import argparse
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
SAN = "-fsanitize=fuzzer,address,undefined"
TARGET = "fuzz_match"
MIN_SHARE = 0.9
MAX_MMAP_RND_BITS = 28


def check_mmap_rnd_bits() -> None:
    path = pathlib.Path("/proc/sys/vm/mmap_rnd_bits")
    try:
        bits = int(path.read_text())
    except (OSError, ValueError):
        return  # not Linux, or not readable: nothing to check here
    if bits > MAX_MMAP_RND_BITS:
        sys.exit(f"vm.mmap_rnd_bits is {bits}, above {MAX_MMAP_RND_BITS}: an "
                 "AddressSanitizer binary can crash at start; the owner of "
                 "the machine sets it to 28")


def build(binary: pathlib.Path, cache: pathlib.Path) -> None:
    subprocess.run(
        ["nim", "c", "--cc:clang", "--mm:orc", "-d:useMalloc", "-d:nosignalhandler",
         "--noMain:on", "--debugger:native", "-d:danger", "--panics:on",
         "-t:" + SAN, "-l:" + SAN,
         "--nimcache:" + str(cache / "nimcache"),
         "--path:" + str(ROOT / "src"), "--hints:off",
         "--out:" + str(binary), str(ROOT / "tests" / "fuzz" / "fuzz_match.nim")],
        check=True)


def count_execs(output: str) -> int:
    """The number of runs libFuzzer reports. A clean end prints "Done N runs";
    a crash or a timeout ends the process before that line, so the last status
    line ("#N<TAB>NEW ...") is the count."""
    done = re.findall(r"^Done (\d+) runs", output, re.MULTILINE)
    if done:
        return int(done[-1])
    status = re.findall(r"^#(\d+)\t", output, re.MULTILINE)
    return int(status[-1]) if status else 0


def count_files(folder: pathlib.Path) -> int:
    return sum(1 for p in folder.iterdir() if p.is_file())


def report(path: pathlib.Path, requested: int, measured: float, code: int,
           execs: int, corpus_files: int, crashes: list, reason: str) -> None:
    failed = bool(reason)
    suite = ET.Element("testsuite", name="fuzz", tests="1",
                       failures=str(1 if failed else 0), errors="0",
                       skipped="0", time=f"{measured:.1f}")
    case = ET.SubElement(suite, "testcase", name=TARGET, classname="fuzz",
                         time=f"{measured:.1f}")
    props = ET.SubElement(case, "properties")
    for name, value in (("seconds_requested", requested),
                        ("seconds_measured", f"{measured:.1f}"),
                        ("execs", execs), ("corpus_files", corpus_files)):
        ET.SubElement(props, "property", name=name, value=str(value))
    if failed:
        f = ET.SubElement(case, "failure", message=reason)
        f.text = "\n".join(str(c) for c in crashes)
    root = ET.Element("testsuites")
    root.append(suite)
    path.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def merge(binary: pathlib.Path, corpus: pathlib.Path) -> None:
    """Keep in `corpus` only the inputs that add coverage."""
    with tempfile.TemporaryDirectory(dir=corpus.parent) as tmp:
        small = pathlib.Path(tmp) / "merged"
        small.mkdir()
        subprocess.run([str(binary), "-merge=1", "-max_len=512", "-timeout=5",
                        str(small), str(corpus)], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if count_files(small) == 0:
            return  # a merge that kept nothing is not trusted: keep the corpus
        for old in corpus.iterdir():
            if old.is_file():
                old.unlink()
        for new in small.iterdir():
            shutil.copy(new, corpus / new.name)


def main(argv: list) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--seconds", type=int, required=True)
    p.add_argument("--corpus", type=pathlib.Path, default=BUILD / "fuzz-corpus")
    p.add_argument("--crashes", type=pathlib.Path,
                   default=BUILD / "fuzz-crashes")
    p.add_argument("--cache", type=pathlib.Path, default=BUILD / "cache")
    p.add_argument("--junit", type=pathlib.Path,
                   default=BUILD / "junit-fuzz.xml")
    a = p.parse_args(argv[1:])
    if a.seconds < 1:
        p.error("--seconds must be at least 1")
    check_mmap_rnd_bits()
    BUILD.mkdir(exist_ok=True)
    binary = BUILD / TARGET
    a.cache.mkdir(parents=True, exist_ok=True)
    build(binary, a.cache)
    corpus = a.corpus / TARGET
    crashes_out = a.crashes / TARGET
    corpus.mkdir(parents=True, exist_ok=True)
    seeds = ROOT / "tests" / "fuzz" / "corpus"
    if count_files(corpus) == 0:
        for seed in seeds.iterdir():
            shutil.copy(seed, corpus / seed.name)
    shutil.rmtree(crashes_out, ignore_errors=True)
    crashes_out.mkdir(parents=True)
    saved = ROOT / "tests" / "fuzz" / "crashes"
    args = [str(binary), f"-max_total_time={a.seconds}", "-max_len=512",
            "-timeout=5", f"-artifact_prefix={crashes_out}/", str(corpus)]
    if saved.is_dir():
        args.append(str(saved))  # replayed with the corpus, never written to
    t0 = time.monotonic()
    run = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         text=True)
    measured = time.monotonic() - t0
    sys.stdout.write(run.stdout[-4000:])
    execs = count_execs(run.stdout)
    crashes = sorted(crashes_out.iterdir())
    reason = ""
    if run.returncode != 0 or crashes:
        reason = f"exit code {run.returncode}, {len(crashes)} crash files"
    elif measured < MIN_SHARE * a.seconds:
        reason = (f"measured {measured:.1f} s, under "
                  f"{MIN_SHARE:.0%} of {a.seconds} s")
    if not reason:
        merge(binary, corpus)
    corpus_files = count_files(corpus)
    report(a.junit, a.seconds, measured, run.returncode, execs, corpus_files,
           crashes, reason)
    print(f"fuzz: {execs} runs in {measured:.0f} s of {a.seconds} s, "
          f"exit {run.returncode}, {len(crashes)} crash files, "
          f"{corpus_files} corpus files")
    if reason:
        print(f"fuzz: failed: {reason}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
