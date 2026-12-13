## Quickshell Windows 11 Rice for Hyprland
# How to Set up:
To work properly, You must add these blocks in hyprland.lua config file. If you use hyprland.conf, **You can translate and use for that**
1. You must enable blur rules from hyprland
2. Paste these exact blocks into the config file (hyprland.lua)
```lua
hl.window_rule({
    -- Fix some dragging issues with XWayland
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = false,
})

-- Layer rules also return a handle.
-- local overlayLayerRule = hl.layer_rule({
--     name  = "no-anim-overlay",
--     match = { namespace = "^my-overlay$" },
--     no_anim = true,
-- })
-- overlayLayerRule:set_enabled(false)

-- Hyprland-run windowrule
hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },

    move  = "20 monitor_h-120",
    float = true,
})

-- win11-mica-rice: floating windows
-- Apps open as centred floating windows of a fixed size, so a taskbar button
-- always finds its window where it left it.
hl.window_rule({
  match  = { namespace = ".*" },
  float  = true,
  center = true,
  size   = "1180 600",
})

hl.layer_rule({
  name = "quickshell-blur",
  match = {
    namespace = "^(quickshell.*)$",
  },
  blur = true,
  ignore_alpha = 0.2,
})

hl.layer_rule({
  name = "win11-quickshell-blur",
  match = {
    namespace = "^win11-(taskbar|startmenu|quicksettings|notifications|toast|tray)$",
  },
  blur = true,
  blur_popups = true,
  ignore_alpha = 0.2,
})

-- win11-mica-rice: Super opens Start
-- The Windows key alone opens the Start menu, as on Windows. A modifier-only
-- bind needs the target modmask plus the release flag.
hl.bind("SUPER + SUPER_L", hl.dsp.exec_cmd("qs ipc call win11rice toggleStartMenu"), { release = true })

-- win11-mica-rice: autostart
-- Start the taskbar with the session (the config is linked to ~/.config/quickshell).
hl.on("hyprland.start", function ()
  hl.exec_cmd("qs")
end)

hl.window_rule({
    match = { class = "kitty" },
    no_blur = false,
    opacity = "0.85 override 0.85 override",
})
```
# Screenshots:
<img width="1366" height="768" alt="screenshot" src="https://github.com/user-attachments/assets/e0b3f83a-e51f-4428-9dbc-ac06b9b39f85" />
<img width="1366" height="768" alt="screenshot1" src="https://github.com/user-attachments/assets/2f1c9e15-6358-4100-8c23-6ba979f7f1e4" />
<img width="1366" height="768" alt="screenshot2" src="https://github.com/user-attachments/assets/967933c7-cbf0-47dd-abdc-f6a40d44b36e" />

Thank you for using my rice. Hope you are kind enough to **drop a star**. Happy Ricing!!
