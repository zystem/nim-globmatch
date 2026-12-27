"""Put Nim from the mirror image on the runner: usage ci_nim.py IMAGE DIR.

IMAGE is a reference by tag and digest of ghcr.io/zystem/nim-upstream (the
official Debian image of Nim, mirrored; nim-lang.org is not downloaded from).
The /opt/nim folder of the image is copied to DIR, and DIR/bin is added to the
PATH of the following steps (the file named by GITHUB_PATH, when it is set).
Prints the version of the compiler it installed. Exit 1 when a step fails.
"""
import os
import subprocess
import sys


def run(argv):
    return subprocess.run(argv, check=True, capture_output=True, text=True).stdout


def main(argv):
    if len(argv) != 3 or "@sha256:" not in argv[1]:
        print(__doc__, file=sys.stderr)
        return 2
    image, dest = argv[1], os.path.abspath(argv[2])
    if os.path.exists(dest):
        print(f"{dest} exists already", file=sys.stderr)
        return 1
    try:
        cid = run(["docker", "create", "--", image]).strip()
        try:
            run(["docker", "cp", "--", f"{cid}:/opt/nim", dest])
        finally:
            run(["docker", "rm", "--", cid])
        print(run([os.path.join(dest, "bin", "nim"), "--version"]).splitlines()[0])
    except (OSError, subprocess.CalledProcessError) as e:
        print(f"cannot install Nim from {image}: {e}\n{getattr(e, 'stderr', '')}", file=sys.stderr)
        return 1
    path_file = os.environ.get("GITHUB_PATH")
    if path_file:
        with open(path_file, "a", encoding="utf-8") as f:
            f.write(os.path.join(dest, "bin") + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
