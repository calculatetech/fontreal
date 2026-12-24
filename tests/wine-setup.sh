#!/bin/bash
# Exercise the installed commands without starting Wine or touching a real prefix.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" LOG="$tmp/log"
unset WINEPREFIX
mkdir -p "$tmp/bin" "$HOME"
install -m755 "$root/tools/wine-cleartype.sh" "$tmp/bin/fontreal-wine"
cd "$tmp/bin"
ln -s "$(command -v mkdir)" mkdir
cat >id <<'SH'
#!/bin/sh
echo "${TEST_UID:-1000}"
SH
cat >dialog <<'SH'
#!/bin/sh
echo "$3" >> "$LOG"
if [ "$3" = --yesno ]; then exit "${ANSWER:-0}"; fi
SH
cat >recorder <<'SH'
#!/bin/sh
printf '%s %s\n' "$WINEPREFIX" "$*" >> "$LOG"
[ "$5" != "${FAIL_VALUE:-}" ]
SH
chmod +x id dialog recorder
setup() { PATH="$tmp/bin" fontreal-wine "$@"; }
reject() {
    if setup "$@" >"$tmp/output" 2>"$tmp/error"; then exit 1; fi
    test -s "$tmp/error"
    test ! -s "$tmp/output"
}
# Use the actual menu and login commands.
entry() {
    local args
    read -ra args <<< "$(sed -n 's/^Exec=//p' "$root/integrations/wine/$1.desktop")"
    PATH="$tmp/bin" "${args[@]}"
}
login() { entry fontreal-wine-login; }
menu() { entry fontreal-wine; }
quiet_login() { : > "$LOG"; login; test ! -s "$LOG"; }
quiet_auto() { : > "$LOG"; setup --auto; test ! -s "$LOG"; }
prefix="$HOME/.wine"
other="$tmp/second prefix"
marker="$XDG_CONFIG_HOME/fontreal/wine-setup"
ln -s dialog kdialog
mkdir -p "$prefix" "$other"
touch "$prefix/user.reg" "$prefix/system.reg"
quiet_login
quiet_auto
reject
grep -q 'Install Wine' "$tmp/error"
test ! -e "$marker"
ln -s recorder wine
ANSWER=1 login
test "$(cat "$LOG")" = --yesno
quiet_auto
rmdir "$marker"
unlink "$prefix/user.reg"
unlink "$prefix/system.reg"
rmdir "$prefix"
quiet_login
reject
if menu; then exit 1; fi
test "$(cat "$LOG")" = --error
test ! -e "$prefix"
mkdir "$prefix"
touch "$prefix/user.reg" "$other/system.reg"
quiet_login
reject
WINEPREFIX="$other" reject
touch "$prefix/system.reg" "$other/user.reg"
ln -s "$other" relative
WINEPREFIX='' reject
WINEPREFIX=relative reject
grep -q 'absolute path' "$tmp/error"
WINEPREFIX='' quiet_auto
WINEPREFIX=relative quiet_auto
reject bogus
reject --setup extra
TEST_UID=0 reject
test ! -s "$LOG"
TEST_UID=0 quiet_login
test ! -e "$marker"
unlink kdialog
quiet_login
test ! -e "$marker"
WINEPREFIX="$other" setup
cat > "$tmp/expected" <<END
$other reg add HKCU\Control Panel\Desktop /v FontSmoothingGamma /t REG_DWORD /d 1400 /f
$other reg add HKCU\Control Panel\Desktop /v FontSmoothingType /t REG_DWORD /d 2 /f
$other reg add HKCU\Control Panel\Desktop /v FontSmoothing /t REG_SZ /d 2 /f
END
cmp "$tmp/expected" "$LOG"
ln -s dialog kdialog
quiet_login
rmdir "$marker"
for action in menu login; do
    WINEPREFIX="$other" "$action"
    grep ' reg add ' "$LOG" | cmp "$tmp/expected" -
    grep -q '^--msgbox$' "$LOG"
    quiet_login
    rmdir "$marker"
done
ANSWER=1 login
test "$(cat "$LOG")" = --yesno
quiet_login
menu
grep -q '^--msgbox$' "$LOG"
sed "s|^$other |$prefix |" "$tmp/expected" > "$tmp/default"
grep ' reg add ' "$LOG" | cmp "$tmp/default" -
quiet_login
rmdir "$marker"
if FAIL_VALUE=FontSmoothingType login; then exit 1; fi
test ! -e "$marker"
if grep -q '^--msgbox$' "$LOG"; then exit 1; fi
test "$(tail -1 "$LOG")" = --error
test "$(grep -c ' reg add ' "$LOG")" = 2
: > "$LOG"
FAIL_VALUE=FontSmoothingType reject
grep -q 'could not apply' "$tmp/error"
test ! -e "$marker"
head -2 "$tmp/default" | cmp - "$LOG"
: > "$LOG"
login
grep ' reg add ' "$LOG" | cmp "$tmp/default" -
quiet_login
rmdir "$marker"
unlink "$prefix/user.reg"
quiet_auto
test ! -e "$marker"
touch "$prefix/user.reg"
ANSWER=1 login
quiet_auto
setup
cmp "$tmp/default" "$LOG"
rmdir "$marker"
unlink kdialog
: > "$LOG"
FAIL_VALUE=FontSmoothingType reject --auto
test ! -e "$marker"
: > "$LOG"
setup --auto
cmp "$tmp/default" "$LOG"
ln -s dialog kdialog
quiet_login
quiet_auto
echo 'Wine setup passed.'
