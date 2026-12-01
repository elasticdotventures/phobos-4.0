#!/usr/bin/env bash
# Reproduce the CI test-blender-5.3.0 environment locally with podman.
#
#   ./scripts/run-blender-test-podman.sh [--rebuild]
#
# Mounts the working directory into the uv container image used by the CI,
# syncs dependencies, builds the extension, and runs the Blender 5.0.3
# smoke test (requires the host to have Blender 5.0.3 already installed at
# /opt/blender-5.3.0/blender, or pass BLENDER_EXE explicitly).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
UV_IMAGE="ghcr.io/astral-sh/uv:python3.13-bookworm-slim"
BLENDER_VERSION="5.0.3"
BLENDER_EXE="${BLENDER_EXE:-/opt/blender-${BLENDER_VERSION}/blender}"

if ! command -v podman &>/dev/null; then
    echo "ERROR: podman not found. Install from https://podman.io/docs/installation" >&2
    exit 1
fi

if [[ ! -x "$BLENDER_EXE" ]]; then
    echo "ERROR: Blender not found at $BLENDER_EXE. Set BLENDER_EXE to your install." >&2
    exit 1
fi

echo "==> Pulling $UV_IMAGE"
podman pull --quiet "$UV_IMAGE"

echo "==> uv sync (dev + blender-test groups)"
podman run --rm \
    -v "$REPO_ROOT:/app:rw" \
    -w /app \
    -e UV_LINK_MODE=copy \
    "$UV_IMAGE" \
    bash -lc "uv sync --frozen --group dev --group blender-test"

echo "==> uv run python build_extension.py"
podman run --rm \
    -v "$REPO_ROOT:/app:rw" \
    -w /app \
    -e UV_LINK_MODE=copy \
    "$UV_IMAGE" \
    bash -lc "uv run python build_extension.py"

echo "==> Installing extension into throwaway user-scripts dir"
EXT_DIR="$(mktemp -d -t phobos-ext-XXXXXX)"
mkdir -p "$EXT_DIR/user_default"
unzip -o "$REPO_ROOT/dist/phobos_4.zip" -d "$EXT_DIR/user_default"

echo "==> Running Blender $BLENDER_VERSION smoke test"
podman run --rm \
    -v "$REPO_ROOT:/app:ro" \
    -v "$EXT_DIR:/ext:ro" \
    -v "$BLENDER_EXE:/blender:ro" \
    -w /app \
    -e BLENDER_USER_SCRIPTS=/ext/user_default \
    "$UV_IMAGE" \
    bash -lc "/blender --factory-startup --background --python-exit-code 1 --python-expr \"
        import addon_utils, sys
        loaded, enabled = addon_utils.check('phobos_4')
        if not (loaded and enabled):
            print(f'FAIL: phobos_4 loaded={loaded} enabled={enabled}', file=sys.stderr); sys.exit(1)
        from phobos.blender.operators.editing import DefineJointConstraintsOperator
        assert DefineJointConstraintsOperator.bl_idname == 'phobos.define_joint_constraints'
        print('OK: phobos_4 smoke test passed')
    \""

echo "==> Done. Extension zip at $REPO_ROOT/dist/phobos_4.zip"
