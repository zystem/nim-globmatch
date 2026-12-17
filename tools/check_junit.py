"""Check a JUnit XML report: usage check_junit.py FILE MIN_TESTS.

Fails (exit 1) when the file is missing, is not closed (not valid XML),
has fewer than MIN_TESTS test cases, or has a failure, an error or a skipped case.
The exit code of the test program is checked by the caller as well.
"""
import sys
import xml.etree.ElementTree as ET


def main(argv):
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    path, min_tests = argv[1], int(argv[2])
    try:
        root = ET.parse(path).getroot()
    except (OSError, ET.ParseError) as e:
        print(f"{path}: cannot read the report: {e}", file=sys.stderr)
        return 1
    cases = list(root.iter("testcase"))
    bad = [c for c in cases if c.find("failure") is not None
           or c.find("error") is not None or c.find("skipped") is not None]
    for c in bad:
        print(f"not passed: {c.get('name')}", file=sys.stderr)
    print(f"{path}: {len(cases)} test cases, {len(bad)} not passed")
    if len(cases) < min_tests:
        print(f"expected at least {min_tests} test cases", file=sys.stderr)
        return 1
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
