# syntax=docker/dockerfile:1.6
# Local ledgers of the Pk-IOTA Kathara labs, free and reset at every start:
# anvil (EVM, PkIotaRegistry) and iota-localnet (IOTA L1, pkiota::registry),
# with the administrator tools (cast/forge, iota client) and the network
# tools Kathara startups need. Caches of solc and of the IOTA framework are
# warmed at build time.
#
#   docker build -f testbeds/images/pkiota-ledger/Dockerfile \
#       -t loriringhio97/pkiota-ledger:v1 .        (repository root)
# Base images pinned by digest: the versions the paper results were produced
# with (forge/anvil/cast 1.5.1-stable b0a9dd9, iota 1.34.1-rc-c96a8a29b5e0).
ARG FOUNDRY_IMAGE=ghcr.io/foundry-rs/foundry:stable@sha256:043752653d5be351c71709091b3db97c4421c907eb40ea294195e7f532aadf46
ARG IOTA_IMAGE=iotaledger/iota-tools:v1.34.1-rc@sha256:414b9cc3b88a09832d4e619a2010f5920b24058a676e4efabffc725f6a22f480
FROM ${FOUNDRY_IMAGE} AS foundry
FROM ${IOTA_IMAGE}

ARG DEBIAN_FRONTEND=noninteractive
USER root

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        git \
        iproute2 \
        iputils-ping \
        jq \
        net-tools \
        procps \
        python3 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY --from=foundry /usr/local/bin/anvil /usr/local/bin/cast /usr/local/bin/forge /usr/local/bin/

COPY IOTA_src/evm /opt/pkiota/evm
COPY IOTA_src/move /opt/pkiota/move
RUN cd /opt/pkiota/evm && forge build --skip test --skip script \
    && cd /opt/pkiota/move/pkiota && iota move build \
    && rm -rf /opt/pkiota/move/pkiota/build

WORKDIR /root

EXPOSE 8545 9000 9123

CMD ["/bin/bash"]
