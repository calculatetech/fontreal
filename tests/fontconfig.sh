#!/usr/bin/env bash
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/conf.d"
cp "$(dirname "$0")"/../integrations/fontconfig/*-fontreal-outlines.conf "$tmp/conf.d/"
export FONTCONFIG_FILE="$tmp/fonts.conf"

match() {
    cat >"$FONTCONFIG_FILE" <<EOF
<fontconfig>
  <include>/etc/fonts/fonts.conf</include>
  <match target="font">
    <edit name="outline" mode="assign"><bool>$outline</bool></edit>
    <edit name="scalable" mode="assign"><bool>$scalable</bool></edit>
    <edit name="color" mode="assign"><bool>$color</bool></edit>
    <edit name="antialias" mode="assign"><bool>$aa</bool></edit>
    <edit name="antialias" mode="append"><bool>true</bool></edit>
    <edit name="embeddedbitmap" mode="assign"><bool>$bitmap</bool></edit>
  </match>
  $1
  $override
</fontconfig>
EOF
    fc-match -f '%{file}|%{index}|%{family}|%{style}|%{pixelsize}|%{hinting}|%{hintstyle}|%{rgba}|%{antialias}|%{outline}|%{scalable}|%{color}|%{embeddedbitmap}' 'sans-serif:pixelsize=15'
}

check() {
    local outline=$1 scalable=$2 color=$3 aa=$4 bitmap=$5 expected=$6 override=${7-}
    local before after
    before=$(match '')
    after=$(match "<include>$tmp/conf.d</include>")
    if [[ $before != *"|$aa,True|$outline|$scalable|$color|$bitmap" ||
          $after != "${before%|*}|$expected" ]]; then
        printf 'Expected embeddedbitmap=%s\nBefore %s\nAfter  %s\n' "$expected" "$before" "$after" >&2
        exit 1
    fi
}

# Outline, scalable, color, antialias, initial preference, expected preference.
check True  True  False True  True  False
check True  True  False True  False False
check False True  False True  True  True
check True  False False True  True  True
check True  True  True  True  True  True
check False True  True  True  True  True
check False False False True  True  True
check True  True  False False True  True
check True  True  False True  True  True \
    '<match target="font"><edit name="embeddedbitmap" mode="assign"><bool>true</bool></edit></match>'

# User font rules load at 50 on Debian and Arch and at 56 on openSUSE.
for order in 50 56; do
    user="$tmp/conf.d/$order-user.conf"
    cat >"$user" <<'EOF'
<fontconfig>
  <match target="font">
    <test name="pixelsize"><double>15</double></test>
    <edit name="antialias" mode="assign"><bool>false</bool></edit>
  </match>
</fontconfig>
EOF
    outline=True scalable=True color=False aa=True bitmap=True override=''
    before=$(match "<include>$user</include>")
    after=$(match "<include>$tmp/conf.d</include>")
    [[ $before == *'|False|True|True|False|True' && $after == "$before" ]]
    rm "$user"
done
