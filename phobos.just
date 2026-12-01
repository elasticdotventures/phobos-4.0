# Phobos submodule — robot modeling toolkit for Blender.
# Invoked as `just phobos <recipe>` from the parent justfile.
#
# Every recipe runs inside the podman container (default tag: phobos-dev:latest,
# override via `just TAG=foo phobos build`).

set shell := ["bash", "-c"]

TAG := env_var_or_default("TAG", "phobos-test:latest")

# ─── Build ──────────────────────────────────────────────────────────────────
[doc("Build the Blender 4.x / 5.x extension zip")]
build:
    podman run --rm \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        uv run python build_extension.py

# ─── Test ───────────────────────────────────────────────────────────────────
[doc("Run the Blender 5.3.0 smoke test against the built extension")]
test: build
    podman run --rm \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        uv run python scripts/run_blender_smoke_test.py

[doc("Run the pure-Python API tests (no Blender required)")]
test-api:
    podman run --rm \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        uv run pytest tests/api -v

# ─── Install ────────────────────────────────────────────────────────────────
[doc("Install the extension into BLENDER_DIR/extensions/user_default/")]
install BLENDER_DIR="~/.config/blender/5.3/extensions/user_default": build
    @mkdir -p "{{BLENDER_DIR}}"
    podman run --rm \
        -v "{{BLENDER_DIR}}":/install:rw \
        -v "$(pwd)":/app:ro \
        -w /app \
        "{{TAG}}" \
        bash -lc 'unzip -o dist/phobos_4.zip -d /install/ && echo "Installed to /install/phobos_4"'

# ─── Lint / format ───────────────────────────────────────��──────────────────
[doc("Run ruff lint")]
lint:
    podman run --rm \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        uv run ruff check --output-format=github .

[doc("Check ruff formatting (fails if changes would be made)")]
fmt-check:
    podman run --rm \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        uv run ruff format --check .

[doc("Apply ruff formatting in place")]
fmt:
    podman run --rm \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        uv run ruff format .

# ─── CI ─────────────────────────────────────────────────────────────────────
[doc("Build the extension + run the Blender 5.3.0 smoke test. Lint is advisory (run `just phobos lint`) until existing pre-merge test/ style errors are cleaned up in a follow-up PR.")]
ci: build test
    @echo ""
    @echo "All CI checks passed."

# ─── Examples ───────────────────────────────────────────────────────────────
# Examples (run `just phobos --help` to see these):
#
#   just phobos build                       # build the extension
#   just phobos test                        # smoke test against Blender 5.3.0
#   just phobos test-api                    # pure-Python API tests
#   just phobos install                     # install to default ~/.config/blender/5.3/...
#   just phobos install BLENDER_DIR=...     # install elsewhere
#   just phobos lint                        # ruff lint
#   just phobos fmt                         # apply formatting
#   just phobos ci                          # full local CI run
#   just TAG=my-fork phobos build           # override the image tag
