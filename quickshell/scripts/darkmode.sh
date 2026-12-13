#!/usr/bin/env bash
# Dark mode for the whole desktop: the GTK 3 and GTK 4 apps plus the shell,
# which reads the saved state at start-up.
#
#   darkmode.sh on    GTK apps go dark, state saved as "on"
#   darkmode.sh off   GTK apps go light, state saved as "off"
#   darkmode.sh get   prints the saved state (off when nothing is saved)
#
# Nothing here needs root. gsettings is optional: the settings.ini files work
# without a GNOME settings daemon, which a bare Hyprland session does not have.
set -u

STATE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/win11-mica-rice"
STATE_FILE="$STATE_DIR/dark"
THEME_BACKUP="$STATE_DIR/gtk-theme"

# Sets key=value in a GTK settings.ini without touching the other keys.
set_ini() {
    local file="$1" key="$2" value="$3"

    mkdir -p "$(dirname "$file")"
    [ -f "$file" ] || printf '[Settings]\n' > "$file"
    # The keys have to sit inside [Settings], the only section GTK reads here.
    if ! grep -q '^\[Settings\]' "$file"; then
        printf '[Settings]\n' | cat - "$file" > "$file.tmp.$$"
        mv "$file.tmp.$$" "$file"
    fi

    awk -v k="$key" -v v="$value" '
        BEGIN { done = 0 }
        $0 ~ "^[ \t]*" k "=" { print k "=" v; done = 1; next }
        { print }
        END { if (!done) print k "=" v }
    ' "$file" > "$file.tmp.$$" && mv "$file.tmp.$$" "$file"
}

gset() {
    command -v gsettings >/dev/null 2>&1 || return 0
    gsettings set "org.gnome.desktop.interface" "$1" "$2" 2>/dev/null || true
}

gget() {
    command -v gsettings >/dev/null 2>&1 || return 0
    gsettings get "org.gnome.desktop.interface" "$1" 2>/dev/null | tr -d "'"
}

theme_exists() {
    [ -d "/usr/share/themes/$1" ] && return 0
    [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/themes/$1" ] && return 0
    [ -d "$HOME/.themes/$1" ] && return 0
    return 1
}

apply_gtk() {
    local dark="$1" theme value

    if [ "$dark" = "on" ]; then
        # Remember what the user had, so "off" restores it instead of guessing.
        if [ ! -f "$THEME_BACKUP" ]; then
            theme=$(gget gtk-theme)
            [ -n "$theme" ] && printf '%s\n' "$theme" > "$THEME_BACKUP"
        fi

        # libadwaita / GTK 4 apps follow the colour scheme.
        gset color-scheme "prefer-dark"
        # GTK 3 apps get the dark variant from the prefer-dark flag below; stock
        # Adwaita ships it. A separate dark theme is only named when it is
        # really installed, otherwise GTK would warn and fall back.
        if theme_exists Adwaita-dark; then
            gset gtk-theme "Adwaita-dark"
        fi
        value=1
    else
        gset color-scheme "prefer-light"

        theme=""
        [ -f "$THEME_BACKUP" ] && theme=$(head -n 1 "$THEME_BACKUP")
        [ -n "$theme" ] && gset gtk-theme "$theme"
        value=0
    fi

    # No settings daemon: GTK 3 and GTK 4 read this file at start-up. The theme
    # name is left alone, so a custom theme keeps working.
    local dir
    for version in 3.0 4.0; do
        dir="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-$version"
        set_ini "$dir/settings.ini" gtk-application-prefer-dark-theme "$value"
    done
}

case "${1:-get}" in
    on)
        mkdir -p "$STATE_DIR"
        printf 'on\n' > "$STATE_FILE"
        apply_gtk on
        ;;
    off)
        mkdir -p "$STATE_DIR"
        printf 'off\n' > "$STATE_FILE"
        apply_gtk off
        ;;
    get)
        if [ -f "$STATE_FILE" ]; then
            cat "$STATE_FILE"
        else
            echo off
        fi
        ;;
    *)
        echo "usage: darkmode.sh on|off|get" >&2
        exit 2
        ;;
esac
