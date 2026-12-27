#!/usr/bin/env bash
# Replace download and package-manager boundaries in a private mount namespace.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" TMPDIR="$tmp" PATH="$tmp/bin:$PATH"
unset WINEPREFIX
export release="$tmp/release" log="$tmp/log"
mkdir -p bin release "$HOME/.wine"
touch "$HOME/.wine/"{user,system}.reg
profile="$HOME/.mozilla/firefox/main"
mkdir -p "$profile"
touch "$profile/prefs.js"
printf '[Profile0]\nIsRelative=1\nPath=main\n' >"$profile/../profiles.ini"
install -m755 "$root/install.sh" release
version=$(cat "$root/VERSION")
base="https://github.com/calculatetech/fontreal/releases"
line=$(grep '^installer=$(curl ' "$root/README.md")
[[ $line == *"$base/latest/download/install.sh"* ]]
deb="fontreal_${version}_amd64.deb"
rpm="fontreal-$version-1.x86_64.rpm"
arch="fontreal-$version-1-x86_64.pkg.tar.zst"
kde="fontreal-$version-kde-linux-x86_64.tar.zst"
for file in "$deb" "$rpm" "$arch" "$kde"; do echo "$file" >"release/$file"; done
(cd release && sha256sum fontreal* >SHA256SUMS)
cat >bin/curl <<'SH'
#!/bin/bash
set -eu
[[ $1 == -qfsSL && $2 == --proto && $3 == =https ]]
if [[ $4 == --proto-redir ]]; then [[ $5 == =https ]]; shift 2; fi
echo "$4" >>"$log"
f=${4##*/}
[[ ${fail-} != "$f" ]] || exit 22
if [[ $f == install.sh ]]; then cat "$release/$f"; else cp "$release/$f" "$6"; fi
SH
cat >bin/sudo <<'SH'
#!/bin/bash
set -eu
[[ ! -e "$HOME/.mozilla/firefox/main/user.js" ]]
for arg in "$@"; do
    if [[ $arg == "$TMPDIR"/tmp.*/fontreal* ]]; then
        dir=${arg%/*}
        [[ $(stat -c '%u:%a' "$dir") == "$expected_uid:700" ]]
        cmp "$release/SHA256SUMS" "$dir/SHA256SUMS"
        cmp "$release/${arg##*/}" "$arg"
    fi
done
test -n "${dir-}"
echo "${*//$TMPDIR\/tmp.??????????\//}" >>"$log"
[[ ${fail-} != sudo ]]
SH
cat >bin/wine <<'SH'
#!/bin/bash
[[ $EUID == "$expected_uid" && $WINEPREFIX == "$HOME/.wine" ]] || exit 1
echo "$5=$9" >>"$log"
SH
printf '#!/bin/sh\necho "${cpu-x86_64}"\n' >bin/uname
printf '#!/bin/sh\nexit "${rpm_status-1}"\n' >bin/rpm
touch bin/firefox
chmod +x bin/*
mkdir system second
mkdir -m 400 locked
for tool in bash cat cp mktemp awk sha256sum stat cmp id mkdir rm; do
    ln -s "$(command -v "$tool")" "system/$tool"
done
export expected_uid=$EUID
ns=(bwrap --ro-bind / / --dev /dev --bind "$tmp" "$tmp" --overlay-src /usr/bin --tmp-overlay /usr/bin
    --setenv PATH "$tmp/bin:$tmp/locked:$tmp/second:$tmp/system"
    --ro-bind "$tmp/os-release" "$(readlink -f /etc/os-release)" --tmpfs /var/lib)
launch() {
    local dir=/usr/bin
    local opts=()
    if [[ $1 == kde-linux ]]; then
        dir=/var/lib/extensions/fontreal/usr/bin
        opts+=(--ro-bind /usr/bin/false /usr/bin/fontreal-browser --ro-bind /usr/bin/false /usr/bin/fontreal-wine)
    fi
    printf 'ID=%s\n' "$1" >os-release
    if [[ -n $2 ]]; then printf 'VERSION_ID="%s"\n' "$2" >>os-release; fi
    shift 2
    "${ns[@]}" "${opts[@]}" --ro-bind "$root/tools/browser-setup.py" "$dir/fontreal-browser" \
        --ro-bind "$root/tools/wine-cleartype.sh" "$dir/fontreal-wine" -- "$@"
}
reset_case() {
    rm -f "$profile/user.js"
    rm -rf "$XDG_CONFIG_HOME/fontreal"
    : >"$log"
}
ok() {
    reset_case
    local id=$1 os=$2 file=$3 action=$4
    if [[ ${5-} == local ]]; then
        launch "$id" "$os" bash release/install.sh --local release >output
        : >expected
    else
        launch "$id" "$os" bash -c "$line" >output
        printf '%s\n' "$base/latest/download/install.sh" "$base/download/v$version/SHA256SUMS" "$base/download/v$version/$file" >expected
    fi
    printf '%s\n' "$action" FontSmoothingGamma=1400 FontSmoothingType=2 FontSmoothing=2 >>expected
    diff -u expected "$log"
    grep -Fq 'freetype.gamma", 120);' "$profile/user.js"
    grep -Fq 'freetype.enhanced_contrast", 5);' "$profile/user.js"
    test "$(stat -c %u "$profile/user.js")" = "$EUID"
    if [[ $id == kde-linux ]]; then grep -q Reboot output; fi
}
for platform in debian:13 ubuntu:26.04; do
    ok "${platform%:*}" "${platform#*:}" "$deb" "apt-get -y install --reinstall $deb"
done
# Exercise the opt-in prompt with a terminal and a stand-in for Plasma.
cat >bin/systemsettings <<'SH'
#!/bin/bash
echo "opened $*" >>"$log"
echo 'settings diagnostic on stdout'
echo 'settings diagnostic on stderr' >&2
exit "${settings_status:-0}"
SH
chmod +x bin/systemsettings
fonts_prompt() {
    reset_case
    printf '%s\n' "$2" | XDG_CURRENT_DESKTOP="$1" SHELL=/bin/bash launch debian 13 \
        /usr/bin/script -qec 'bash release/install.sh --local release' /dev/null >output
    grep -Fq 'Set your subpixel layout' output
    if grep -Fq 'settings diagnostic' output; then exit 1; fi
}
fonts_prompt KDE ''
grep -Fq '[y/N]' output
if grep -q '^opened' "$log"; then exit 1; fi
fonts_prompt GNOME yes
if grep -Fq '[y/N]' output || grep -q '^opened' "$log"; then exit 1; fi
fonts_prompt KDE Yes
grep -Fxq 'opened kcm_fonts' "$log"
if grep -Fq 'Open System Settings → Fonts manually.' output; then exit 1; fi
settings_status=1 fonts_prompt KDE y
grep -Fq 'Open System Settings → Fonts manually.' output
XDG_CURRENT_DESKTOP=KDE ok debian 13 "$deb" "apt-get -y install --reinstall $deb" <<<yes
grep -Fq 'Set your subpixel layout' output
rm bin/systemsettings

zen="$XDG_CONFIG_HOME/zen"
mkdir -p "$zen/native"
touch "$zen/native/prefs.js"
printf '[Profile0]\nIsRelative=1\nPath=native\n' >"$zen/profiles.ini"
ln -s /bin/true bin/zen
ln -s /bin/false bin/kdialog
for mode in online local; do
    for platform in debian kde-linux; do
        if [[ $platform == debian ]]; then
            ok debian 13 "$deb" "apt-get -y install --reinstall $deb" "$mode"
        else
            ok kde-linux 202611210254 "$kde" "tar --zstd --no-overwrite-dir -xf $kde -C /" "$mode"
        fi
        grep -Fxq 'Zen — 1 updated, 0 already configured' output
        grep -Fq 'freetype.gamma", 120);' "$zen/native/user.js"
        grep -Fq 'freetype.enhanced_contrast", 5);' "$zen/native/user.js"
        test "$(stat -c %u "$zen/native/user.js")" = "$EUID"
        rm "$zen/native/user.js"
    done
done
rm bin/zen bin/kdialog
for v in 43 44 45; do ok fedora "$v" "$rpm" "dnf -y install $rpm"; done
rpm_status=0 ok fedora 43 "$rpm" "dnf -y reinstall $rpm"
for v in 16.0 16.1; do ok opensuse-leap "$v" "$rpm" "zypper --non-interactive install --allow-unsigned-rpm --force $rpm"; done
ok arch '' "$arch" "pacman -U --noconfirm $arch"
for mode in online local; do
    ok cachyos '' "$arch" "pacman -U --noconfirm $arch" "$mode"
done
mkdir sandbox
touch sandbox/prefs.js
ln -s "$tmp/sandbox" "$HOME/snap"
printf '[Profile1]\nIsRelative=0\nPath=%s/snap\n' "$HOME" >>"$profile/../profiles.ini"
mkdir flatpak "$HOME/.var"
touch flatpak/prefs.js
ln -s "$tmp/flatpak" "$HOME/.var/app"
printf '[Profile2]\nIsRelative=0\nPath=%s/.var/app\n' "$HOME" >>"$profile/../profiles.ini"
mkdir external
touch external/prefs.js
ln -s "$tmp/external" flatpak/org.mozilla.firefox
printf '[Profile3]\nIsRelative=0\nPath=%s/.var/app/org.mozilla.firefox\n' "$HOME" >>"$profile/../profiles.ini"
ln -s "$HOME/.var/app/org.mozilla.firefox" "$profile/../alias"
printf '[Profile30]\nIsRelative=1\nPath=alias\n' >>"$profile/../profiles.ini"
printf '#!/bin/sh\nexec /snap/bin/firefox "$@"\n' >bin/firefox
check_sandbox() {
    local mode=$5
    reset_case
    ln -sf firefox bin/firefox-esr
    if [[ $mode == local ]]; then
        launch "$1" "$2" bash release/install.sh --local release >output
    else
        launch "$1" "$2" bash -c "$line" >output
    fi
    test ! -e "$profile/user.js"
    ln -s /bin/true second/firefox
    ok "$@"
    unlink second/firefox
    ln -sf /bin/true bin/firefox-esr
    ok "$@"
    test ! -e sandbox/user.js
    test ! -e flatpak/user.js
    test ! -e external/user.js
    reset_case
    mkdir -p "$XDG_CONFIG_HOME/mozilla/firefox"
    chmod 000 "$XDG_CONFIG_HOME/mozilla/firefox"
    local args=(bash -c "$line")
    if [[ $mode == local ]]; then args=(bash release/install.sh --local release); fi
    if launch "$1" "$2" "${args[@]}" >output 2>&1; then exit 1; fi
    chmod 700 "$XDG_CONFIG_HOME/mozilla/firefox"
    grep -Fq "$XDG_CONFIG_HOME/mozilla/firefox/profiles.ini" output
    test -s "$profile/user.js"
    reset_case
    mkdir -p protected
    touch protected/prefs.js protected/user.js
    chmod 444 protected/user.js
    printf '[Profile4]\nIsRelative=0\nPath=%s/protected\n' "$tmp" >>"$profile/../profiles.ini"
    if launch "$1" "$2" "${args[@]}" >output 2>&1; then exit 1; fi
    grep -qi 'read-only' output
    test ! -s protected/user.js
    test "$(stat -c %a protected/user.js)" = 444
    test -s "$profile/user.js"
    mv -f "$profile/user.js" protected/user.js
    chmod 444 protected/user.js
    launch "$1" "$2" "${args[@]}" >output 2>&1
    test "$(stat -c %a protected/user.js)" = 444
    cmp "$profile/user.js" protected/user.js
    sed -i '/^\[Profile4\]/,$d' "$profile/../profiles.ini"
    rm -rf protected
}
for mode in online local; do
    check_sandbox kde-linux 202611210254 "$kde" "tar --zstd --no-overwrite-dir -xf $kde -C /" "$mode"
    check_sandbox debian 13 "$deb" "apt-get -y install --reinstall $deb" "$mode"
done
# A prior Wine decision must survive reinstall. A missing prefix stays eligible.
rm "$profile/user.js"
: >"$log"
launch debian 13 bash -c "$line" >output
test -e "$profile/user.js"
if grep -q FontSmoothing "$log"; then exit 1; fi
reset_case
rm "$HOME/.wine/user.reg"
launch debian 13 bash -c "$line" >output
test ! -e "$XDG_CONFIG_HOME/fontreal/wine-setup"
touch "$HOME/.wine/user.reg"
launch debian 13 /usr/bin/fontreal-wine --auto >output
test "$(grep -c FontSmoothing "$log")" = 3
reject() {
    reset_case
    if launch "$1" "$2" bash -c "$line" >output 2>&1; then exit 1; fi
    test ! -e "$profile/user.js"
    test ! -e "$XDG_CONFIG_HOME/fontreal"
    if [[ ${fail-} != sudo ]] && grep -qv '^https://' "$log"; then exit 1; fi
}
reject debian 12
reject unknown 13
cpu=aarch64 reject debian 13
for f in install.sh SHA256SUMS "$deb" sudo; do fail=$f reject debian 13; done
grep -q '^apt-get' "$log"
cp release/SHA256SUMS original
cat original >>release/SHA256SUMS
reject debian 13
mv original release/SHA256SUMS
reject_corrupt() {
    echo bad >>"release/$3"
    reject "$1" "$2"
    grep -q FAILED output
    reset_case
    if launch "$1" "$2" bash release/install.sh --local release >output 2>&1; then exit 1; fi
    grep -q FAILED output
    test ! -s "$log"
    test ! -e "$profile/user.js"
    test ! -e "$XDG_CONFIG_HOME/fontreal"
}
reject_corrupt cachyos '' "$arch"
reject_corrupt debian 13 "$deb"
reset_case
if "${ns[@]}" --unshare-user --uid 0 -- bash release/install.sh >output 2>&1; then exit 1; fi
grep -q 'desktop user' output
test ! -s "$log"
if "${ns[@]}" --unshare-user --uid 0 -- "$root/tools/browser-setup.py" >output 2>&1; then exit 1; fi
grep -q 'desktop user' output
echo 'Installer checks passed.'
