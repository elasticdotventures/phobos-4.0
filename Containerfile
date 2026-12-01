# syntax=docker/dockerfile:1
# Phobos dev / test / dist container — all uv, all podman.
#
# Targets:
#   podman build --target dev   -t phobos-dev   .    # dev env (source + deps)
#   podman build --target test  -t phobos-test  .    # + Blender 5.3.0 headless
#   podman build --target dist  -t phobos-dist  .    # produces dist/phobos_4.zip
#
# phobos-dev is what every `just` recipe runs inside.

ARG PYTHON_VERSION=3.13
ARG BLENDER_VERSION=5.3.0

# ─── Base: uv + Python ──────────────────────────────────────────────────────
FROM ghcr.io/astral-sh/uv:python${PYTHON_VERSION}-bookworm-slim AS base
ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    UV_LINK_MODE=copy \
    UV_COMPILE_BYTECODE=1

# ─── System libs (Blender runtime + git + curl) ─────────────────────────────
FROM base AS sys
RUN apt-get update && apt-get install -y --no-install-recommends \
        git ca-certificates wget curl unzip xz-utils \
        libgl1 libx11-6 libxi6 libxxf86vm1 libxrender1 \
        libxfixes3 libxrandr2 libxtst6 libxcomposite1 \
        libxdamage1 libglu1-mesa libgomp1 \
        libxkbcommon0 libxkbcommon-x11-0 \
        libxcb-cursor0 libxcb-dri2-0 libxcb-dri3-0 libxcb-glx0 \
        libxcb-present0 libxcb-randr0 libxcb-render0 libxcb-render-util0 \
        libxcb-shape0 libxcb-shm0 libxcb-sync1 libxcb-xfixes0 libxcb-xkb1 \
        libfontconfig1 libfreetype6 libharfbuzz0b libgraphite2-3 \
        libsqlite3-0 \
        libwayland-client0 libwayland-cursor0 libwayland-egl1 libwayland-server0 \
        libegl1 libgles2 libglvnd0 libglx0 \
        libxext6 libxinerama1 libxshmfence1 \
        libsm6 libice6 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app

# ─── Dev: project metadata + dependency cache (changes rarely) ──────────────
FROM sys AS dev
# Copy only what uv needs to resolve the lockfile — caches well.
COPY pyproject.toml uv.lock README.md LICENSE ./
RUN uv sync --frozen --group dev

# Source — these change often; keep below the lockfile layer.
COPY src ./src
COPY bl_ext ./bl_ext
COPY templates_py ./templates_py
COPY models ./models
COPY docs ./docs
COPY tests ./tests
COPY build_extension.py ./
COPY scripts ./scripts
COPY Containerfile ./
RUN uv sync --frozen --group dev

# ─── Test: dev + Blender 5.3.0 headless (Linux x64) ────────────────────────
FROM dev AS test
ARG BLENDER_VERSION
ENV BLENDER_VERSION=${BLENDER_VERSION} \
    BLENDER_EXECUTABLE=/opt/blender/blender
RUN mkdir -p /opt/blender \
    && cd /opt/blender \
    && curl -fL --retry 3 --connect-timeout 30 -o blender.tar.xz \
         "https://download.blender.org/release/Blender5.3/blender-${BLENDER_VERSION}-linux-x64.tar.xz" \
    && tar -xJf blender.tar.xz --strip-components=1 \
    && ln -sf /opt/blender/blender /usr/local/bin/blender \
    && /opt/blender/blender --version

# ─── Dist: dev + build the extension zip ────────────────────────────────────
FROM dev AS dist
RUN uv run python build_extension.py
