# The image of the short fuzz run of a pull request (the shared workflow
# zystem/ci fuzz-pr-libfuzzer.yml builds it and runs tools/fuzz.py in it with
# the repository mounted at /src): clang 18 with the libFuzzer runtime, python3
# and Nim. The base image is pinned by digest (ubuntu:24.04).
FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl xz-utils clang libclang-rt-18-dev python3 gcc libc6-dev \
    && rm -rf /var/lib/apt/lists/*

# Nim for glibc, checked against the SHA-256 that nim-lang.org publishes
# (nim-<version>-linux_x64.tar.xz.sha256). Renovate moves NIM_VERSION in one
# pull request; NIM_SHA256 is changed by hand in the same pull request (Renovate
# cannot compute it, so the Docker build fails at sha256sum until it is).
ARG NIM_VERSION=2.4.2
ARG NIM_SHA256=0ee5b16e81852a956d4fddb4aa44b5958c645c992132fa43be45f489573ee325
RUN curl -sSfL -o /tmp/nim.tar.xz "https://nim-lang.org/download/nim-${NIM_VERSION}-linux_x64.tar.xz" \
    && echo "$NIM_SHA256  /tmp/nim.tar.xz" | sha256sum -c - \
    && tar -C /opt -xJf /tmp/nim.tar.xz \
    && rm /tmp/nim.tar.xz \
    && ln -s "/opt/nim-${NIM_VERSION}" /opt/nim
ENV PATH=/opt/nim/bin:$PATH
