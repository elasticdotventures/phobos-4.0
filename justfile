# Phobos — robot modeling toolkit for Blender.
# All recipes run inside a podman container built from Containerfile.
# Run `just` (or `just --list`) for the top-level recipes.
# Run `just phobos <recipe>` for the phobos submodule.
#
# Quick start:
#   podman build --target dev  -t phobos-dev:latest .
#   just phobos build             # build the Blender extension zip
#   just phobos test              # run the Blender 5.3.0 smoke test
#   just shell                    # interactive shell in the dev container

set shell := ["bash", "-c"]
set dotenv-load

# Image tag (override: `just TAG=foo phobos build`).
TAG := env_var_or_default("TAG", "phobos-dev:latest")

# ─── Submodules ─────────────────────────────────────────────────────────────
mod phobos

# ─── Default ────────────────────────────────────────────────────────────────
default:
    @just --list
    @echo ""
    @echo "Submodule:"
    @just --list phobos

# ─── Container lifecycle ────────────────────────────────────────────────────
[group('container')]
build-container:
    @podman build --target dev -t "{{TAG}}" -f Containerfile .

[group('container')]
rebuild-container:
    @podman build --target dev --no-cache -t "{{TAG}}" -f Containerfile .

[group('container')]
shell: build-container
    podman run --rm -it \
        -v "$(pwd)":/app:rw \
        -w /app \
        "{{TAG}}" \
        /bin/bash

[group('container')]
clean-container:
    -podman rmi -f "{{TAG}}" 2>/dev/null
    -podman rmi -f "phobos-test:latest" 2>/dev/null
    -podman rmi -f "phobos-dist:latest" 2>/dev/null

# ─── Project maintenance ────────────────────────────────────────────────────
[group('meta')]
clean:
    rm -rf build/ dist/ .venv *.egg-info

[group('meta')]
lock:
    uv lock
