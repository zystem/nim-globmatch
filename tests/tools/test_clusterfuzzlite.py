"""Tests of tools/clusterfuzzlite.py: the compiler command, the seed zip and the options.

usage: python3 -I tests/tools/test_clusterfuzzlite.py [junit.xml]   (default build/junit-cflite.xml)
"""
import importlib.util
import pathlib
import sys
import tempfile
import time
import unittest
import xml.etree.ElementTree as ET
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
spec = importlib.util.spec_from_file_location("clusterfuzzlite", ROOT / "tools" / "clusterfuzzlite.py")
cfl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cfl)

ENV = {"SANITIZER": "address", "CC": "clang-x", "CFLAGS": "-O1 -fsanitize-coverage=trace-pc-guard",
       "LIB_FUZZING_ENGINE": "-fsanitize=fuzzer"}


class Command(unittest.TestCase):
    def test_address_command(self):
        cmd = cfl.nim_command(ENV, pathlib.Path("/out"), pathlib.Path("/work/nimcache"))
        self.assertEqual(cmd[:2], ["nim", "c"])
        self.assertIn("--clang.exe:clang-x", cmd)
        self.assertIn("--passC:-O1 -fsanitize-coverage=trace-pc-guard -fsanitize=address", cmd)
        self.assertIn("--passL:-fsanitize=fuzzer -fsanitize=address", cmd)
        self.assertIn("--out:/out/fuzz_match", cmd)
        self.assertEqual(cmd[-1], str(ROOT / "tests" / "fuzz" / "fuzz_match.nim"))

    def test_undefined_does_not_recover(self):
        cmd = cfl.nim_command(dict(ENV, SANITIZER="undefined"), pathlib.Path("/out"), pathlib.Path("/w"))
        self.assertTrue(any(a.startswith("--passC:") and a.endswith("-fsanitize=undefined -fno-sanitize-recover=undefined")
                            for a in cmd))

    def test_same_build_options_as_fuzz_py(self):
        source = (ROOT / "tools" / "fuzz.py").read_text()
        cmd = cfl.nim_command(ENV, pathlib.Path("/out"), pathlib.Path("/w"))
        for flag in ("--mm:orc", "-d:useMalloc", "-d:danger", "--panics:on", "--noMain:on"):
            self.assertIn('"' + flag + '"', source)
            self.assertIn(flag, cmd)

    def test_other_sanitizers_are_refused(self):
        with self.assertRaises(ValueError):
            cfl.sanitizer_flag("memory")

    def test_options_are_the_limits_of_fuzz_py(self):
        source = (ROOT / "tools" / "fuzz.py").read_text()
        self.assertIn('"-max_len=512"', source)
        self.assertIn('"-timeout=5"', source)
        self.assertIn("max_len = 512", cfl.OPTIONS)
        self.assertIn("timeout = 5", cfl.OPTIONS)


class Seeds(unittest.TestCase):
    def test_zip_holds_both_folders_and_skips_a_missing_one(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = pathlib.Path(tmp)
            (tmp / "c").mkdir()
            (tmp / "c" / "a").write_bytes(b"1")
            (tmp / "c" / "b").write_bytes(b"22")
            (tmp / "x").mkdir()
            (tmp / "x" / "a").write_bytes(b"3")
            z = tmp / "s.zip"
            n = cfl.seed_zip(z, [("corpus", tmp / "c"), ("crash", tmp / "x"), ("none", tmp / "nope")])
            self.assertEqual(n, 3)
            with zipfile.ZipFile(z) as zf:
                self.assertEqual(sorted(zf.namelist()), ["corpus-a", "corpus-b", "crash-a"])

    def test_the_repository_seeds_and_crashes_are_found(self):
        with tempfile.TemporaryDirectory() as tmp:
            n = cfl.seed_zip(pathlib.Path(tmp) / "s.zip",
                             [("corpus", cfl.FUZZ / "corpus"), ("crash", cfl.FUZZ / "crashes")])
            files = [p for d in ("corpus", "crashes") for p in (cfl.FUZZ / d).iterdir() if p.is_file()]
            self.assertEqual(n, len(files))
            self.assertGreater(n, 10)


class Junit(unittest.TestResult):
    def __init__(self):
        super().__init__()
        self.cases = []

    def startTest(self, test):
        super().startTest(test)
        self.t0 = time.monotonic()

    def stopTest(self, test):
        super().stopTest(test)
        self.cases.append((test, time.monotonic() - self.t0))


def main(argv):
    out = pathlib.Path(argv[1] if len(argv) > 1 else ROOT / "build" / "junit-cflite.xml")
    result = Junit()
    loader = unittest.defaultTestLoader
    for case in (Command, Seeds):
        loader.loadTestsFromTestCase(case).run(result)
    bad = {t.id(): m for t, m in result.failures + result.errors}
    suite = ET.Element("testsuite", name="clusterfuzzlite", tests=str(len(result.cases)),
                       failures=str(len(bad)), errors="0", skipped="0")
    for test, secs in result.cases:
        case = ET.SubElement(suite, "testcase", name=test.id().split(".")[-1],
                             classname=test.id().split(".")[-2], time=f"{secs:.3f}")
        if test.id() in bad:
            ET.SubElement(case, "failure", message="failed").text = bad[test.id()]
    out.parent.mkdir(parents=True, exist_ok=True)
    root = ET.Element("testsuites")
    root.append(suite)
    ET.ElementTree(root).write(out, encoding="utf-8", xml_declaration=True)
    print(f"{len(result.cases)} cases, {len(bad)} failed")
    return 1 if bad or result.skipped else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
