#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config"
mkdir -p "$tmp/bin"
install -m755 "$root/tools/browser-setup.py" "$tmp/bin/fontreal-browser"
run() { PATH="$tmp/bin" fontreal-browser "$@"; }
read -ra menu <<< "$(sed -n 's/^Exec=//p' "$root/integrations/browser/fontreal-browser.desktop")"
firefox="$XDG_CONFIG_HOME/mozilla/firefox"
legacy="$HOME/.mozilla/firefox"
floorp="$HOME/.floorp"
other_floorp="$XDG_CONFIG_HOME/mozilla/floorp"
extra="$tmp/extra profile"
seed() {
    mkdir -p "$1/a"
    printf '[Profile0]\nPath=a\nIsRelative=1\n' >"$1/profiles.ini"
    echo 'user_pref("gfx.font_rendering.freetype.gamma", 210);' >"$1/a/prefs.js"
}
check() {
    grep -Fxq 'user_pref("gfx.font_rendering.freetype.gamma", 120);' "$1/user.js"
    grep -Fxq 'user_pref("gfx.font_rendering.freetype.enhanced_contrast", 5);' "$1/user.js"
    test "$(grep -c '^// Fontreal browser settings' "$1/user.js")" = 1
}
seed "$firefox"
seed "$legacy"
seed "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox"
seed "$floorp"
seed "$other_floorp"
seed "$HOME/snap/firefox/common/.mozilla/firefox"
mv "$HOME/.var/app" "$tmp/flatpak-data"
ln -s "$tmp/flatpak-data" "$HOME/.var/app"
mv "$HOME/snap" "$tmp/snap-data"
ln -s "$tmp/snap-data" "$HOME/snap"
mv "$HOME/.var/app/org.mozilla.firefox" "$tmp/external"
ln -s "$tmp/external" "$HOME/.var/app/org.mozilla.firefox"
ln -s "$HOME/.var/app/org.mozilla.firefox" "$firefox/alias"
mkdir "$floorp/unregistered"
touch "$floorp/unregistered/prefs.js"
cat >>"$other_floorp/profiles.ini" <<EOF
[Profile1]
IsRelative=0
Path=$HOME/snap/firefox/common/.mozilla/firefox/a
EOF
run
test -z "$(find "$tmp" -name user.js)"
# Ubuntu's launcher can still be on PATH after a native browser was removed.
touch "$tmp/bin/snap"
chmod +x "$tmp/bin/snap"
ln -s snap "$tmp/bin/firefox"
run
test -z "$(find "$tmp" -name user.js)"
unlink "$tmp/bin/firefox"
printf '#!/bin/sh\nexec /snap/bin/firefox "$@"\n' >"$tmp/bin/firefox"
chmod +x "$tmp/bin/firefox"
run
ln -s /bin/true "$tmp/bin/kdialog"
PATH="$tmp/bin" "${menu[@]}"
test -z "$(find "$tmp" -name user.js)"
mkdir "$tmp/second"
mkdir -m 400 "$tmp/locked"
ln -s /bin/true "$tmp/second/firefox"
for entry in fontreal-browser "${menu[*]}"; do
    read -ra command <<< "$entry"
    PATH="$tmp/bin:$tmp/locked:$tmp/second" "${command[@]}"
    check "$firefox/a"
    check "$legacy/a"
    test "$(find "$tmp" -name user.js|wc -l)" = 2
    rm "$firefox/a/user.js" "$legacy/a/user.js"
done
unlink "$tmp/bin/kdialog"
ln -s /bin/true "$tmp/bin/floorp"
run
check "$floorp/a"
check "$other_floorp/a"
test "$(find "$tmp" -name user.js|wc -l)" = 2
test ! -f "$firefox/a/user.js"
unlink "$other_floorp/a/user.js"
unlink "$tmp/bin/floorp"
ln -s /bin/true "$tmp/bin/firefox-esr"
mkdir "$extra" "$firefox/empty"
touch "$extra/prefs.js"
cat >>"$firefox/profiles.ini" <<EOF
[Profile1]
Path=a
IsRelative=1
[Profile2]
Path=empty
IsRelative=1
[Profile3]
Path=$extra
IsRelative=0
[Profile4]
Path=missing
IsRelative=1
[Profile5]
Path=$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox/a
IsRelative=0
[Profile6]
Path=alias/.mozilla/firefox/a
IsRelative=1
EOF
printf '// preserve this\nuser_pref("existing", true);' >"$tmp/existing"
cp "$tmp/existing" "$extra/user.js"
sha256sum "$firefox/profiles.ini" "$firefox/a/prefs.js" >"$tmp/initial"
run
for p in "$firefox/a" "$legacy/a" "$extra"; do check "$p"; done
test ! -e "$firefox/missing"
test ! -e "$firefox/empty/user.js"
test "$(find "$tmp" -name user.js|wc -l)" = 4
cmp -n "$(stat -c %s "$tmp/existing")" "$tmp/existing" "$extra/user.js"
ln -s /bin/true "$tmp/bin/floorp"
printf 'user_pref("gfx.font_rendering.freetype.gamma", 200);\n// later\n' >>"$extra/user.js"
touch "$firefox/empty/prefs.js"
printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/kdialog"
chmod +x "$tmp/bin/kdialog"
PATH="$tmp/bin" "${menu[@]}"
test ! -e "$firefox/empty/user.js"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >>"$HOME/dialog"\n' >"$tmp/bin/kdialog"
PATH="$tmp/bin" "${menu[@]}"
check "$firefox/empty"
check "$extra"
check "$other_floorp/a"
test "$(find "$tmp" -name user.js|wc -l)" = 6
grep -qx '// later' "$extra/user.js"
grep -qxF 'user_pref("gfx.font_rendering.freetype.gamma", 200);' "$extra/user.js"
tail -2 "$extra/user.js" | cmp - <(tail -2 "$floorp/a/user.js")
sha256sum "$extra/user.js" >>"$tmp/initial"
run
sha256sum -c --quiet "$tmp/initial"
for entry in fontreal-browser "${menu[*]}"; do
    read -ra command <<< "$entry"
    chmod 000 "$firefox"
    rm "$legacy/a/user.js" "$floorp/a/user.js"
    : >"$HOME/dialog"
    if PATH="$tmp/bin" "${command[@]}" >"$tmp/out" 2>"$tmp/errors"; then exit 1; fi
    chmod 700 "$firefox"
    grep -Fq "$firefox/profiles.ini" "$tmp/errors" "$HOME/dialog"
    check "$legacy/a"
    check "$floorp/a"
    chmod 444 "$extra/user.js"
    PATH="$tmp/bin" "${command[@]}"
    test "$(stat -c %a "$extra/user.js")" = 444
    sha256sum -c --quiet "$tmp/initial"
    chmod 600 "$extra/user.js"
    printf '// protected\n' >"$firefox/a/user.js"
    chmod 444 "$firefox/a/user.js"
    rm "$floorp/a/user.js"
    : >"$HOME/dialog"
    if PATH="$tmp/bin" "${command[@]}" >"$tmp/out" 2>"$tmp/errors"; then exit 1; fi
    if [[ $entry == fontreal-browser ]]; then
        grep -Fq "$firefox/a: read-only user.js" "$tmp/errors"
    else
        grep -Fxq -- --error "$HOME/dialog"
        grep -Fq "$firefox/a: read-only user.js" "$HOME/dialog"
    fi
    test "$(stat -c %a "$firefox/a/user.js")" = 444
    test "$(cat "$firefox/a/user.js")" = '// protected'
    check "$floorp/a"
    chmod 600 "$firefox/a/user.js"
done
ln -s "$extra/user.js" "$tmp/link"
mv -T "$tmp/link" "$firefox/a/user.js"
unlink "$floorp/a/user.js"
if run 2>"$tmp/errors"; then exit 1; fi
grep -q 'link' "$tmp/errors"
check "$floorp/a"
sha256sum -c --quiet "$tmp/initial"
echo 'Browser setup passed.'
