#!/usr/bin/env bash
# Build the phobos-base image with podman, verifying the multi-stage uv build.
# Mirrors what CI does via GitHub Actions.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAG="${TAG:-phobos-base:dev}"

if ! command -v podman &>/dev/null; then
    echo "ERROR: podman not found" >&2
    exit 1
fi

cd "$REPO_ROOT"
echo "==> Building $TAG with podman"
podman build \
    --build-arg PYTHON_VERSION=3.11 \
    --build-arg BPY_VERSION=4.2.0 \
    -f Dockerfile \
    -t "$TAG" \
    .

echo "==> Running --help entrypoint"
podman run --rm "$TAG" --help

echo "==> Done. Image: $TAG"
