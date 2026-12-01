#!/usr/bin/env python3
"""Build the Phobos 4 Blender extension.

Pipeline (no blender-extension-builder, no Blender required at build time):
  1. `uv build --wheel` -> our package as a pure-Python wheel
  2. Stage the extension dir:
       phobos_4/
         __init__.py             <- the addon entry point
         blender_manifest.toml   <- references our wheel
         wheels/phobos_4-*.whl   <- what Blender installs
         README.md, LICENSE
  3. Zip it up to dist/phobos_4.zip

Why: Blender's `extension build` walker has strict opinions about
sub-package layouts that don't match ours. Shipping our package as a
wheel (the way Blender's own addons do) sidesteps the walker entirely —
the addon entry point is the only Python file Blender sees, and our
package is just another wheel it installs into its bundled Python.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).parent.resolve()
ENTRY_SRC = ROOT / "bl_ext" / "UserRepository" / "phobos_4" / "__init__.py"
MANIFEST_SRC = ROOT / "blender_manifest.toml"
DIST = ROOT / "dist"
WHEELS_DIR = DIST / "wheels"
BUILD_STAGE = ROOT / "build" / "extension" / "phobos_4"

PYPROJECT = ROOT / "pyproject.toml"


def run(cmd: list[str], **kw) -> subprocess.CompletedProcess:
    """Run a command, streaming output, raising on failure."""
    print("$", " ".join(cmd))
    return subprocess.run(cmd, check=True, **kw)


def build_wheel() -> Path:
    """uv build -> a wheel under dist/wheels/."""
    WHEELS_DIR.mkdir(parents=True, exist_ok=True)
    # Wipe stale wheels so we don't ship old ones.
    for old in WHEELS_DIR.glob("phobos_4-*.whl"):
        old.unlink()
    # `--wheel` only, no sdist. `--out-dir` so the wheel lands next to the
    # zip, not under build/.
    run(["uv", "build", "--wheel", "--out-dir", str(WHEELS_DIR), "."])
    wheels = sorted(WHEELS_DIR.glob("phobos_4-*.whl"))
    if not wheels:
        sys.exit("uv build produced no phobos_4-*.whl in dist/wheels/")
    wheel = wheels[-1]
    print(f"Wheel: {wheel.name}  ({wheel.stat().st_size / 1024:.0f} KB)")
    return wheel


def stage_extension(wheel: Path) -> Path:
    """Lay out the extension directory in build/extension/phobos_4/."""
    if BUILD_STAGE.exists():
        shutil.rmtree(BUILD_STAGE.parent)
    BUILD_STAGE.mkdir(parents=True)
    EXT_WHEELS = BUILD_STAGE / "wheels"
    EXT_WHEELS.mkdir()

    print(f"Staging {BUILD_STAGE}")
    # The single addon entry point — the only Python file Blender sees.
    shutil.copy2(ENTRY_SRC, BUILD_STAGE / "__init__.py")
    # The manifest, with `wheels = ["./wheels/phobos_4-*.whl"]` already set.
    shutil.copy2(MANIFEST_SRC, BUILD_STAGE / "blender_manifest.toml")
    # Our package, bundled as a wheel.
    shutil.copy2(wheel, EXT_WHEELS / wheel.name)
    # Docs.
    for name in ("README.md", "LICENSE"):
        src = ROOT / name
        if src.exists():
            shutil.copy2(src, BUILD_STAGE / name)
    return BUILD_STAGE


def write_zip(staged: Path) -> Path:
    zip_path = DIST / "phobos_4.zip"
    print(f"Zipping -> {zip_path}")
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        for fp in staged.rglob("*"):
            if fp.is_file():
                zf.write(fp, fp.relative_to(staged.parent))
    return zip_path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check-deps",
        action="store_true",
        help="Print the resolved transitive deps (via uv pip install --dry-run) "
             "and exit. Useful for verifying the manifest's wheels list.",
    )
    args = parser.parse_args()

    if args.check_deps:
        run(["uv", "pip", "install", "--dry-run", "."])
        return 0

    DIST.mkdir(parents=True, exist_ok=True)
    wheel = build_wheel()
    staged = stage_extension(wheel)
    zip_path = write_zip(staged)
    size = zip_path.stat().st_size / 1024
    print()
    print("=" * 60)
    print(f"Built: {zip_path}  ({size:.0f} KB)")
    print(f"Wheel: {wheel.name}")
    print("=" * 60)
    return 0


if __name__ == "__main__":
    sys.exit(main())
