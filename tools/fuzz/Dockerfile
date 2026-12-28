# The image of the short fuzz run of a pull request (the shared workflow
# zystem/ci fuzz-pr-libfuzzer.yml builds it and runs tools/fuzz.py in it with
# the repository mounted at /src): clang 18 with the libFuzzer runtime, python3
# and Nim. The base image is pinned by digest (ubuntu:24.04).
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates clang libclang-rt-18-dev python3 gcc libc6-dev \
    && rm -rf /var/lib/apt/lists/*

# Nim 2.4.2 from the mirror of the official Debian image (github.com/zystem/nim-pkg),
# by digest. nim-lang.org is not used: it answered 522 on 2026-12-25. Renovate moves the tag and the digest.
COPY --from=ghcr.io/zystem/nim-upstream:2.4.2@sha256:1ea3d38e4ac7d2ec0ea304c0f8ca923cdcbe3d94953dc93ccac5e3541e28ec73 /opt/nim /opt/nim
ENV PATH=/opt/nim/bin:$PATH
