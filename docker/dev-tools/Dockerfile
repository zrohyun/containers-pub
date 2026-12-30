# syntax=docker/dockerfile:1.7
# Shared dev-tools layer for AI-agent workspaces.
#
#   target=dev-cli  (BASE=ubuntu:24.04, amd64+arm64)  -> ghcr.io/<owner>/base-dev-cli
#   target=desk     (BASE=linuxserver webtop digest, amd64) -> ghcr.io/<owner>/base-desk
#
# Everything here is public and generic: no personal domains, IPs, tokens or dotfiles.
# Versions are pinned via build args so a rebuild is reproducible; bump them in the
# workflow (or with --build-arg) on purpose, never "latest" at runtime.
ARG BASE=ubuntu:24.04
ARG NODE_IMAGE=node:24-bookworm-slim
ARG UV_IMAGE=ghcr.io/astral-sh/uv:0.14.0

FROM ${NODE_IMAGE} AS node
FROM ${UV_IMAGE} AS uv

# ---------------------------------------------------------------------------
FROM ${BASE} AS tools
ARG GH_VERSION=2.108.0
ARG PASEO_VERSION=0.23.2
ARG CLAUDE_CODE_VERSION=2.1.358
ARG CODEX_VERSION=0.180.0
ARG OPENCODE_VERSION=1.19.6
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    # agent CLIs must not self-update inside an image; bump the build args instead
    DISABLE_AUTOUPDATER=1 \
    CLAUDE_CODE_DISABLE_AUTOUPDATE=1 \
    OPENCODE_DISABLE_AUTOUPDATE=1 \
    NPM_CONFIG_UPDATE_NOTIFIER=false

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl wget git openssh-client gnupg \
      bash zsh tmux vim less jq ripgrep fd-find unzip xz-utils zip \
      build-essential make pkg-config python3 python3-venv \
      procps psmisc iproute2 iputils-ping netcat-openbsd dnsutils \
      sudo locales tzdata tree htop file \
 && rm -rf /var/lib/apt/lists/*

# Node (official binaries from the node image; glibc-compatible with ubuntu >= 24.04)
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm
RUN ln -sf ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -sf ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
 && node --version && npm --version

# uv / uvx
COPY --from=uv /uv /uvx /usr/local/bin/

# gh (release tarball, checksum-verified)
RUN set -eux; arch="${TARGETARCH:-amd64}"; \
    f="gh_${GH_VERSION}_linux_${arch}.tar.gz"; \
    cd /tmp; \
    curl -fsSLO "https://github.com/cli/cli/releases/download/v${GH_VERSION}/${f}"; \
    curl -fsSL "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_checksums.txt" | grep " ${f}\$" | sha256sum -c -; \
    tar -xzf "${f}"; install -m 0755 "gh_${GH_VERSION}_linux_${arch}/bin/gh" /usr/local/bin/gh; \
    rm -rf /tmp/gh_*; gh --version

# Agent CLIs (pinned)
RUN npm install -g --no-audit --no-fund \
      "@getpaseo/cli@${PASEO_VERSION}" \
      "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
      "@openai/codex@${CODEX_VERSION}" \
      "opencode-ai@${OPENCODE_VERSION}" \
 && npm cache clean --force \
 && paseo --version && claude --version && codex --version && opencode --version

COPY rootfs/usr/local/bin/ /usr/local/bin/

# ---------------------------------------------------------------------------
FROM tools AS dev-cli
# Generic non-root user (UID 1000) for headless agent boxes.
RUN if id -u ubuntu >/dev/null 2>&1; then userdel -r ubuntu; fi \
 && useradd -m -u 1000 -s /bin/bash dev \
 && echo 'dev ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/dev && chmod 0440 /etc/sudoers.d/dev
USER dev
WORKDIR /home/dev
CMD ["bash", "-l"]

# ---------------------------------------------------------------------------
FROM tools AS desk
# Korean input + fonts for the Selkies (webtop) desktop.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      fcitx5 fcitx5-hangul fcitx5-config-qt fcitx5-frontend-gtk3 fcitx5-frontend-qt5 \
      im-config fonts-noto-cjk fonts-nanum \
 && rm -rf /var/lib/apt/lists/*
ENV GTK_IM_MODULE=fcitx \
    QT_IM_MODULE=fcitx \
    XMODIFIERS=@im=fcitx
# s6 longrun that starts `paseo daemon run` as abc when PASEO_ENABLE=true,
# plus fcitx5 XDG autostart.
COPY rootfs/etc/ /etc/
# Seeds a default us+hangul fcitx5 profile in /config on first boot.
COPY --chmod=0755 rootfs/custom-cont-init.d/ /custom-cont-init.d/
