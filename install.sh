#!/usr/bin/env bash
# Windows 11 Mica rice for Quickshell - optional installer.
# Nothing here runs automatically; review it, then run ./install.sh yourself.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
FONT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fonts"

log() { printf '\033[1;34m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m::\033[0m %s\n' "$*"; }

need() {
    command -v "$1" >/dev/null 2>&1 || {
        warn "missing dependency: $1"
        return 1
    }
}

# ---------------------------------------------------------------------------
# 1. Windows 11 icon theme
# ---------------------------------------------------------------------------
install_icons() {
    if [ -d "$ICON_DIR/Win11" ]; then
        log "Win11 icon theme already installed in $ICON_DIR"
    else
        need git || return 0
        log "Cloning win11-icon-theme into /tmp/win11-icons"
        rm -rf /tmp/win11-icons
        git clone --depth=1 https://github.com/yeyushengfan258/win11-icon-theme /tmp/win11-icons
        log "Installing icon theme"
        (cd /tmp/win11-icons && ./install.sh)
    fi

    if command -v gsettings >/dev/null 2>&1; then
        log "Setting GTK icon theme to Win11"
        gsettings set org.gnome.desktop.interface icon-theme 'Win11' || warn "gsettings failed (no GNOME settings daemon?)"
    else
        warn "gsettings not found; set the icon theme in your GTK settings manually"
    fi
}

# ---------------------------------------------------------------------------
# 2. Segoe UI Variable
# ---------------------------------------------------------------------------
install_font() {
    if fc-list 2>/dev/null | grep -qi 'segoe'; then
        log "A Segoe font is already installed"
        return 0
    fi

    for helper in yay paru; do
        if command -v "$helper" >/dev/null 2>&1; then
            log "Installing ttf-segoe-ui-variable with $helper"
            if "$helper" -S --needed --noconfirm ttf-segoe-ui-variable; then
                # Make the new font visible to running apps without a logout.
                fc-cache -f >/dev/null 2>&1 || true
                return 0
            fi
        fi
    done

    warn "No AUR helper found (yay/paru) and no Segoe font installed."
    warn "Either install 'ttf-segoe-ui-variable' from the AUR, or drop the"
    warn "Segoe UI Variable .ttf files into $FONT_DIR and run: fc-cache -fv"
    warn "The shell falls back to Microsoft Sans Serif / your default sans font."
}

# ---------------------------------------------------------------------------
# 3. Quickshell config
# ---------------------------------------------------------------------------
install_config() {
    if [ -e "$CONFIG_DIR" ] && [ ! -L "$CONFIG_DIR" ]; then
        local backup="${CONFIG_DIR}.bak.$(date +%Y%m%d-%H%M%S)"
        warn "$CONFIG_DIR exists; moving it to $backup"
        mv "$CONFIG_DIR" "$backup"
    fi

    mkdir -p "$(dirname "$CONFIG_DIR")"
    ln -sfn "$HERE/quickshell" "$CONFIG_DIR"
    log "Linked $CONFIG_DIR -> $HERE/quickshell"
}

# ---------------------------------------------------------------------------
# 4. Hyprland window rules
# ---------------------------------------------------------------------------
# These rules belong to the machine that runs the rice, so the installer writes
# them instead of leaving a hand-edit in someone else's config.
HYPR_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
RULE_MARKER="win11-mica-rice: floating windows"

install_window_rules() {
    local lua="$HYPR_DIR/hyprland.lua"
    local conf="$HYPR_DIR/hyprland.conf"

    if [ -f "$lua" ]; then
        if grep -qF "$RULE_MARKER" "$lua"; then
            log "Hyprland window rules already in $lua"
            return 0
        fi
        cp "$lua" "$lua.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$lua" <<'LUA'

-- win11-mica-rice: floating windows
-- Apps open as centred floating windows of a fixed size, so a taskbar button
-- always finds its window where it left it.
hl.window_rule({
  match  = { class = ".*" },
  float  = true,
  center = true,
  size   = "1180 600",
})
LUA
        log "Added the floating-window rule to $lua (backup next to it)"
    elif [ -f "$conf" ]; then
        if grep -qF "$RULE_MARKER" "$conf"; then
            log "Hyprland window rules already in $conf"
            return 0
        fi
        cp "$conf" "$conf.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$conf" <<'CONF'

# win11-mica-rice: floating windows
windowrule = float on, center on, size 1180 600, match:class .*
CONF
        log "Added the floating-window rule to $conf (backup next to it)"
    else
        warn "No hyprland.lua or hyprland.conf in $HYPR_DIR; skipped the window rules"
    fi
}

# ---------------------------------------------------------------------------
# 4b. Blur: make Hyprland blur the shell layers
# ---------------------------------------------------------------------------
# Every surface of the shell is translucent mica. On a bare Hyprland the blur
# is off and no layer is listed for it, so the bar and the flyouts look flat.
# This adds the blur settings and one layer rule per shell namespace.
BLUR_MARKER="win11-mica-rice: blur"
BLUR_LAYERS="win11-(taskbar|startmenu|quicksettings|notifications|tray|toast)"

install_blur() {
    local lua="$HYPR_DIR/hyprland.lua"
    local conf="$HYPR_DIR/hyprland.conf"

    if [ -f "$lua" ]; then
        if grep -qF "$BLUR_MARKER" "$lua"; then
            log "Blur rules already in $lua"
            return 0
        fi
        cp "$lua" "$lua.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$lua" <<'LUA'

-- win11-mica-rice: blur
-- The shell surfaces are translucent, so the desktop behind them has to be
-- blurred. Windows 11 calls this mica. Without these rules the bar and the
-- flyouts look flat and washed out.
hl.config({
  decoration = {
    blur = {
      enabled           = true,
      size              = 8,
      passes            = 3,
      new_optimizations = true,
      xray              = false,
      noise             = 0.0117,
      contrast          = 0.8916,
      brightness        = 1.0,
      vibrancy          = 0.1696,
    },
  },
})

local win11Layers = {
  "win11-taskbar",
  "win11-startmenu",
  "win11-quicksettings",
  "win11-notifications",
  "win11-tray",
  "win11-toast",
}

for _, space in ipairs(win11Layers) do
  hl.layer_rule({
    name         = "win11-blur-" .. space,
    match        = { namespace = space },
    blur         = true,
    ignore_alpha = 0.1,
  })
end
LUA
        log "Added the blur settings and layer rules to $lua (backup next to it)"
    elif [ -f "$conf" ]; then
        if grep -qF "$BLUR_MARKER" "$conf"; then
            log "Blur rules already in $conf"
            return 0
        fi
        cp "$conf" "$conf.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$conf" <<CONF

# $BLUR_MARKER
decoration {
    blur {
        enabled = true
        size = 8
        passes = 3
        new_optimizations = true
        xray = false
    }
}

layerrule = blur, $BLUR_LAYERS
layerrule = ignorealpha 0.1, $BLUR_LAYERS
CONF
        log "Added the blur settings and layer rules to $conf (backup next to it)"
    else
        warn "No hyprland.lua or hyprland.conf in $HYPR_DIR; skipped the blur rules"
    fi
}

# ---------------------------------------------------------------------------
# 5. Keybinding: SUPER opens the Start menu
# ---------------------------------------------------------------------------
# The shell answers on its IPC socket (see the IpcHandler in shell.qml), so the
# key only has to call `qs ipc call`. Written for the machine that runs the
# rice, like the window rules above.
BIND_MARKER="win11-mica-rice: Super opens Start"
BIND_CMD="qs ipc call win11rice toggleStartMenu"

install_keybindings() {
    local lua="$HYPR_DIR/hyprland.lua"
    local conf="$HYPR_DIR/hyprland.conf"

    if [ -f "$lua" ]; then
        if grep -qF "$BIND_MARKER" "$lua"; then
            log "SUPER keybinding already in $lua"
            return 0
        fi
        cp "$lua" "$lua.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$lua" <<LUA

-- $BIND_MARKER
-- The Windows key alone opens the Start menu, as on Windows. A modifier-only
-- bind needs the target modmask plus the release flag.
hl.bind("SUPER + SUPER_L", hl.dsp.exec_cmd("$BIND_CMD"), { release = true })
LUA
        log "Added the SUPER keybinding to $lua (backup next to it)"
    elif [ -f "$conf" ]; then
        if grep -qF "$BIND_MARKER" "$conf"; then
            log "SUPER keybinding already in $conf"
            return 0
        fi
        cp "$conf" "$conf.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$conf" <<CONF

# $BIND_MARKER
# bindr: a modifiers-only bind fires on release, as recommended for Super.
bindr = SUPER, Super_L, exec, $BIND_CMD
CONF
        log "Added the SUPER keybinding to $conf (backup next to it)"
    else
        warn "No hyprland.lua or hyprland.conf in $HYPR_DIR; skipped the SUPER keybinding"
    fi
}

# ---------------------------------------------------------------------------
# 5b. Autostart: start the shell with the session
# ---------------------------------------------------------------------------
AUTOSTART_MARKER="win11-mica-rice: autostart"

install_autostart() {
    local lua="$HYPR_DIR/hyprland.lua"
    local conf="$HYPR_DIR/hyprland.conf"

    if [ -f "$lua" ]; then
        if grep -qF "$AUTOSTART_MARKER" "$lua"; then
            log "Autostart already in $lua"
            return 0
        fi
        cp "$lua" "$lua.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$lua" <<LUA

-- $AUTOSTART_MARKER
-- Start the taskbar with the session (the config is linked to ~/.config/quickshell).
hl.on("hyprland.start", function ()
  hl.exec_cmd("qs")
end)
LUA
        log "Added the autostart to $lua (backup next to it)"
    elif [ -f "$conf" ]; then
        if grep -qF "$AUTOSTART_MARKER" "$conf"; then
            log "Autostart already in $conf"
            return 0
        fi
        cp "$conf" "$conf.bak.$(date +%Y%m%d-%H%M%S)"
        cat >> "$conf" <<CONF

# $AUTOSTART_MARKER
exec-once = qs
CONF
        log "Added the autostart to $conf (backup next to it)"
    else
        warn "No hyprland.lua or hyprland.conf in $HYPR_DIR; skipped the autostart"
    fi
}

# ---------------------------------------------------------------------------
# 6. Dependencies the shell needs
# ---------------------------------------------------------------------------
# Nothing is installed here (that needs root). The script reports what is
# missing and the exact command that installs it.
check_pkg() {
    if command -v pacman >/dev/null 2>&1; then
        pacman -Qq "$1" >/dev/null 2>&1
    else
        return 0
    fi
}

describe_dependencies() {
    local missing=()
    local aur=()
    local services=()

    log "Checking dependencies"

    if ! command -v qs >/dev/null 2>&1; then
        missing+=(quickshell)
    fi
    if ! command -v wpctl >/dev/null 2>&1 && ! command -v pactl >/dev/null 2>&1; then
        missing+=(pipewire wireplumber)
    fi
    if [ ! -d /usr/share/icons/Papirus ]; then
        missing+=(papirus-icon-theme)
    fi
    if ! command -v paplay >/dev/null 2>&1 && ! command -v pw-play >/dev/null 2>&1; then
        missing+=(libpulse)
    fi
    if ! command -v fc-list >/dev/null 2>&1; then
        missing+=(fontconfig)
    fi
    if ! command -v hyprsunset >/dev/null 2>&1; then
        missing+=(hyprsunset)
    fi

    # Quick Settings controls the radios through the command line tools, so the
    # daemons and their clients have to be there.
    if ! command -v iwctl >/dev/null 2>&1; then
        missing+=(iwd)
    fi
    if ! command -v bluetoothctl >/dev/null 2>&1; then
        missing+=(bluez bluez-utils)
    fi
    # gsettings switches the GTK colour scheme for the dark mode tile.
    if ! command -v gsettings >/dev/null 2>&1; then
        missing+=(glib2)
    fi

    if ! fc-list 2>/dev/null | grep -qi segoe; then
        aur+=(ttf-segoe-ui-variable)
    fi

    # Packages alone do not give the tiles a radio to talk to.
    local service
    for service in iwd bluetooth; do
        if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet "$service"; then
            services+=("$service")
        fi
    done

    if [ ${#missing[@]} -eq 0 ] && [ ${#aur[@]} -eq 0 ] && [ ${#services[@]} -eq 0 ]; then
        log "All dependencies are present"
        return 0
    fi

    if [ ${#missing[@]} -gt 0 ]; then
        warn "Missing packages: ${missing[*]}"
        warn "Install them with: sudo pacman -S ${missing[*]}"
    fi
    if [ ${#aur[@]} -gt 0 ]; then
        warn "Missing AUR packages: ${aur[*]}"
        warn "Install them with: yay -S ${aur[*]}  (or paru)"
    fi
    if [ ${#services[@]} -gt 0 ]; then
        warn "Services not running: ${services[*]}"
        warn "Start them with: sudo systemctl enable --now ${services[*]}"
    fi
    warn "hyprsunset is optional: only the Night light tile needs it."
}

install_icons
install_font
install_config
install_window_rules
install_blur
install_keybindings
install_autostart
describe_dependencies

cat <<'EOF'

Done. Reload Hyprland so the window rules and the SUPER keybinding apply:

    hyprctl reload

The Windows key alone now opens the Start menu (through
`qs ipc call win11rice toggleStartMenu`).

Quick Settings drives Wi-Fi through iwd (iwctl) and Bluetooth through BlueZ
(bluetoothctl), and switches the GTK 3/4 apps to dark mode. It needs those
daemons running: sudo systemctl enable --now iwd bluetooth

Then start the shell with:

    qs -p ~/.config/quickshell

Tip: add it to your Hyprland config so it starts with the session:

    exec-once = qs -p ~/.config/quickshell

See README.md for the pinned apps, font fallbacks and keybindings.
EOF
