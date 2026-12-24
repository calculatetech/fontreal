#!/usr/bin/python3 -I
"""Set FreeType preferences for native Firefox-family profiles."""

from collections import Counter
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


def browser_roots():
    home = Path.home()
    config = Path(os.environ.get("XDG_CONFIG_HOME", ""))
    if not config.is_absolute():
        config = home / ".config"
    # Firefox and ESR share a registry, including profiles for other channels.
    families = (
        ("Firefox", ("firefox", "firefox-esr"),
         (config / "mozilla/firefox", home / ".mozilla/firefox")),
        ("Floorp", ("floorp",),
         (config / "floorp", home / ".floorp", config / "mozilla/floorp")),
        ("LibreWolf", ("librewolf",),
         (config / "librewolf/librewolf", home / ".librewolf")),
        ("Zen", ("zen", "zen-browser"), (config / "zen", home / ".zen")),
        ("Waterfox", ("waterfox",), (home / ".waterfox",)),
    )
    for family, commands, roots in families:
        launchers = [Path(folder) / command for command in commands for folder in os.get_exec_path()]
        if family == "Zen":
            launchers.append(home / ".tarball-installations/zen/zen")
        if any(map(native_launcher, launchers)):
            for root in roots:
                yield family, root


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
        marker in header for marker in (b"/snap/bin/", b"snap run ", b"flatpak ")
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


def configure(profile, *, preview=False):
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
        return False
    if path.exists() and not os.access(path, os.W_OK):
        raise ValueError("read-only user.js")
    if preview:
        return True
    file = tempfile.NamedTemporaryFile(dir=profile, delete=False)
    try:
        with file:
            file.write(updated)
        os.replace(file.name, path)
    finally:
        Path(file.name).unlink(missing_ok=True)
    return True


def discover(errors):
    targets = {}
    sandboxes = tuple(sandbox_paths())

    def sandboxed(path):
        resolved = path.resolve()
        return any(path.is_relative_to(base) or resolved.is_relative_to(base) for base in sandboxes)

    for family, root in browser_roots():
        try:
            if sandboxed(root / "profiles.ini"):
                continue
            for path in profiles(root):
                try:
                    if not sandboxed(path) and regular_file(path / "prefs.js"):
                        targets.setdefault(path.resolve(), family)
                except (OSError, ValueError) as exc:
                    errors.append(f"{path}: {exc}")
        except (OSError, ValueError, configparser.Error) as exc:
            errors.append(f"{root}: {exc}")
    return targets


def process(targets, current, errors, *, preview=False):
    changes = {}
    for profile, family in targets.items():
        try:
            if configure(profile, preview=preview):
                changes[profile] = family
            else:
                current[family] += 1
        except (OSError, ValueError) as exc:
            errors.append(f"{family} — {profile}: {exc}")
    return changes


def summary(changes, current, errors, *, preview=False):
    counts = Counter(changes.values())
    action = "to update" if preview else "updated"
    lines = [f"{name} — {counts[name]} {action}, {current[name]} already configured"
             for name in sorted(counts.keys() | current.keys())]
    if not lines and not errors:
        return "No eligible browser profiles found. Open a supported native browser once, then run setup again."
    if lines:
        lines.insert(0, "Browser profiles")
    if errors:
        lines.extend(["", "Could not configure", *errors])
    if changes:
        lines.extend(["", "Fully quit and reopen the affected browsers to load the settings."])
    return "\n".join(lines)


def main():
    if os.getuid() == 0:
        sys.exit("Run fontreal-browser as your desktop user without sudo.")
    gui = sys.argv[1:] == ["--setup"]
    if sys.argv[1:] and not gui:
        sys.exit("Usage: fontreal-browser [--setup]")
    dialog = ["kdialog", "--title", "Fontreal Browser Setup"]
    errors = []
    current = Counter()
    changes = process(discover(errors), current, errors, preview=gui)
    if gui and changes:
        question = ("Set FreeType gamma to 120 and enhanced contrast to 5 in user.js?\n"
                    "These settings take precedence at each browser startup.\n\n"
                    + summary(changes, current, errors, preview=True))
        if subprocess.call([*dialog, "--yesno", question]):
            return int(bool(errors))
        # Read again so edits made while the dialog was open are preserved.
        changes = process(changes, current, errors)
    message = summary(changes, current, errors)
    if gui:
        subprocess.run([*dialog, "--error" if errors else "--msgbox", message], check=True)
    else:
        print(message, file=sys.stderr if errors else sys.stdout)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
