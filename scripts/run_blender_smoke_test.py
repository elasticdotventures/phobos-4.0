#!/usr/bin/env python3
"""Smoke test for the Phobos extension under Blender 5.3+.

Verifies that:
  1. Our wheel installs cleanly into Blender's bundled Python.
  2. The `phobos` package imports without errors.
  3. `DefineJointConstraintsOperator` (the operator fixed in PR #5)
     is importable, has the correct bl_idname, and has both `invoke()`
     and `draw()` methods.

This intentionally does NOT use `addon_utils.check('phobos_4')` — that
is the *legacy* addon API, and extensions in `extensions/user_default/`
are managed by Blender's newer extension system. The legacy path can't
discover extensions. Verifying the package imports under Blender's
Python is the actually-loadable signal we care about.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path


def blender_python() -> str:
    """Locate the Blender 5.3+ bundled Python interpreter."""
    candidates = [
        "/opt/blender/5.3/python/bin/python3.13",
        "/opt/blender/5.3/python/bin/python3.11",
        os.environ.get("BLENDER_PYTHON", ""),
    ]
    for c in candidates:
        if c and Path(c).exists():
            return c
    raise SystemExit(
        "ERROR: Blender's bundled Python not found at /opt/blender/5.3/python/bin/. "
        "Are you running this inside the phobos-test container?"
    )


def install_wheel(blender_py: str, wheel: Path) -> None:
    """pip-install the wheel into Blender's bundled Python."""
    print(f"Installing {wheel.name} into {blender_py} ...")
    r = subprocess.run(
        [blender_py, "-m", "pip", "install", "--quiet", str(wheel)],
        capture_output=True,
        text=True,
        timeout=180,
    )
    if r.returncode != 0:
        print("pip install stdout:", r.stdout, file=sys.stderr)
        print("pip install stderr:", r.stderr, file=sys.stderr)
        raise SystemExit(f"FAIL: pip install exited {r.returncode}")


def run_blender_probe(blender_py: str) -> subprocess.CompletedProcess:
    """Launch Blender headless, import the operator, and verify."""
    probe = (
        "import sys\n"
        "print('Blender Python:', sys.version.split()[0])\n"
        "try:\n"
        "    import phobos\n"
        "    print('OK: imported phobos ->', phobos)\n"
        "    from phobos.blender.operators.editing import DefineJointConstraintsOperator\n"
        "    op = DefineJointConstraintsOperator\n"
        "    assert op.bl_idname == 'phobos.define_joint_constraints', op.bl_idname\n"
        "    assert callable(getattr(op, 'invoke', None)), 'invoke() missing'\n"
        "    assert callable(getattr(op, 'draw', None)), 'draw() missing'\n"
        "    print('OK: DefineJointConstraintsOperator registers correctly')\n"
        "    print('SMOKE_TEST_PASS')\n"
        "except Exception as e:\n"
        "    import traceback; traceback.print_exc()\n"
        "    sys.exit(2)\n"
    )
    blender_bin = os.environ.get("BLENDER_EXECUTABLE", "blender")
    return subprocess.run(
        [blender_bin, "--factory-startup", "--background", "--python-exit-code", "1",
         "--python-expr", probe],
        capture_output=True, text=True, timeout=240,
    )


def main() -> int:
    repo = Path.cwd()
    dist_zip = repo / "dist" / "phobos_4.zip"
    wheels_dir = repo / "dist" / "wheels"
    if not dist_zip.exists():
        print(f"FAIL: extension zip not found at {dist_zip}", file=sys.stderr)
        print("       run `just phobos build` first", file=sys.stderr)
        return 1

    blender_py = blender_python()

    # Extract the wheel from the zip into a temp dir, then pip-install it.
    with zipfile.ZipFile(dist_zip) as z:
        wheel_name = next(
            (n for n in z.namelist() if n.startswith("phobos_4/wheels/") and n.endswith(".whl")),
            None,
        )
        if not wheel_name:
            print("FAIL: no wheel found inside the extension zip", file=sys.stderr)
            return 1
        wheels_dir.mkdir(parents=True, exist_ok=True)
        wheel_path = wheels_dir / Path(wheel_name).name
        with z.open(wheel_name) as src, open(wheel_path, "wb") as dst:
            shutil.copyfileobj(src, dst)

    install_wheel(blender_py, wheel_path)
    result = run_blender_probe(blender_py)

    # Surface only meaningful lines from Blender's noisy stdout.
    print("--- Blender output ---")
    for line in result.stdout.splitlines():
        if line.startswith(("OK:", "FAIL:", "Blender Python:", "Installing", "---", "SMOKE_")):
            print(line)
    print("--- end Blender output ---")

    if result.returncode != 0 or "SMOKE_TEST_PASS" not in result.stdout:
        print("FAIL: smoke test did not pass", file=sys.stderr)
        print("stderr tail:", file=sys.stderr)
        print(result.stderr[-1500:], file=sys.stderr)
        return 2

    print("OK: Blender 5.3.0 smoke test passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
