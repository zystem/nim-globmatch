# The image that builds the fuzz target of tests/fuzz/ for ClusterFuzzLite (.github/workflows/cflite.yml).
# The base image is pinned by digest. Nim is copied from the mirror of the official Debian image
# (ghcr.io/zystem/nim-upstream, github.com/zystem/nim-pkg), pinned by digest: nim-lang.org is not used,
# it answered 522 on 2026-12-25. Renovate moves the tag and the digest.
FROM gcr.io/oss-fuzz-base/base-builder@sha256:706278fb191c4ef13d1863380754356a7229a2dda98217a2f2cb75a8e930e977
COPY --from=ghcr.io/zystem/nim-upstream:2.4.4@sha256:b1a122dab489df93c0d16aaf3875933f756f8241e3e4932296d7727b26b0a127 /opt/nim /opt/nim
ENV PATH="/opt/nim/bin:${PATH}"
COPY . $SRC/nim-globmatch
WORKDIR $SRC/nim-globmatch
COPY .clusterfuzzlite/build.sh $SRC/
