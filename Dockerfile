# syntax=docker/dockerfile:1
# Phobos + uv-based dev container.
# Builds a CLI-enabled Python environment with bpy (Blender Python) headless.
# The Blender extension zip itself is built via `uv run build-extension`, not here.
ARG PYTHON_VERSION=3.11
ARG BPY_VERSION=4.2.0

# ─── Stage 1: deps (cached across source edits) ───────────────────────────────
FROM python:${PYTHON_VERSION}-slim AS deps
ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       git ca-certificates wget libgl1 libx11-6 libxi6 \
       libxxf86vm1 libxrender1 libxfixes3 libxrandr2 libxtst6 \
       libxcomposite1 libxdamage1 libglu1-mesa \
    && rm -rf /var/lib/apt/lists/*

# uv (pinned by hash; refresh on upgrades).
COPY --from=ghcr.io/astral-sh/uv:0.5.10 /uv /uvx /usr/local/bin/

# ─── Stage 2: build the wheel once ────────────────────────────────────────────
FROM deps AS build
WORKDIR /opt/phobos
COPY pyproject.toml uv.lock README.md LICENSE ./
COPY phobos ./phobos
COPY bl_ext ./bl_ext
COPY templates_py ./templates_py
COPY models ./models
COPY docs ./docs
RUN uv build --wheel --out-dir /wheels

# ─── Stage 3: runtime image ───────────────────────────────────────────────────
FROM deps AS phobos-base
WORKDIR /opt/phobos
COPY --from=build /wheels /wheels
COPY pyproject.toml uv.lock README.md LICENSE ./
COPY phobos ./phobos
COPY bl_ext ./bl_ext

# Install the wheel into the system Python. `uv pip install --system` is the
# canonical way to install into a non-virtualenv Python; bpy ships as a wheel.
RUN uv pip install --system --no-cache \
        "bpy==${BPY_VERSION}" \
        /wheels/*.whl

ENV PHOBOS_SOURCE=/opt/phobos/phobos \
    BLENDER_USER_SCRIPTS=/opt/blender-user-scripts
RUN mkdir -p "${BLENDER_USER_SCRIPTS}/addons" \
    && ln -s /opt/phobos/phobos "${BLENDER_USER_SCRIPTS}/addons/phobos"

ENTRYPOINT ["phobos"]
CMD ["--help"]
