# Windows 11 Pink Light Mica — Quickshell rice

A Windows 11 style desktop shell for Hyprland, built with [Quickshell](https://quickshell.org).
Pink light-mode Mica with Hyprland blur, a bottom taskbar (gradient Windows logo,
pill search box, app icons, borderless status icons, hidden-icons chevron, a short
clock and the notification bell in the far right corner), a centered Start menu,
a Quick Settings flyout, a hidden-icons (system tray) flyout and a notification
centre with calendar. The bundled Hyprland rules make apps open as centered
floating windows and raise them above the other floats when their taskbar button
is clicked.

Quick Settings is also the control panel: Wi-Fi networks and Bluetooth devices
are listed and connected through `iwctl` and `bluetoothctl`, the status glyph in
the bar turns into the Ethernet icon when a cable carries the connection, and a
Dark mode tile switches the GTK 3/4 apps and the whole shell to dark at once.

Nothing in this package touches your system until you run `install.sh`.

## Screenshots
<img width="1366" height="768" alt="screenshot1" src="https://github.com/user-attachments/assets/ab9bcdd6-fb2a-4ca0-b361-0836db41c310" />
<img width="1366" height="768" alt="screenshot" src="https://github.com/user-attachments/assets/f6a0e91f-7567-471f-b9cf-15b1aef6956b" />
<img width="1366" height="768" alt="screenshot2" src="https://github.com/user-attachments/assets/336d759e-94d3-4502-907c-e04ecaa48959" />

## Files

```
quickshell/
├── shell.qml              ShellRoot — taskbar, popups, notification server, icon index
├── Theme.qml              pragma Singleton design tokens (light + dark palettes)
├── Icons.qml              pragma Singleton — icon name → file path map
├── Network.qml            pragma Singleton — Wi-Fi / Ethernet / Bluetooth state
├── AppIcon.qml            icon component with a lettered fallback and fake-bold
├── DismissCatcher.qml     invisible full-screen click catcher for the flyouts
├── qmldir                 registers the singletons and components
├── Taskbar.qml            PanelWindow, 48px: logo, search, apps, tray, bell, clock + date
├── StartMenu.qml          floating Start menu: search, pinned grid, power bar
├── QuickSettings.qml      floating flyout: Wi-Fi + Bluetooth lists, tiles, volume
├── NotificationPanel.qml  notification centre: notifications + month calendar
├── NotificationToast.qml  toast that slides in at the bottom right
├── TrayFlyout.qml         hidden icons flyout: the system tray items
├── assets/
│   ├── windows.svg        Windows 11 four-pane logo (Start button)
│   ├── scenes/           time of day art: dawn, day, dusk, night (transparent svg)
│   ├── sounds/           notify.wav, the notification chime
│   └── win11/             Windows 11 status/action icons (see "Bundled icons")
│       └── white/         the same glyphs in white, used in dark mode
└── scripts/
    ├── iconindex.sh       builds and caches the icon index for this machine
    ├── net.sh             iwctl / bluetoothctl backend for Quick Settings
    └── darkmode.sh        GTK 3/4 dark mode switch, saves the state
install.sh                 optional installer (icons, font, config symlink)
```

## Requirements

- Quickshell **0.3.x** (tested against 0.3.2) with the Hyprland, Pipewire,
  SystemTray and UPower modules
- Hyprland 0.55 or newer (the taskbar reads `Quickshell.Hyprland`)
- A PipeWire session for the volume slider, and `paplay` or `pw-play` for the
  notification chime
- `papirus-icon-theme` for the hidden-icons flyout
- `iwd` for the Wi-Fi list (the `iwctl` command), `bluez` and `bluez-utils` for
  Bluetooth (the `bluetoothctl` command), `glib2` for `gsettings` (dark mode)
- Optional: `hyprsunset` for the Night light tile, `loginctl` for Lock

Arch (this is what `install.sh` checks for you):

```bash
sudo pacman -S quickshell pipewire wireplumber papirus-icon-theme libpulse fontconfig \
               iwd bluez bluez-utils glib2
sudo systemctl enable --now iwd bluetooth
```

The tiles talk to the two daemons, so `iwd` and `bluetooth` have to be running.
A NetworkManager setup can keep running next to `iwd`, but `iwctl` only sees
networks that `iwd` manages.

The AUR font is optional and handled by the script:

```bash
yay -S ttf-segoe-ui-variable hyprsunset
```

Font names matter. The AUR package installs the static instances, and Qt sees
only these families:

- `Segoe UI Variable Static Text`
- `Segoe UI Variable Static Small`
- `Segoe UI Variable Static Display`

Real Windows uses the plain names (`Segoe UI Variable`, `... Text`,
`... Display`). Asking for one name that the machine does not have makes Qt
fall back to a plain sans font without a warning. `Theme.qml` reads
`Qt.fontFamilies()` and takes the first family that exists, so the shell shows
Segoe on both kinds of install. The log line is `win11-rice: using font …`.

## Install

```bash
cd win11-mica-rice
chmod +x install.sh
./install.sh
```

The script:

1. Clones `yeyushengfan258/win11-icon-theme` into `/tmp/win11-icons`, runs its
   `install.sh`, then sets `org.gnome.desktop.interface icon-theme` to `Win11`.
2. Checks `fc-list | grep -i segoe`; if nothing is found it tries
   `yay`/`paru -S ttf-segoe-ui-variable`. If no AUR helper exists it prints
   instructions for dropping the fonts into `~/.local/share/fonts` and running
   `fc-cache -fv`.
3. Symlinks `~/.config/quickshell` to this package's `quickshell/` directory
   (an existing directory is moved to `quickshell.bak.<timestamp>`).
4. Appends the floating-window rule to `~/.config/hypr/hyprland.lua` (or
   `hyprland.conf`), after a backup, unless the rule is already there.
5. Adds the blur the shell needs. Every surface is translucent, so on a bare
   Hyprland (blur off, no layer rules) the bar and the flyouts look flat. The
   script turns `decoration:blur` on and adds one rule per shell layer:
   `hl.layer_rule({ match = { namespace = "win11-taskbar" }, blur = true,
   ignore_alpha = 0.1 })` and the same for `win11-startmenu`,
   `win11-quicksettings`, `win11-notifications`, `win11-tray` and
   `win11-toast`. Old syntax: `layerrule = blur, win11-...` plus a
   `decoration { blur { enabled = true } }` block.
6. Adds the SUPER keybinding that opens the Start menu (same file, same marker
   and backup rules): `hl.bind("SUPER + SUPER_L", hl.dsp.exec_cmd("qs ipc call
   win11rice toggleStartMenu"), { release = true })`, or `bindr = SUPER,
   Super_L, exec, qs ipc call win11rice toggleStartMenu` for `hyprland.conf`.
   A modifier-only bind needs the target modmask and the release flag; with the
   old hyprlang syntax that flag is written as `bindr` instead of `bind`.
7. Adds the autostart to the same file: `hl.on("hyprland.start", function ()
   hl.exec_cmd("qs") end)` for Lua, or `exec-once = qs` for `hyprland.conf`.
8. Reports missing dependencies and the exact command that installs them (it
   installs nothing itself, that needs root). That list now includes `iwd`,
   `bluez`/`bluez-utils` and `glib2` for the Wi-Fi, Bluetooth and dark mode
   controls, plus the `sudo systemctl enable --now iwd bluetooth` line when one
   of those services is not running.

Run `hyprctl reload` after the install so the rules and the keybinding apply.

Run it by hand instead, if you prefer:

```bash
ln -sfn "$PWD/quickshell" ~/.config/quickshell
```

## Run

```bash
qs -p ~/.config/quickshell
```

The installer adds the autostart for you. To do it by hand, add this to your
Hyprland config (Lua: `hl.on("hyprland.start", function () hl.exec_cmd("qs")
end)`, hyprlang: `exec-once = qs`).

## Control from outside

The shell answers on Quickshell's IPC socket. This is what the SUPER key uses:

```bash
qs ipc call win11rice toggleStartMenu   # SUPER opens/closes the Start menu
qs ipc call win11rice openStartMenu
qs ipc call win11rice closeAll
qs ipc call win11rice toggleQuickSettings
qs ipc call win11rice toggleNotifications
```

`qs ipc` needs the default config (`~/.config/quickshell`). When the shell was
started with `-p`, pass the same path: `qs ipc -p <dir> call ...`.

## Using it

| Element | Action |
| --- | --- |
| Start button (⊞) | toggles the Start menu |
| Search box | pill next to the logo with a small time of day picture on its right end; opens the Start menu with the search field focused, widens and takes the accent border on hover |
| App icon | focuses the app's window (raising it above other floating windows) and launches the pinned app when it is closed |
| Volume / network / battery icons | borderless, no percentage; click opens Quick Settings, which shows the volume slider and the battery icon with its percentage (no bar) |
| Chevron (⌃) | opens the hidden icons flyout with the system tray items |
| Tray icon (in the flyout) | left click activates, right click opens the tray menu |
| Bell (far right) | opens the notification centre (calendar + notifications); a blue dot means unread notifications |
| Wi-Fi tile | turns the Wi-Fi radio on or off; the subtitle shows the SSID and its signal (`Hadi_Wifi · 54%`), or `Ethernet` while a cable is connected |
| Wi-Fi chevron (⌄) | opens the network list: `Scan` refreshes it, each row shows its signal percentage, a click joins a network, and a protected one asks for its password first |
| Bluetooth tile | turns the Bluetooth adapter on or off |
| Bluetooth chevron (⌄) | opens the device list: `Scan` finds new devices, a click connects or disconnects one (a new device is paired and trusted first) |
| Dark mode tile | switches GTK 3/4 apps and the shell to dark, and back |
| Night light tile | runs `hyprsunset -t 3500` on and off |
| Volume slider | drag or scroll to set the default sink volume |
| Search field (Start menu) | pill-shaped field; filters pinned apps, then all `.desktop` entries; Enter launches the first hit |
| Power / reboot / lock | `systemctl poweroff` / `systemctl reboot` / `loginctl lock-session` |

Every flyout closes on `Escape`, and a click anywhere on the screen closes it too
(including the Start button that opened it). An invisible full-screen panel
(`DismissCatcher.qml`) sits between the bar and the flyouts for that, because
`HyprlandFocusGrab` does not see clicks that land on other layer surfaces.

None of the flyouts use `HyprlandFocusGrab` any more: the grab took the
outside click itself and swallowed it, so the catcher never got the click and
the flyout stayed open. The catcher is now the only closer. A click on empty
space inside the Start menu card also closes it.

The Start menu also must **not** use `WlrLayershell.keyboardFocus: Exclusive`.
An exclusive-keyboard layer surface takes the pointer as well (Hyprland's
grab), so clicks outside never reached the catcher and the menu stayed open.
`OnDemand` still gives the search field the keyboard on open, so typing works,
and it lets the outside click through.

The Start menu, Quick Settings, hidden-icons flyout and notification centre all
rise from the taskbar edge as one piece. The card starts one full height below
its own surface and travels up over `Theme.animPopup` (280 ms, `OutCubic`); the
compositor clips the part that is still below the surface, so the first frame is
empty and the card grows into view from the bottom. On close the same move runs
backwards, and the surface stays mapped for exactly that time (`closeTimer`).

While the battery charges, a pink bolt sits inside the battery glyph and pulses
slowly. It shows in the bar and in Quick Settings; UPower's `Charging` state
drives it.

## Wi-Fi and Bluetooth

Quick Settings does not use a network library. Both controllers call the tools
that already own the radios, through `scripts/net.sh`:

| Command | What it does |
| --- | --- |
| `status` | one `key=value` line per fact: link type, SSID, signal, Ethernet port, Bluetooth adapter |
| `wifi-list` | `name<TAB>signal<TAB>security<TAB>saved<TAB>connected`, connected first |
| `wifi-scan` / `wifi-power on\|off` | `iwctl station … scan` / `iwctl device … set-property Powered …` |
| `wifi-connect SSID [PASS]` | `iwctl station … connect SSID --passphrase PASS` |
| `bt-list` | `mac<TAB>name<TAB>paired<TAB>connected`, connected first |
| `bt-scan` / `bt-power on\|off` | 12 s discovery / `bluetoothctl power …` |
| `bt-connect MAC` | connects; pairs and trusts the device first when it is new, disconnects when it is already connected |

Run any of them by hand:

```bash
~/.config/quickshell/scripts/net.sh status
~/.config/quickshell/scripts/net.sh wifi-list
```

The state in `Network.qml` is polled every four seconds, so the bar follows a
connection made anywhere (a cable, `iwctl`, another app). A saved network joins
without a password prompt; a new one opens the small field under the list, and
`Enter` or `Connect` sends the passphrase. Wrong passphrases show in the panel as
the error line `iwctl` returned.

The tray glyph is picked from the live link: **Ethernet** (`wired.svg`) when a
wired interface has a carrier, the crossed-out glyph when the radio is off, and
otherwise a Wi-Fi glyph that drops an arc as the signal falls
(`wifi-signal-3/2/1/0.svg`, 75/50/25/below). The four files are drawn in the
same thick, rounded style as the supplied art, so the glyph keeps one look at
every level. Every file draws all three arcs: the ones above the current level
stay visible at 28% opacity, so the full shape is always readable and the
strength still shows. Ethernet wins over Wi-Fi, as on Windows. The Wi-Fi glyph is drawn
2 px smaller than the other status icons, because the art fills its square.

The signal number comes from two places. The connected network reads
`/proc/net/wireless` once a second, where the kernel updates the link level as
beacons arrive, and averages the last three samples so the number moves without
flickering. The other rows show the four `*` steps `iwctl` reports as
25/50/75/100%. `Network.qml` keeps that reader as one long-lived `cat` loop:
procfs has no change notification, and `FileView` skips a re-read when the text
looks the same.

## Dark mode

The Dark mode tile flips `Theme.dark` and runs `scripts/darkmode.sh on|off`. That
script does two things:

1. **GTK 3 and GTK 4.** `gsettings set org.gnome.desktop.interface color-scheme
   prefer-dark` covers libadwaita and GTK 4 apps; `gtk-application-prefer-dark-theme=1`
   in `~/.config/gtk-3.0/settings.ini` and `~/.config/gtk-4.0/settings.ini` covers
   GTK 3 and works without a settings daemon (a bare Hyprland session has none).
   A separate `Adwaita-dark` theme is only selected when it is installed; stock
   Adwaita already has the dark variant. The previous GTK theme is saved in
   `~/.config/win11-mica-rice/gtk-theme` and restored on `off`.
2. **The shell.** `Theme.qml` swaps its whole palette (mica, cards, borders, text)
   for the dark values. Every surface binds to those tokens, so the bar, Start
   menu, Quick Settings, notification centre and toasts all follow in one step.
   The bundled Windows glyphs switch to the white copies in
   `assets/win11/white/` (see "Bundled icons").

The state is written to `~/.config/win11-mica-rice/dark` and read back at
start-up, so a restart keeps the look. GTK apps that were already open when you
flip the switch may need a restart; some toolkits only read colour scheme on
start.

```bash
~/.config/quickshell/scripts/darkmode.sh get    # on or off
qs ipc call win11rice toggleDarkMode            # same switch, from a terminal
```

## Customizing

**Pinned apps** — `Taskbar.qml` (`pinnedApps`) and `StartMenu.qml` (`pinnedAppIds`)
take desktop-entry ids or app names; both are resolved with
`DesktopEntries.heuristicLookup()`, so `firefox`, `kitty`, `code` all work.
The shipped list is `brave-browser`, `chromium`, `kitty`, `org.gnome.Nautilus`
(plus `steam` in Start); after those, the Start grid fills its remaining slots
with installed apps — `pinnedSlots` controls how many.

**Colors, radii, sizes** — everything is in `Theme.qml`:

| Token | Value | Used for |
| --- | --- | --- |
| `mica` | `#8cf9eaf2` / dark `#8c1c151d` | taskbar and popup backdrop (55% opaque, blurred) |
| `card` | `#9effffff` / dark `#9e2a242d` | elevated cards, tiles, pills (62% opaque) |
| `border` | `#1f1a1517` / dark `#33f2eaf0` | subtle 1px borders |

The first two hex digits of a colour are its opacity: `8c` is 55%, `9e` is 62%,
`ff` is solid. Lower them for even more see-through, raise them if text gets
hard to read on a busy wallpaper. The cards are more solid than the mica on
purpose, so a tile reads as lifted glass instead of a hole in the panel.
| `accent` | `#e8558c` | pink accent: focused indicator, active tiles, slider, today |
| `textPrimary` / `textSecondary` | `#1a1517` / `#991a1517` | text |
| `accentText` | `#ffffff` | text drawn on the accent colour |
| `radiusTaskbar` / `radiusPopup` / `radiusButton` | `0` / `12` / `6` | corners |
| `fontFamily` / `fontFallback` | `Segoe UI Variable` / `Microsoft Sans Serif` | typography |

**Flyout keyboard focus** — `StartMenu.qml` uses `WlrKeyboardFocus.OnDemand`.
Do not switch it to `Exclusive`: the menu then keeps the pointer and clicks
outside stop closing it.

**Clock format** — `Taskbar.qml` shows the time over the date, in a `Column`.
Both lines use `fontSizeClock` (13 px): `Qt.formatDateTime(..., "h:mm AP")` for
the time and `Qt.formatDateTime(..., "M/d/yyyy")` for the date. Change the
patterns for 24h time or another date order. `lineHeight` is fixed at 15 px so
the two lines fit the 48 px bar.

**Time of day picture** — the right end of the taskbar search box shows one of
four drawings in `assets/scenes/`: `dawn.svg` (05–09), `day.svg` (10–16),
`dusk.svg` (17–19) and `night.svg` (20–04). They have no background and their
shapes are free (nothing touches the artboard edge), so the pill colour shows
all around them. The hour comes from `sceneClock` in `Taskbar.qml`
(`sceneName`). Replace the files with the same names to use your own art; the
image is 64×30 px with a 10 px gap to the pill border.

**Windows logo** — the Start icon is drawn from four `Rectangle`s, so it needs
no icon theme. Swap the `Grid` inside the Start button for an `Image` if you
prefer a bitmap logo.

## Windows-like window behaviour (Hyprland rules)

Two rules make the taskbar behave like the Windows one: every app opens as a
centered floating window of a fixed size, and the taskbar button raises the app
above the other floating windows.

`install.sh` writes the floating rule into *your* Hyprland config (the rice does
not leave hand-edits in a config it did not write). The block it adds looks like
this:

```lua
hl.window_rule({
  match  = { class = ".*" },
  float  = true,
  center = true,
  size   = "1180 600",   -- the launch size; drop the line for Hyprland's default
})
```

On a `hyprlang` config the same rule is
`windowrule = float on, center on, size 1180 600, match:class .*`.

The rule is matched by class and takes effect for new windows only. To undo it,
delete the `win11-mica-rice: floating windows` block from your config and run
`hyprctl reload`.

Taskbar clicks send the window address **with** the `0x` prefix. Quickshell
reports the address without it (`564384201100`), and Hyprland rejects that form
with `window not found`, which is why the click did nothing before.

Raising a window when its taskbar button is clicked is done by the shell, but
Hyprland 0.55+ reads dispatchers as **Lua** whenever `~/.config/hypr/hyprland.lua`
exists, where the classic `focuswindow address:0x…` string is a syntax error.
`shell.qml` probes for `hyprland.lua` at start-up and `Taskbar.qml` picks the
dialect:

| Config | Focus | Raise above floats |
| --- | --- | --- |
| `hyprland.lua` | `hl.dsp.focus({ window = "address:0x…" })` | `hl.dsp.window.alter_zorder({ mode = "top" })` |
| `hyprland.conf` | `focuswindow address:0x…` | `alterzorder top` |

If you sorted the windows differently and want the bar to follow, change those
two dispatchers in `Taskbar.qml` (`focusWindow()` and `raiseFloating()`).

## Blur (Hyprland)

The mica and card colours are translucent, so Hyprland needs layer rules to blur
what is behind each surface. Quickshell publishes these layer namespaces:
`win11-taskbar`, `win11-startmenu`, `win11-quicksettings`,
`win11-notifications`, `win11-tray`.

Add this to your Hyprland config (Lua config shown; on older hyprlang configs use
`layerrule = blur on, match:namespace ^win11-(taskbar|startmenu|quicksettings|notifications)$`):

```lua
hl.layer_rule({
  match        = { namespace = "^win11-(taskbar|notifications)$" },
  blur         = true,
  ignore_alpha = 0.35,
  blur_popups  = true,
})

-- Flyouts slide up from the bottom edge.
hl.layer_rule({
  match        = { namespace = "^win11-(startmenu|quicksettings|tray)$" },
  blur         = true,
  ignore_alpha = 0.35,
  blur_popups  = true,
  animation    = "slide bottom",
})
```

With `hyprlang` configs the equivalent is `hyprctl keyword layerrule ...`, which
Hyprland 0.53+ rejects — evaluate the rule with `hyprctl eval` instead. If blur
stays off, check that `decoration:blur:enabled` is true and raise `ignore_alpha`
if your mica is more opaque.

## Icons

Qt resolves icon *names* through the current icon theme, and a plain Hyprland
session has no platform theme, so Qt falls back to the near-empty `hicolor`
theme and `Quickshell.iconPath()` returns `""` for almost every app. That is why
the shell does not use it:

- `scripts/iconindex.sh` scans every installed theme (`Win11`, `Papirus`,
  `Papirus-Dark`, `Adwaita`, `hicolor`, `~/.local/share/icons`,
  `/usr/share/pixmaps`) and prints `name<TAB>path`. Themes lay their directories
  out both as `48x48/apps` (Papirus) and as `apps/48` (Win11), and both are
  scanned; the best candidate per name wins (svg, 48x48, 256x256,
  `Papirus-Dark` for the dark variants) with the installed **Win11** theme
  preferred, so the tray, volume, Wi-Fi and bell glyphs are the real Windows 11
  ones.
- The result is cached in `${XDG_CACHE_HOME:-~/.cache}/qs-win11-icons.tsv` and
  rebuilt only when a theme directory changes, so start-up is instant after the
  first run (a cold build takes ~1.5 s).
- The hidden-icons flyout (`TrayFlyout.qml`) prefers **Papirus** for tray items:
  `/usr/share/icons/Papirus/48x48/apps` is indexed once at start-up and the
  item's icon name, app id and title are matched against it (exact, dots turned
  into dashes, the part after the last dot, `org.`/`com.` stripped). Tray items
  often send no icon at all; this fills them in. A miss falls back to the normal
  name lookup.
- `Icons.url()` accepts a name, a name with an extension, or an absolute path
  and returns a `file://` URL; `AppIcon.qml` draws it and falls back to the
  name's first letter when nothing matches.

Delete the cache after installing a new icon theme if you want it picked up
immediately:

```bash
rm ~/.cache/qs-win11-icons.tsv
```

## Bundled icons

`assets/win11/` holds the Windows 11 status and action icons used by the bar,
the Quick Settings tiles and the power row — Wi-Fi signal levels, wired, volume
levels, Bluetooth, dark mode (crescent), night light, bell, search,
lock/reboot/power, calendar chevrons and battery levels. The battery is an
outline plus a level fill, so it stays clean at 22 px. They are monochrome SVGs
recoloured to `#2b2226` so they read as dark glyphs on the light pink bar, taken
from [win11-icon-theme](https://github.com/yeyushengfan258/win11-icon-theme)
(GPL-3.0, see `assets/win11/COPYING`).

`assets/win11/white/` holds the same glyphs in `#f7f2f4`; `AppIcon` swaps to
them when `Theme.dark` is true. They are plain files, not a runtime effect: an
earlier `MultiEffect` layer left every glyph blank as soon as the theme changed
while the shell was running. The coloured Windows logo and the pink
`bell-accent.svg` have no white copy and keep their colours.

Regenerate the copies after editing a glyph:

```bash
cd quickshell/assets/win11
for f in *.svg; do
  case "$f" in windows.svg|bell-accent.svg) continue ;; esac
  sed 's/#2b2226/#f7f2f4/g' "$f" > "white/$f"
done
for f in wifi-100.png wifi-off.png night-light.png; do
  magick "$f" -channel RGB -fill '#f7f2f4' -colorize 100 "white/$f"
done
```

The Wi-Fi level SVGs from the icon theme (`wifi-0/20/40/60/80.svg`) lost the
22 px frame rectangle that the theme draws around them: that frame showed as a
box around the waves. The bar and Quick Settings use the four `wifi-signal-*.svg`
files instead, and `wifi-100.png` stays as the full-strength reference art.

Thin monochrome glyphs read as pale on the light bar, so the bundled SVGs carry
their own thickening: every dark shape has a matching `stroke` of its own colour
(`stroke-width 0.8`). One render, so the glyph stays sharp at 22 px. An earlier
version stacked shifted copies of the image (`AppIcon.embolden`), which looked
blurry; the property still exists but nothing uses it now.

The Wi-Fi and night light glyphs are `wifi-100.png`, `wifi-off.png` and
`night-light.png`: the supplied reference art, turned into dark-on-transparent
128 px images (`#1a1517`, near-white pixels made fully transparent) and drawn
with `PreserveAspectFit`. Use `.png`, not `.svg`, when you point at them.

`assets/windows.svg` is the four-pane Windows 11 logo: gradient panes, only the
outer corners rounded, transparent gaps — the Start button uses it at 26 px.

App icons (taskbar, tray, Start grid) still come from your installed themes via
the index described above; `Icons.url()` also accepts a fallback chained with a
pipe (`"audio-volume-high|asset:win11/volume-high.svg"`), so a name the installed
theme is missing still draws the bundled copy.

## Notification centre

The bell at the right of the bar opens the Windows 11 style flyout: a calendar
month view (today circled in the accent colour, chevrons change months) and the
list of notifications, newest first, with a `Clear all` action. Notifications
come from `Quickshell.Services.Notifications`; the shell registers itself as
`org.freedesktop.Notifications`.

Each new notification also shows a toast above the taskbar at the bottom right:
it slides in from the right edge, plays a short chime
(`assets/sounds/notify.wav` through `paplay` or `pw-play`) and closes itself
after 6 s. A click on the toast opens the panel. While one or more notifications
are waiting the bell is drawn solid pink (`assets/win11/bell-accent.svg`), with a
small dot beside it.

The list is kept in `shell.qml` (`notifications`, capped at 30), not in
`trackedNotifications`: Quickshell only tracks notifications the daemon marks
persistent (expire timeout 0 or resident), so almost every normal notification
would be dropped. The bell, the toast and the panel all read that one list.

Only one process can own that name. If you already run `dunst`, `swaync`,
`mako` or another shell's notification server, Quickshell logs
`Could not register notification server ... presumably because one is already
registered` and the panel will stay empty (the calendar still works). Stop the
other daemon, or keep it and treat the panel as a calendar.

## Notes / limitations

- It is First Full vibecoded project of me. So sorry if you find any bug.
- The taskbar is created on the first screen (`Quickshell.screens[0]`). For a
  multi-monitor bar, wrap the windows in `Variants { model: Quickshell.screens }`.
- Flyouts sit above the taskbar, not at the screen edge: `shell.qml` reads the
  taskbar layer's real position from `hyprctl layers -j` a moment after start-up
  and stores the offset in `Theme.popupBottom`. Another bottom bar, or a change
  of layout, needs a restart of the shell to be picked up.
- Taskbar buttons are the pinned apps plus one button per open Hyprland window,
  grouped by class. A desktop entry whose `StartupWMClass` is an unsubstituted
  placeholder (Chromium ships `@@startup_wm_class`) falls back to the entry id, so
  it does not show up twice.
- Open windows are grouped by their Hyprland class; the icon comes from the
  matching desktop entry, and `AppIcon` falls back to the first letter when no
  icon file matches that name.
- Other layer-shell bars reserve space too: if another bar claims the bottom
  edge, Hyprland pushes this one above it (its own reservation stays 48px).
- The battery icon appears only when UPower reports a battery; its percentage is
  shown in Quick Settings, never in the bar.
- The notification centre has no per-notification actions or inline replies,
  and no "do not disturb" switch. A notification that the daemon already expired
  stays in the list until you remove it or press `Clear all`.
- The Night light tile assumes `hyprsunset -t 3500`; adjust `toggleNightLight()`
  if you use `gammastep` or `wlsunset`.
