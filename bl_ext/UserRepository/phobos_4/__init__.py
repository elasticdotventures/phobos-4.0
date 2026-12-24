"""
Entry point module for the Phobos 4 Blender extension.

Blender maps installed extensions to the ``bl_ext.<repository>.<id>`` namespace.
The ``phobos`` package itself is not a sub-package of the extension: it ships as
a wheel listed in ``blender_manifest.toml``, which Blender installs onto
``sys.path``. So it is imported absolutely and ``register``/``unregister`` are
forwarded to it.

Nothing is installed from here. Third-party dependencies that are missing from
Blender's Python surface as an ImportError naming the module.
"""

import phobos as _phobos

bl_info = _phobos.bl_info


def register() -> None:
    """Register the Phobos add-on."""
    _phobos.register()


def unregister() -> None:
    """Unregister the Phobos add-on."""
    _phobos.unregister()


__all__ = ["bl_info", "register", "unregister"]
