# syntax=docker/dockerfile:1.6
# open62541 (C) OPC UA client and server of the Pk-IOTA interoperability
# test (testbeds/interop): pkiota_ua_c, on open62541 v1.5.10 with OpenSSL.
# Base images pinned by digest (2026-11-20).
#
#   docker build -t loriringhio97/open62541:v1 testbeds/images/open62541
ARG BUILD_IMAGE=debian:bookworm@sha256:268fb24c39bca92d326dd83ea3abebe4a3f7751c804ffef23bb6d857dd343ff8
ARG RUN_IMAGE=debian:bookworm-slim@sha256:734a72b3d6142a71993b4bc580ca01d8ca687f77a2c422d96a961d3376b179bc
FROM ${BUILD_IMAGE} AS build
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential cmake git ca-certificates libssl-dev python3 \
    && rm -rf /var/lib/apt/lists/*
ARG OPEN62541_REF=v1.5.10
RUN git clone --depth 1 --branch "${OPEN62541_REF}" https://github.com/open62541/open62541.git /src \
    && cmake -S /src -B /build -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
        -DUA_ENABLE_ENCRYPTION=OPENSSL -DUA_NAMESPACE_ZERO=REDUCED -DUA_BUILD_EXAMPLES=OFF \
        -DUA_ENABLE_DISCOVERY_MULTICAST=OFF \
    && cmake --build /build -j4 \
    && cmake --install /build --prefix /usr/local
COPY pkiota_ua_c.c /pkiota_ua_c.c
RUN gcc -O2 -Wall -o /usr/local/bin/pkiota_ua_c /pkiota_ua_c.c -I/usr/local/include \
        -L/usr/local/lib -lopen62541 -lssl -lcrypto -lpthread -lm

FROM ${RUN_IMAGE}
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends libssl3 iproute2 iputils-ping procps openssl ca-certificates \
        tcpdump ethtool \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /usr/local/bin/pkiota_ua_c /usr/local/bin/pkiota_ua_c
CMD ["/bin/bash"]
