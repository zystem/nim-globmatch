"""Static analysis of the C that Nim makes of globmatch, with the clang static analyzer.

usage: static.py [--junit FILE]

Nim compiles globmatch to C. This script builds tests/test_globmatch.nim to C
only (nothing is linked), then runs `clang --analyze` on the C file of the
module src/globmatch.nim with the checkers core, unix and security only (the analyzer's default group deadcode is switched off, see below) and reads
the findings from the analyzer's plist output (an XML file), not from its
text. It is analysis of the generated C, not of the Nim source: the analyzer
knows nothing about Nim.

Known noise that is dropped, and counted in the report: the warning
security.insecureAPI.DeprecatedOrUnsafeBufferHandling on `memcpy` and
`memset` (it asks for the optional C11 Annex K functions, which the generated
code and the C library do not have). Nothing else is dropped. The analyzer's
default group deadcode is switched off (-analyzer-disable-checker=deadcode): on the generated C it reports 125 dead stores of
temporaries of the code generator (T1_, k_1, colontmp_), which are no fault.

A canary (tests/static/canary.c, a real null dereference) must be reported;
if it is not, the check fails, because it would be looking at nothing.

Writes a JUnit XML report (default build/junit-static.xml), one case for the
module and one for the canary. Exit 0 only when the module has no finding left
and the canary was found. Needs nim and clang.
"""
import argparse
import json
import pathlib
import plistlib
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
CHECKERS = "core,unix,security"
NOISE_CHECKER = "security.insecureAPI.DeprecatedOrUnsafeBufferHandling"
NOISE_FUNCTIONS = ("memcpy", "memset")


def run(args, **kw):
    return subprocess.run(args, check=True, **kw)


def nim_lib_path() -> pathlib.Path:
    out = run(["nim", "dump", "--dump.format:json", "--hints:off", "."],
              capture_output=True, text=True).stdout
    start = out.index("{")
    return pathlib.Path(json.loads(out[start:])["libpath"])


def analyze(c_file: pathlib.Path, include: pathlib.Path, tmp: pathlib.Path):
    """Return the findings (dicts) the analyzer reports for one C file."""
    plist = tmp / (c_file.name + ".plist")
    subprocess.run(
        ["clang", "--analyze", f"-I{include}",
         "-Xclang", "-analyzer-disable-checker=deadcode",
         "-Xclang", f"-analyzer-checker={CHECKERS}",
         "-Xclang", "-analyzer-output=plist", "-o", str(plist), str(c_file)],
        check=True, capture_output=True, text=True)
    if not plist.exists():
        return []  # clang writes no file when there is no finding
    with plist.open("rb") as f:
        data = plistlib.load(f)
    return [{"checker": d.get("check_name", "?"),
             "message": d.get("description", ""),
             "file": c_file.name,
             "line": d.get("location", {}).get("line", 0)}
            for d in data.get("diagnostics", [])]


def is_noise(finding: dict) -> bool:
    return (finding["checker"] == NOISE_CHECKER and
            any(f"'{name}'" in finding["message"] for name in NOISE_FUNCTIONS))


def case(suite, name, failure=None, props=None):
    c = ET.SubElement(suite, "testcase", name=name, classname="static")
    if props:
        p = ET.SubElement(c, "properties")
        for k, v in props.items():
            ET.SubElement(p, "property", name=k, value=str(v))
    if failure:
        f = ET.SubElement(c, "failure", message=failure.splitlines()[0])
        f.text = failure
    return c


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--junit", type=pathlib.Path,
                    default=ROOT / "build" / "junit-static.xml")
    a = ap.parse_args(argv[1:])
    include = nim_lib_path()
    with tempfile.TemporaryDirectory() as t:
        tmp = pathlib.Path(t)
        cache = tmp / "nimcache"
        run(["nim", "c", "--compileOnly", "--hints:off", f"--nimcache:{cache}",
             "--path:src", f"--out:{tmp / 'x'}", "tests/test_globmatch.nim"],
            cwd=ROOT, stdout=subprocess.DEVNULL)
        files = sorted(p for p in cache.glob("*globmatch.nim.c")
                       if "test_" not in p.name)
        if not files:
            print("no C file of src/globmatch.nim in the nimcache", file=sys.stderr)
            return 1
        found = [f for c in files for f in analyze(c, include, tmp)]
        canary = analyze(ROOT / "tests" / "static" / "canary.c", include, tmp)
    kept = [f for f in found if not is_noise(f)]
    dropped = len(found) - len(kept)
    canary_ok = any(f["checker"].startswith("core.") for f in canary)
    suite = ET.Element("testsuite", name="static", tests="2",
                       failures=str((1 if kept else 0) + (0 if canary_ok else 1)),
                       errors="0", skipped="0")
    detail = "\n".join(f'{f["file"]}:{f["line"]}: {f["checker"]}: {f["message"]}'
                       for f in kept)
    case(suite, "clang static analyzer: generated C of src/globmatch.nim",
         failure=("%d findings\n%s" % (len(kept), detail)) if kept else None,
         props={"c_files": len(files), "findings": len(kept),
                "dropped_known_noise": dropped, "checkers": CHECKERS})
    case(suite, "canary: the analyzer reports a known null dereference",
         failure=None if canary_ok else "the canary was not reported",
         props={"canary_findings": len(canary)})
    root = ET.Element("testsuites")
    root.append(suite)
    a.junit.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(root).write(a.junit, encoding="utf-8", xml_declaration=True)
    print(f"static: {len(files)} C file(s), {len(kept)} findings, "
          f"{dropped} known noise dropped, canary {'found' if canary_ok else 'NOT found'}")
    for line in detail.splitlines():
        print(line, file=sys.stderr)
    return 0 if not kept and canary_ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
