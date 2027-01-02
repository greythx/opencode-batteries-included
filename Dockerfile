# syntax=docker/dockerfile:1

# Upstream OpenCode, republished with git, Python, Node, a build toolchain,
# `fd` and `mise`. The base image, root user, `/root` paths and `opencode`
# entrypoint are upstream's. The deployment supplies the command and working
# directory. CI passes the version; the default keeps a plain `docker build`
# working.
ARG OPENCODE_VERSION=2.7.0
FROM ghcr.io/anomalyco/opencode:${OPENCODE_VERSION}

# One layer. --no-cache keeps the package index out of the image, so the layer
# holds only installed files.
# Every name below resolves in the Alpine 3.25 main or community index.
# Names stay explicit even when another package also pulls them in.
RUN apk add --no-cache \
      autoconf \
      automake \
      bash \
      build-base \
      ca-certificates \
      cmake \
      coreutils \
      curl \
      diffutils \
      fd \
      file \
      findutils \
      gawk \
      git \
      git-lfs \
      github-cli \
      grep \
      gzip \
      jq \
      libffi-dev \
      libtool \
      linux-headers \
      mise \
      nodejs \
      nodejs-dev \
      npm \
      openssh-client \
      openssl \
      openssl-dev \
      pkgconf \
      py3-pip \
      python3 \
      python3-dev \
      sed \
      sqlite \
      tar \
      tzdata \
      unzip \
      uv \
      xz \
      zip \
      zlib-dev \
      zstd

# Image defaults, so the container needs no compose-supplied environment.
# Secrets stay in the deployment.
ENV HOME=/root \
    PATH=/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    SHELL=/bin/bash \
    npm_config_prefix=/root/.local \
    npm_config_userconfig=/root/.config/npmrc \
    UV_LINK_MODE=copy \
    PIP_BREAK_SYSTEM_PACKAGES=1 \
    GIT_CONFIG_GLOBAL=/root/.config/gitconfig \
    GIT_SSH_COMMAND="ssh -o StrictHostKeyChecking=accept-new" \
    OPENCODE_DISABLE_AUTOUPDATE=1

# nodejs-dev ships the headers node-gyp needs. Alpine builds Node with
# use_prefix_to_find_headers and prefix /usr, so node-gyp finds them itself;
# native addons build offline with a read-only root and no extra env.

# Tools that read $HOME expect the config directory to exist; git also needs
# the parent directory before it can create its config file. Docker fills a
# new empty named volume from these paths, so the volume starts seeded.
RUN mkdir -p /root/.config /root/.ssh && \
    touch /root/.config/gitconfig /root/.config/npmrc && \
    chmod 600 /root/.config/npmrc && \
    chmod 700 /root/.ssh

# Same entrypoint as upstream.
ENTRYPOINT ["opencode"]

# Documentation only. Compose and the README publish this port.
EXPOSE 49374

# No CMD, WORKDIR or HEALTHCHECK: the deployment owns them.
