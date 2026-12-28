# The image of the short fuzz run of a pull request (the shared workflow
# zystem/ci fuzz-pr-libfuzzer.yml builds it and runs tools/fuzz.py in it with
# the repository mounted at /src): clang 18 with the libFuzzer runtime, python3
# and Nim. The base image is pinned by digest (ubuntu:24.04).
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates clang libclang-rt-18-dev python3 gcc libc6-dev \
    && rm -rf /var/lib/apt/lists/*

# Nim 2.4.2 from the mirror of the official Debian image (github.com/zystem/nim-pkg),
# by digest. nim-lang.org is not used: it answered 522 on 2026-12-25. Renovate moves the tag and the digest.
COPY --from=ghcr.io/zystem/nim-upstream:2.4.4@sha256:b1a122dab489df93c0d16aaf3875933f756f8241e3e4932296d7727b26b0a127 /opt/nim /opt/nim
ENV PATH=/opt/nim/bin:$PATH
