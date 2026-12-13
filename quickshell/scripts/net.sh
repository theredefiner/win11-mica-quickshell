#!/usr/bin/env bash
# Network backend for the Quick Settings flyout.
# Wi-Fi goes through iwd (iwctl), Bluetooth through BlueZ (bluetoothctl), and
# Ethernet is read from sysfs. Every answer is plain text, one line per field,
# so the QML side needs no libraries beyond the command line tools.
set -u

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
# iwctl colours its tables even when the output is piped, and the escape codes
# end up glued to the last column ("station\x1b[0m"). Strip them first.
iwc() {
    iwctl "$@" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g'
}

wifi_device() {
    local dev=""
    dev=$(iwc device list | awk '$NF == "station" { print $1; exit }')
    if [ -z "$dev" ]; then
        dev=$(iwc station list | awk 'NR > 4 && NF { print $1; exit }')
    fi
    printf '%s' "${dev:-wlan0}"
}

wifi_powered() {
    local state
    state=$(iwc device list | awk -v d="$1" '$1 == d { print $3; exit }')
    [ "$state" = "on" ] && printf '1' || printf '0'
}

# Name of the wired interface that has a cable in it, if any. Wi-Fi, bridges,
# virtual links and containers are skipped.
eth_iface() {
    local dir name
    for dir in /sys/class/net/*; do
        name=${dir##*/}
        case "$name" in
            lo|wl*|ww*|docker*|veth*|br-*|virbr*|tap*|tun*|wg*|podman*|cni*) continue ;;
        esac
        if [ "$(cat "$dir/carrier" 2>/dev/null)" = "1" ]; then
            printf '%s' "$name"
            return
        fi
    done
}

station_field() {
    iwc station "$1" show |
        sed -n "s/^ *$2  *//p" |
        head -n 1 |
        sed 's/ *$//'
}

rssi_percent() {
    local rssi="${1:-0}" percent=0
    case "$rssi" in
        ''|*[!-0-9]*) rssi=0 ;;
    esac
    percent=$(( (rssi + 100) * 2 ))
    [ "$percent" -lt 0 ] && percent=0
    [ "$percent" -gt 100 ] && percent=100
    printf '%s' "$percent"
}

bt_powered() {
    local state
    state=$(bluetoothctl show 2>/dev/null |
        sed -n 's/^[[:space:]]*Powered:[[:space:]]*//p' | head -n 1)
    [ "$state" = "yes" ] && printf '1' || printf '0'
}

bt_connected_name() {
    bluetoothctl devices Connected 2>/dev/null |
        sed -n 's/^Device [0-9A-Fa-f:]* //p' | head -n 1
}

# Same table iwctl prints, but parsed by column position: SSIDs contain spaces,
# so splitting on whitespace would tear them apart.
parse_iwctl_table() {
    awk '
        /Network name/ { sec = index($0, "Security"); next }
        /^ *Name /     { sec = index($0, "Security"); next }
        !sec || /^-+$/ || /Available networks/ || /Known networks/ || NF == 0 { next }
        {
            line = $0
            name = substr(line, 1, sec - 1)
            security = substr(line, sec)
            current = 0
            if (name ~ />/) current = 1
            gsub(/[ >]+/, " ", name)
            gsub(/^ +| +$/, "", name)
            gsub(/^ +| +$/, "", security)
            if (name == "") next
            print name "\t" security "\t" current
        }'
}

# ---------------------------------------------------------------------------
# status: one key=value pair per line, read by Network.qml
# ---------------------------------------------------------------------------
cmd_status() {
    local dev wifi_on eth ssid strength state bt

    dev=$(wifi_device)
    wifi_on=$(wifi_powered "$dev")
    eth=$(eth_iface)
    ssid=$(station_field "$dev" "Connected network")
    state=$(station_field "$dev" "State")
    strength=0
    if [ "$state" = "connected" ]; then
        strength=$(rssi_percent "$(station_field "$dev" "RSSI" | awk '{print $1}')")
    fi
    bt=$(bt_powered)

    printf 'iface=%s\n' "$dev"
    printf 'wifi_on=%s\n' "$wifi_on"
    printf 'wifi_state=%s\n' "${state:-off}"
    printf 'ssid=%s\n' "$ssid"
    printf 'strength=%s\n' "$strength"
    printf 'eth_up=%s\n' "$([ -n "$eth" ] && echo 1 || echo 0)"
    printf 'eth_iface=%s\n' "$eth"
    printf 'bt_on=%s\n' "$bt"
    printf 'bt_device=%s\n' "$(bt_connected_name)"

    # The link that carries the traffic decides the tray icon, the way Windows
    # prefers a cable over Wi-Fi.
    if [ -n "$eth" ]; then
        printf 'type=ethernet\n'
    elif [ "$wifi_on" = "1" ] && [ "$state" = "connected" ]; then
        printf 'type=wifi\n'
    elif [ "$wifi_on" = "1" ]; then
        printf 'type=wifi\n'
    else
        printf 'type=none\n'
    fi
}

# ---------------------------------------------------------------------------
# Wi-Fi
# ---------------------------------------------------------------------------
cmd_wifi_list() {
    local dev saved
    dev=$(wifi_device)
    saved=$(iwc known-networks list | parse_iwctl_table | cut -f1)

    iwc station "$dev" get-networks | parse_iwctl_table |
        while IFS=$'\t' read -r name security current; do
            local signal=0 stars=0 is_saved=0
            stars=$(printf '%s' "$security" | grep -o '\*' | wc -l)
            signal=$(( stars * 25 ))
            security=$(printf '%s' "$security" | sed 's/ *\**$//')
            printf '%s\n' "$saved" | grep -Fxq -- "$name" && is_saved=1
            printf '%s\t%d\t%s\t%d\t%s\n' "$name" "$signal" "$security" "$is_saved" "$current"
        done |
        sort -t$'\t' -k5,5nr -k4,4nr -k2,2nr
}

cmd_wifi_scan() {
    iwc station "$(wifi_device)" scan
}

cmd_wifi_connect() {
    local dev ssid pass
    dev=$(wifi_device)
    ssid="${1:-}"
    pass="${2:-}"
    [ -n "$ssid" ] || { echo "No network selected" >&2; exit 1; }
    if [ -n "$pass" ]; then
        iwc station "$dev" connect "$ssid" --passphrase "$pass"
    else
        iwc station "$dev" connect "$ssid"
    fi
}

cmd_wifi_disconnect() {
    iwc station "$(wifi_device)" disconnect
}

cmd_wifi_power() {
    local dev state
    dev=$(wifi_device)
    state="${1:-on}"
    iwc device "$dev" set-property Powered "$state"
}

# ---------------------------------------------------------------------------
# Bluetooth
# ---------------------------------------------------------------------------
cmd_bt_list() {
    local paired connected
    paired=$(bluetoothctl devices Paired 2>/dev/null | awk '{ print $2 }')
    connected=$(bluetoothctl devices Connected 2>/dev/null | awk '{ print $2 }')

    bluetoothctl devices 2>/dev/null |
        while read -r _ mac rest; do
            [ -n "${mac:-}" ] || continue
            local p=0 c=0
            printf '%s\n' "$paired" | grep -Fxq -- "$mac" && p=1
            printf '%s\n' "$connected" | grep -Fxq -- "$mac" && c=1
            printf '%s\t%s\t%d\t%d\n' "$mac" "${rest:-Unknown device}" "$p" "$c"
        done |
        sort -t$'\t' -k4,4nr -k3,3nr -k2,2
}

cmd_bt_connect() {
    local mac="${1:-}"
    [ -n "$mac" ] || { echo "No device selected" >&2; exit 1; }

    if bluetoothctl info "$mac" 2>/dev/null | grep -q 'Connected: yes'; then
        bluetoothctl --timeout 15 disconnect "$mac"
        return
    fi

    if ! bluetoothctl info "$mac" 2>/dev/null | grep -q 'Paired: yes'; then
        bluetoothctl --timeout 25 pair "$mac" || true
        bluetoothctl trust "$mac" >/dev/null 2>&1 || true
    fi
    bluetoothctl --timeout 25 connect "$mac"
}

cmd_bt_power() {
    bluetoothctl power "${1:-on}"
}

cmd_bt_scan() {
    # Detached: discovery runs for 12 s while the panel refreshes its list.
    setsid -f bluetoothctl --timeout 12 scan on >/dev/null 2>&1
    printf 'scanning\n'
}

# ---------------------------------------------------------------------------
case "${1:-status}" in
    status)          cmd_status ;;
    wifi-list)       cmd_wifi_list ;;
    wifi-scan)       cmd_wifi_scan ;;
    wifi-connect)    shift; cmd_wifi_connect "$@" ;;
    wifi-disconnect) cmd_wifi_disconnect ;;
    wifi-power)      shift; cmd_wifi_power "$@" ;;
    bt-list)         cmd_bt_list ;;
    bt-connect)      shift; cmd_bt_connect "$@" ;;
    bt-power)        shift; cmd_bt_power "$@" ;;
    bt-scan)         cmd_bt_scan ;;
    *)
        echo "usage: net.sh status|wifi-list|wifi-scan|wifi-connect SSID [PASS]|wifi-disconnect|wifi-power on|off|bt-list|bt-connect MAC|bt-power on|off|bt-scan" >&2
        exit 2
        ;;
esac
