# syntax=docker/dockerfile:1.6
# OPC PLC (Microsoft, on the OPC Foundation UA-.NET Standard stack) as the
# .NET server of the Pk-IOTA interoperability test (testbeds/interop), with
# the network tools Kathara startups need. The base image is pinned by digest.
#
#   docker build -t loriringhio97/opc-plc:v1 testbeds/images/opc-plc
ARG OPCPLC_IMAGE=mcr.microsoft.com/iotedge/opc-plc@sha256:fa926a6fc4a58d77abe034c8483d91e91aa768c5a50ea3f5d86e45b66d955486
FROM ${OPCPLC_IMAGE}
USER root
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
    && apt-get install -y --no-install-recommends iproute2 iputils-ping procps net-tools ethtool \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENTRYPOINT []
CMD ["/bin/bash"]
