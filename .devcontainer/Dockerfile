FROM mcr.microsoft.com/devcontainers/base:bookworm

ARG XRAY_VERSION=latest

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        iproute2 \
        jq \
        openssl \
        procps \
        unzip \
        wget \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/install-xray.sh /usr/local/share/g2ray/install-xray.sh
COPY scripts/start-g2ray.sh /usr/local/share/g2ray/start-g2ray.sh
COPY scripts/print-config.sh /usr/local/share/g2ray/print-config.sh
COPY scripts/status.sh /usr/local/share/g2ray/status.sh

RUN chmod +x /usr/local/share/g2ray/*.sh \
    && /usr/local/share/g2ray/install-xray.sh "${XRAY_VERSION}" \
    && ln -sf /usr/local/share/g2ray/print-config.sh /usr/local/bin/g2ray-config \
    && ln -sf /usr/local/share/g2ray/status.sh /usr/local/bin/g2ray-status
