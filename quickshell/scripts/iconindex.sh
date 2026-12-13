#!/usr/bin/env bash
# Builds "icon-name<TAB>path" for every icon installed in the themes on this
# machine, choosing the best candidate per name. Cached in $XDG_CACHE_HOME and
# rebuilt only when a theme directory changes.
set -u

cache="${XDG_CACHE_HOME:-$HOME/.cache}/qs-win11-icons.tsv"

if [ -s "$cache" ]; then
    newer=$(find "$HOME/.local/share/icons" /usr/share/icons /usr/share/pixmaps \
        -maxdepth 1 -newer "$cache" 2>/dev/null | head -n 1)
    if [ -z "$newer" ]; then
        cat "$cache"
        exit 0
    fi
fi

roots=""
for base in "$HOME/.local/share/icons" /usr/share/icons; do
    [ -d "$base" ] || continue
    for t in "$base"/*; do
        [ -d "$t" ] || continue
        # Themes lay their directories out both as size/context (Papirus,
        # Adwaita: 48x48/apps) and as context/size (Win11: apps/48).
        for s in 48x48 64x64 512x512 256x256 128x128 48 32 32x32 24 24x24 22 22x22 16 16x16 64 scalable symbolic; do
            for c in apps actions status devices places notifications panel; do
                [ -d "$t/$s/$c" ] && roots="$roots $t/$s/$c"
                [ -d "$t/$c/$s" ] && roots="$roots $t/$c/$s"
            done
        done
    done
done
[ -d /usr/share/pixmaps ] && roots="$roots /usr/share/pixmaps"

mkdir -p "$(dirname "$cache")"

find -L $roots -maxdepth 1 \( -name '*.svg' -o -name '*.png' \) 2>/dev/null |
    awk -F/ '
    {
        f = $NF
        sub(/\.(svg|png)$/, "", f)
        p = $0
        sc = 0
        if (p ~ /\.svg$/) sc += 40
        if (p ~ /48x48|\/48\//) sc += 30
        else if (p ~ /64x64|\/64\//) sc += 26
        else if (p ~ /256x256|\/256\//) sc += 25
        else if (p ~ /128x128|\/128\//) sc += 23
        else if (p ~ /512x512|\/512\//) sc += 21
        else if (p ~ /32x32|\/32\//) sc += 24
        else if (p ~ /24x24|\/24\//) sc += 22
        else if (p ~ /22x22|\/22\//) sc += 20
        else if (p ~ /16x16|\/16\//) sc += 14
        else if (p ~ /scalable/) sc += 16
        if (p ~ /symbolic/) sc += 4
        if (p ~ /Papirus-Dark/) sc += 6
        # The Win11 theme is the one this rice is styled for, so its glyphs
        # (#363636, correct for the light bar) win over the Papirus-Dark ones.
        if (p ~ /\/icons\/Win11\//) sc += 60
        if (p ~ /\/icons\/Win11-dark\//) sc += 40
        if (!(f in best) || sc > best[f]) { best[f] = sc; path[f] = p }
    }
    END { for (f in path) print f "\t" path[f] }' |
    tee "$cache"
