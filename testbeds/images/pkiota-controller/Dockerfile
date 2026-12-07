# syntax=docker/dockerfile:1.6
# Pk-IOTA controller (controller/) for the Kathara labs: the Go controller
# with its web GUI, plus the tools the lab startups use (PKI, curl, iproute2).
# Replaces the old controller container (ricbacca/kathara_go + `go run`).
#
#   docker build -f testbeds/images/pkiota-controller/Dockerfile \
#       -t loriringhio97/pkiota-controller:v1 .
#
# Build context: the repository root.
# Go toolchain pinned by digest (the build used for the paper results).
FROM --platform=$BUILDPLATFORM golang:1.25-bookworm@sha256:3b4a11519ad929d1e1d261a12cff056f0c85b735253d7d861346b9c6f8b36437 AS build

ARG TARGETOS
ARG TARGETARCH

WORKDIR /src
COPY controller/go.mod controller/go.sum ./
RUN go mod download
COPY controller/ ./
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH \
    go build -trimpath -ldflags=-s -o /pkiota-controller ./cmd/pkiota-controller

# Runtime base pinned by digest (Debian 12.15). The controller binary is
# reproducible bit for bit; the apt layer below is not (package versions and
# timestamps of the build day).
FROM debian:bookworm-slim@sha256:99c0b25c46d0214d5a2091092e7908907dcaecd6a962cde0ac700acee222b6f3

ARG DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        iproute2 \
        iputils-ping \
        jq \
        net-tools \
        openssl \
        procps \
        tcpdump \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY --from=build /pkiota-controller /usr/local/bin/pkiota-controller
COPY controller/pki.sh /usr/local/bin/pkiota-pki

WORKDIR /root

EXPOSE 3333

CMD ["/bin/bash"]
