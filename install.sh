#!/usr/bin/env bash
# This file ships alongside the packages as a GitHub release asset.
set -euo pipefail

die() { echo "Fontreal: $*" >&2; exit 1; }

fetch() {
    if [[ -n $local_dir ]]; then
        cp -- "$local_dir/$1" "$work/$1"
    else
        curl -qfsSL --proto '=https' --proto-redir '=https' \
            "https://github.com/calculatetech/fontreal/releases/download/v$version/$1" -o "$work/$1"
    fi
}

main() {
    (( EUID != 0 )) || die 'Run as your desktop user. Only package installation uses sudo.'
    local version=3.2.1 local_dir='' bin=/usr/bin package
    if (( $# )); then
        [[ $# == 2 && $1 == --local && -d ${2-} ]] || die 'Usage: install.sh [--local RELEASE_DIRECTORY]'
        local_dir=$2
    fi
    [[ $(uname -m) == x86_64 ]] || die 'Only x86-64 packages are available.'
    local ID='' VERSION_ID=''
    . /etc/os-release
    case "$ID:$VERSION_ID" in
        debian:13|ubuntu:26.04) package="fontreal_${version}_amd64.deb" ;;
        fedora:4[345]|opensuse-leap:16.[01]) package="fontreal-$version-1.x86_64.rpm" ;;
        arch:*|cachyos:*) package="fontreal-$version-1-x86_64.pkg.tar.zst" ;;
        kde-linux:*) package="fontreal-$version-kde-linux-x86_64.tar.zst"
                     bin=/var/lib/extensions/fontreal/usr/bin ;;
        *) die "Unsupported system: $ID $VERSION_ID" ;;
    esac

    echo "Installing $package and checking this account for supported Firefox-based browsers and Wine."
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    fetch SHA256SUMS
    fetch "$package"
    local digest file="$work/$package"
    digest=$(awk -v name="$package" 'NF == 2 && $2 == name {print $1}' "$work/SHA256SUMS")
    [[ $digest =~ ^[a-fA-F0-9]{64}$ ]] || die "Missing or ambiguous checksum for $package"
    (cd "$work" && printf '%s  %s\n' "$digest" "$package" | sha256sum -c -)

    local options=()
    case "$ID" in
        debian|ubuntu) sudo apt-get -y install --reinstall "$file" ;;
        fedora)
            local action=install
            if rpm -q "fontreal-$version-1.x86_64" >/dev/null; then action=reinstall; fi
            [[ -z $local_dir ]] || options+=('--disablerepo=*')
            sudo dnf -y "${options[@]}" "$action" "$file" ;;
        opensuse-leap)
            [[ -z $local_dir ]] || options+=(--no-refresh)
            sudo zypper --non-interactive "${options[@]}" install --allow-unsigned-rpm --force "$file" ;;
        arch|cachyos) sudo pacman -U --noconfirm "$file" ;;
        kde-linux) sudo tar --zstd --no-overwrite-dir -xf "$file" -C / ;;
    esac

    local status=0
    "$bin/fontreal-browser" || status=1
    "$bin/fontreal-wine" --auto || status=1
    echo
    echo 'IMPORTANT: Set your subpixel layout in Plasma System Settings → Fonts.'
    echo 'Enable anti-aliasing, choose the layout that matches your display and click Apply.'
    echo 'None uses grayscale. The wrong layout can leave colored edges around letters.'
    local answer
    if [[ -t 0 && -t 1 && -t 2 && :${XDG_CURRENT_DESKTOP-}: == *:KDE:* ]] &&
       command -v systemsettings >/dev/null &&
       read -r -p 'Open the Fonts page in System Settings now? [y/N] ' answer &&
       [[ ${answer,,} == y || ${answer,,} == yes ]]; then
        systemsettings kcm_fonts >/dev/null 2>&1 || echo 'Open System Settings → Fonts manually.' >&2
    fi
    if [[ $ID == kde-linux ]]; then
        echo 'Reboot to activate the KDE Linux extension.'
    else
        echo 'Sign out and back in to activate Fontreal in Plasma.'
    fi
    return "$status"
}

main "$@"
