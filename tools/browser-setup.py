#!/usr/bin/python3 -I
"""Apply Fontreal's Firefox and Floorp settings at the next browser startup."""

import configparser
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile


BLOCK = b'''// Fontreal browser settings
user_pref("gfx.font_rendering.freetype.gamma", 120);
user_pref("gfx.font_rendering.freetype.enhanced_contrast", 5);
'''


def native_browser(name):
    return any(native_launcher(Path(folder) / name) for folder in os.get_exec_path())


def native_launcher(command):
    try:
        if not command.is_file() or not os.access(command, os.X_OK):
            return False
        path = command.resolve()
        if path.name in ("snap", "flatpak") or path.is_relative_to("/snap"):
            return False
        # Ubuntu can ship a shell launcher under the native Firefox command.
        with path.open("rb") as file:
            header = file.read(8192)
    except OSError:
        return False
    return not (header.startswith(b"#!") and any(
        marker in header for marker in (b"/snap/bin/", b"snap run ", b"flatpak run ")
    ))


def sandbox_paths():
    for base in (Path.home() / "snap", Path.home() / ".var/app"):
        yield base
        yield base.resolve()
        # Individual app directories can live on a separate disk.
        for app in base.glob("*"):
            if app.is_symlink():
                yield app.resolve()


def regular_file(path):
    # is_file() also hides permission errors on Python 3.14.
    try:
        return stat.S_ISREG(path.stat().st_mode)
    except FileNotFoundError:
        return False


def profiles(root):
    registry = configparser.ConfigParser(interpolation=None)
    path = root / "profiles.ini"
    if not regular_file(path):
        return
    with path.open(encoding="utf-8-sig") as stream:
        registry.read_file(stream)
    for section in registry:
        entry = registry[section]
        if not section.startswith("Profile") or not entry.get("Path"):
            continue
        path = Path(entry["Path"])
        if entry.get("IsRelative") == "1" and not path.is_absolute():
            path = root / path
        elif entry.get("IsRelative") != "0" or not path.is_absolute():
            continue
        yield path


def configure(profile):
    # Firefox rewrites prefs.js while running. It only reads user.js at startup.
    path = profile / "user.js"
    if profile.stat().st_uid != os.getuid() or path.is_symlink():
        raise ValueError("unsafe profile or user.js link")
    original = b""
    if path.exists():
        info = path.stat()
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
            raise ValueError("expected a private, regular user.js")
        original = path.read_bytes()
    updated = original.replace(BLOCK, b"")
    if updated and not updated.endswith(b"\n"):
        updated += b"\n"
    updated += BLOCK
    if updated == original:
        return
    if path.exists() and not os.access(path, os.W_OK):
        raise ValueError("read-only user.js")
    file = tempfile.NamedTemporaryFile(dir=profile, delete=False)
    try:
        with file:
            file.write(updated)
        os.replace(file.name, path)
    finally:
        Path(file.name).unlink(missing_ok=True)


def main():
    if os.getuid() == 0:
        sys.exit("Run fontreal-browser as your desktop user without sudo.")
    gui = sys.argv[1:] == ["--setup"]
    if sys.argv[1:] and not gui:
        sys.exit("Usage: fontreal-browser [--setup]")
    if gui and subprocess.call(["kdialog", "--title", "Fontreal Browser Setup", "--yesno",
                                "Set gamma 120 and enhanced contrast 5 for this account’s existing Firefox and Floorp profiles?"]):
        return
    home = Path.home()
    config = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    roots = []
    if native_browser("firefox") or native_browser("firefox-esr"):
        roots.extend([config / "mozilla/firefox", home / ".mozilla/firefox"])
    if native_browser("floorp"):
        roots.extend([home / ".floorp", config / "mozilla/floorp"])
    seen = set()
    errors = []
    sandboxes = tuple(sandbox_paths()) if roots else ()
    for root in roots:
        try:
            for path in profiles(root):
                try:
                    profile = path.resolve()
                    if any(path.is_relative_to(base) or profile.is_relative_to(base) for base in sandboxes):
                        continue
                    if profile not in seen and regular_file(profile / "prefs.js"):
                        configure(profile)
                        seen.add(profile)
                except (OSError, ValueError) as exc:
                    errors.append(f"{path}: {exc}")
        except (OSError, ValueError, configparser.Error) as exc:
            errors.append(f"{root}: {exc}")
    message = (f"Configured {len(seen)} browser profile(s). Fully quit and reopen your browsers."
               if seen else "No browser profiles configured. Run fontreal-browser after first use.")
    if errors:
        message += "\n" + "\n".join(errors)
    if gui:
        subprocess.run(["kdialog", "--error" if errors else "--msgbox", message], check=True)
    else:
        print(message, file=sys.stderr if errors else sys.stdout)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
