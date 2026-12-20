"""Tests of tools/fuzz.py: how the number of runs is read from libFuzzer's text.

usage: python3 -I tests/tools/test_fuzz.py [junit.xml]   (default build/junit-tools.xml)
"""
import importlib.util
import pathlib
import sys
import time
import unittest
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
spec = importlib.util.spec_from_file_location("fuzz", ROOT / "tools" / "fuzz.py")
fuzz = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fuzz)

CLEAN = "#2\tINITED cov: 5 ft: 6\n#4096\tNEW cov: 9\nDone 5000 runs in 3 second(s)\n"
CRASH = ("#2\tINITED cov: 5 ft: 6\n#8192\tNEW cov: 9 ft: 12 corp: 3/20b\n"
         "#16384\tREDUCE cov: 9\nALARM: working on the last Unit for 6 seconds\n")


class CountExecs(unittest.TestCase):
    def test_clean_end_uses_done_line(self):
        self.assertEqual(fuzz.count_execs(CLEAN), 5000)

    def test_crash_uses_last_status_line(self):
        self.assertEqual(fuzz.count_execs(CRASH), 16384)

    def test_nothing_printed_is_zero(self):
        self.assertEqual(fuzz.count_execs("INFO: Seed: 1\n"), 0)

    def test_a_hash_inside_a_line_is_not_a_status(self):
        self.assertEqual(fuzz.count_execs("  x #99\tNEW\n"), 0)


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
    out = pathlib.Path(argv[1] if len(argv) > 1 else ROOT / "build" / "junit-tools.xml")
    result = Junit()
    unittest.defaultTestLoader.loadTestsFromTestCase(CountExecs).run(result)
    bad = {t.id(): m for t, m in result.failures + result.errors}
    suite = ET.Element("testsuite", name="tools", tests=str(len(result.cases)),
                       failures=str(len(bad)), errors="0", skipped="0")
    for test, secs in result.cases:
        case = ET.SubElement(suite, "testcase", name=test.id().split(".")[-1],
                             classname="fuzz", time=f"{secs:.3f}")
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
