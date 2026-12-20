"""Check the Developer Certificate of Origin sign-off: usage dco.py RANGE.

RANGE is a git revision range such as origin/main..HEAD. Every commit in it
(merge commits are skipped) must have a line "Signed-off-by: Name <email>"
whose email is the author's or the committer's. Commits made by Dependabot or
Renovate are exempt (a bot cannot certify anything): the exemption is printed.
Exit code 0 when all commits pass, 1 when one does not, 2 on a usage error.
"""
import re
import subprocess
import sys

SIGNOFF = re.compile(r"^Signed-off-by: .+ <([^<>\s]+)>\s*$", re.MULTILINE)
BOTS = {"dependabot[bot]", "renovate[bot]"}


def commits(rev_range):
    """Yield (sha, author name, author email, committer email, message)."""
    out = subprocess.run(
        ["git", "log", "--no-merges", "-z", "--format=%H%x1f%an%x1f%ae%x1f%ce%x1f%B",
         rev_range, "--"],
        check=True, capture_output=True, text=True).stdout
    for rec in out.split("\0"):
        rec = rec.strip("\n")
        if rec:
            sha, an, ae, ce, msg = rec.split("\x1f", 4)
            yield sha, an, ae, ce, msg


def main(argv):
    if len(argv) != 2 or argv[1].startswith("-"):
        print(__doc__, file=sys.stderr)
        return 2
    bad = checked = exempt = 0
    try:
        found = list(commits(argv[1]))
    except subprocess.CalledProcessError as e:
        print(f"git log failed for {argv[1]!r} (exit {e.returncode})", file=sys.stderr)
        return 2
    for sha, an, ae, ce, msg in found:
        checked += 1
        if an in BOTS:
            exempt += 1
            print(f"{sha[:10]}: exempt, made by {an}")
            continue
        emails = {m.lower() for m in SIGNOFF.findall(msg)}
        if not emails & {ae.lower(), ce.lower()}:
            bad += 1
            print(f"{sha[:10]}: no Signed-off-by with the author's or committer's "
                  f"email (use git commit -s)", file=sys.stderr)
    print(f"{checked} commits checked, {exempt} exempt, {bad} without a sign-off")
    if checked == 0:
        print("no commits in the range", file=sys.stderr)
        return 1
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
