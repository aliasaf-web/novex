# Key bindings

`Super` is the Windows key. Every binding below is defined in
`~/.config/labwc/rc.xml`; edit that file and press `Super+Shift+R` to reload.

## Desktop

| Keys | Action |
|---|---|
| `Super+D` | launcher — applications, or a run dialog when none are installed |
| `Super+V` | clipboard history |
| `Super+X` | session menu: lock, log out, suspend, reboot, shut down |
| `Super+L` | lock the screen |
| `Super+Shift+R` | reload the configuration |
| `Super+Shift+X` | session menu (same as `Super+X`) |

## Windows

| Keys | Action |
|---|---|
| `Alt+Tab` | next window |
| `Alt+Shift+Tab` | previous window |
| `Super+Q` | close window |
| `Super+M` | maximise / restore |
| `Super+Up` | maximise / restore |
| `Super+Down` | minimise |
| `Super+F` | fullscreen |
| `Super+Left` / `Super+Right` | move window to the left / right edge |
| `Super+Shift+Left` | snap to the left half |
| `Super+Shift+Right` | snap to the right half |
| `Super+Shift+Up` | snap to the top half |
| `Super+Shift+Down` | snap to the bottom half |

## Desktops

| Keys | Action |
|---|---|
| `Super+1` / `Super+2` / `Super+3` / `Super+4` | go to desktop 1, 2, 3, 4 |
| `Super+Shift+1` / `Super+Shift+2` / `Super+Shift+3` / `Super+Shift+4` | move the window to that desktop |

## Laptop keys

| Keys | Action |
|---|---|
| volume up / down | changes output volume, shows the level |
| mute | mutes / unmutes |
| brightness up / down | changes the backlight, shows the level |
| wireless key | turns Wi-Fi off and on |

## Mouse

| Action | Result |
|---|---|
| right-click the background | desktop menu |
| drag the title bar | move the window |
| drag a window edge | resize |
| drag a window to a screen edge | snap it to that half |

## Touchpad

Tap to click, two-finger scroll, and no accidental clicks while typing.
Scrolling direction and speed live in the `<libinput>` block of `rc.xml`; set
`naturalScroll` to `yes` there if you prefer it.

## Keyboard layout

The layout is set in `~/.config/labwc/environment`
(`XKB_DEFAULT_LAYOUT=gb`). Change it to your own layout and log out and back
in. For the login screen, the layout comes from the system: set it with
`sudo dpkg-reconfigure keyboard-configuration`.
