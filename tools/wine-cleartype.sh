#!/bin/sh
# Never run Wine from the system package transaction.
set -eu

mode=${1-}
case "$#:$mode" in
    0:|1:--login|1:--setup|1:--auto) ;;
    *) echo 'Usage: fontreal-wine [--setup | --login | --auto]' >&2; exit 2 ;;
esac

decision=${XDG_CONFIG_HOME:-"$HOME/.config"}/fontreal/wine-setup
if [ "$mode" = --login ]; then
    [ ! -e "$decision" ] && command -v kdialog >/dev/null || exit 0
elif [ "$mode" = --auto ]; then
    [ ! -e "$decision" ] || exit 0
fi

fail() {
    if [ -n "$mode" ] && [ "$mode" != --auto ] && command -v kdialog >/dev/null; then
        kdialog --title 'Fontreal Wine Setup' --error "$1"
    else
        printf '%s\n' "$1" >&2
    fi
    exit 1
}

unavailable() {
    case "$mode" in --login|--auto) exit 0 ;; esac
    fail "$1"
}

if [ "$(id -u)" = 0 ]; then
    [ "$mode" != --login ] || exit 0
    echo 'Run Fontreal Wine Setup as your desktop user without sudo.' >&2
    exit 1
fi
command -v wine >/dev/null || unavailable 'Install Wine and run your Windows application once before setup.'
export WINEPREFIX=${WINEPREFIX-"$HOME/.wine"}
case "$WINEPREFIX" in
    /*) ;;
    *) unavailable 'WINEPREFIX must be an absolute path to an existing Wine prefix.' ;;
esac
if [ ! -f "$WINEPREFIX/system.reg" ] || [ ! -f "$WINEPREFIX/user.reg" ]; then
    unavailable "Run your Windows application once to initialize this Wine prefix: $WINEPREFIX"
fi

remember() {
    mkdir -p "$decision"
}

[ "$mode" != --auto ] || mode=
if [ -n "$mode" ]; then
    command -v kdialog >/dev/null || fail 'Run fontreal-wine without options or install KDialog.'
    kdialog --title 'Fontreal Wine Setup' --yesno "Enable ClearType with contrast 1400 in $WINEPREFIX?

Close Wine applications before you continue. This keeps your RGB or BGR setting.
You can run Fontreal Wine Setup again from the application menu." || {
        [ "$?" = 1 ] || exit 1
        remember
        exit 0
    }
fi

desktop='HKCU\Control Panel\Desktop'
# Java reads contrast as soon as ClearType is enabled.
wine reg add "$desktop" /v FontSmoothingGamma /t REG_DWORD /d 1400 /f &&
wine reg add "$desktop" /v FontSmoothingType /t REG_DWORD /d 2 /f &&
wine reg add "$desktop" /v FontSmoothing /t REG_SZ /d 2 /f ||
    fail 'Wine could not apply all settings. Close your Wine applications and run Fontreal Wine Setup again.'

remember
if [ -n "$mode" ]; then
    kdialog --title 'Fontreal Wine Setup' --msgbox 'ClearType is enabled. Reopen your Wine applications normally.'
else
    echo 'ClearType is enabled. Reopen your Wine applications normally.'
fi
