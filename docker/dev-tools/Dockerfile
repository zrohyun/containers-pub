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
# GNOME-like look (applied per user by /usr/local/bin/desk-look) and the browsers people expect.
# Chrome/Edge run unprivileged like the image's Chromium: no user-namespace sandbox, so the
# flags match the webtop chromium wrapper; keyring prompt and first-run wizards are skipped.
ARG BROWSER_FLAGS="--no-sandbox --test-type --password-store=basic --no-first-run"
RUN set -eux; \
    install -d -m 0755 /etc/apt/keyrings; \
    curl -fsSL https://dl.google.com/linux/linux_signing_key.pub -o /etc/apt/keyrings/google-chrome.asc; \
    curl -fsSL https://packages.microsoft.com/keys/microsoft.asc -o /etc/apt/keyrings/microsoft.asc; \
    echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.asc] https://dl.google.com/linux/chrome/deb/ stable main" > /etc/apt/sources.list.d/google-chrome.list; \
    echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/microsoft.asc] https://packages.microsoft.com/repos/edge stable main" > /etc/apt/sources.list.d/microsoft-edge.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends yaru-theme-gtk yaru-theme-icon plank x11vnc google-chrome-stable microsoft-edge-stable; \
    rm -rf /var/lib/apt/lists/*; \
    for f in google-chrome.desktop com.google.Chrome.desktop microsoft-edge.desktop com.microsoft.Edge.desktop; do \
      [ -f "/usr/share/applications/$f" ] || continue; \
      sed -i -E "s#^Exec=(/usr/bin/(google-chrome-stable|microsoft-edge-stable))#Exec=\\1 ${BROWSER_FLAGS}#" "/usr/share/applications/$f"; \
      install -D -m 0644 "/usr/share/applications/$f" "/usr/local/share/applications/$f"; \
    done; \
    printf '#!/bin/sh\nexec /usr/bin/google-chrome-stable %s "$@"\n' "${BROWSER_FLAGS}" > /usr/local/bin/chrome; \
    printf '#!/bin/sh\nexec /usr/bin/microsoft-edge-stable %s "$@"\n' "${BROWSER_FLAGS}" > /usr/local/bin/edge; \
    chmod 0755 /usr/local/bin/chrome /usr/local/bin/edge; \
    sed 's/^Icon=org.xfce.thunar$/Icon=system-file-manager/' /usr/share/applications/thunar.desktop > /usr/local/share/applications/thunar.desktop; \
    google-chrome-stable --version; microsoft-edge-stable --version
# Tailscale for an optional tailnet identity of the desk container itself (svc-tailscale, TS_ENABLE=true).
# Static release tarball, checksum-verified; bump both args together.
ARG TAILSCALE_VERSION=1.106.6
ARG TAILSCALE_SHA256=c5913f5e0ffe507759df6bdc318c6668b808dd798dd48ccdb085403c3b702eb7
RUN set -eux; f="tailscale_${TAILSCALE_VERSION}_amd64.tgz"; cd /tmp; \
    curl -fsSLO "https://pkgs.tailscale.com/stable/${f}"; \
    echo "${TAILSCALE_SHA256}  ${f}" | sha256sum -c -; \
    tar -xzf "${f}"; install -m 0755 "tailscale_${TAILSCALE_VERSION}_amd64/tailscale" "tailscale_${TAILSCALE_VERSION}_amd64/tailscaled" /usr/local/bin/; \
    rm -rf /tmp/tailscale_*; tailscale version
ENV GTK_IM_MODULE=fcitx \
    QT_IM_MODULE=fcitx \
    XMODIFIERS=@im=fcitx
# s6 longruns: `paseo daemon run` (PASEO_ENABLE=true), an x11vnc view of :1 (VNC_ENABLE=true) and
# tailscaled (TS_ENABLE=true), plus fcitx5 / desk-look XDG autostart and a fixed-width "monospace".
COPY rootfs/etc/ /etc/
# Seeds a default us+hangul fcitx5 profile in /config on first boot.
COPY --chmod=0755 rootfs/custom-cont-init.d/ /custom-cont-init.d/
