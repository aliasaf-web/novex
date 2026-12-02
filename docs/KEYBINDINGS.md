# Key bindings

`Super` is the Windows key (labwc calls it `W`). Every binding below is
defined in `config/labwc/rc.xml`; the test suite fails if a binding is added
there without a line in this table.

## Everyday

| Keys | Action | Command |
| --- | --- | --- |
| `W-Return` | terminal | `foot` |
| `W-d` | application launcher | `novex-launcher` |
| `W-x` | session menu (lock, log out, suspend, reboot, shut down) | `novex-power` |
| `W-Escape` | desktop menu, same as right-clicking the background | `ShowMenu` |
| `W-v` | clipboard history | `novex-clipboard` |
| `W-l` | lock the screen | `novex-lock` |
| `W-Print` | screenshot of a selected region | `novex-screenshot region` |
| `W-S-Print` | screenshot of the whole screen | `novex-screenshot full` |

## Window manager conventions

Novex does not load labwc's built-in defaults (they would bind
`Super+Return` to alacritty and the arrows to half-screen resizing), so the
familiar shortcuts are declared explicitly:

| Keys | Action |
| --- | --- |
| `A-Tab` | next window (the classic switcher) |
| `A-S-Tab` | previous window |
| `A-F4` | close the focused window |
| `A-Space` | window menu for the focused window |
| `A-Left` | move the window to the left edge |
| `A-Right` | move the window to the right edge |
| `A-Up` | move the window to the top edge |
| `A-Down` | move the window to the bottom edge |
| `W-r` | reload `rc.xml`, `menu.xml`, `environment` and the theme |

## Windows

| Keys | Action |
| --- | --- |
| `W-q` | close the focused window |
| `W-S-q` | kill the focused window (for frozen clients) |
| `W-Tab` | next window (labwc's switcher with previews) |
| `W-S-Tab` | previous window |
| `W-a` | maximise / restore |
| `W-m` | maximise / restore (same action, for muscle memory) |
| `W-f` | fullscreen / restore |
| `W-t` | toggle decorations |
| `W-s` | shade (roll the titlebar up) |
| `W-S-Left` | snap to the left half |
| `W-S-Right` | snap to the right half |
| `W-S-Up` | snap to the top half |
| `W-S-Down` | snap to the bottom half |

Snapping also works by dragging a window to a screen edge. Novex defines
thirds and two-thirds regions as well (see `<regions>` in `rc.xml`); hold a
modifier while dragging, or use the `SnapToRegion` action in your own bindings.

## Workspaces

Novex starts with four workspaces, named in `rc.xml`:

| Keys | Action |
| --- | --- |
| `W-1` | switch to Home |
| `W-2` | switch to Web |
| `W-3` | switch to Code |
| `W-4` | switch to Media |
| `W-Left` | previous workspace (wraps around) |
| `W-Right` | next workspace (wraps around) |
| `W-S-1` | move the focused window to Home |
| `W-S-2` | move the focused window to Web |
| `W-S-3` | move the focused window to Code |
| `W-S-4` | move the focused window to Media |
| `W-C-Left` | move the focused window to the previous workspace |
| `W-C-Right` | move the focused window to the next workspace |

Renaming or adding workspaces: edit `<desktops>` in `rc.xml`, then
`kill -HUP $(pidof labwc)`. The `<desktops>` menu in `menu.xml` lists them by
name and needs the same edit.

## Media and hardware keys

| Keys | Action | Command |
| --- | --- | --- |
| `XF86AudioRaiseVolume` | volume +5 % | `novex-volume up` |
| `XF86AudioLowerVolume` | volume −5 % | `novex-volume down` |
| `XF86AudioMute` | mute/unmute | `novex-volume mute` |
| `XF86MonBrightnessUp` | backlight +5 % | `novex-brightness up` |
| `XF86MonBrightnessDown` | backlight −5 % | `novex-brightness down` |
| `XF86AudioPlay` | play/pause the active player | `playerctl play-pause` |
| `XF86AudioNext` | next track | `playerctl next` |
| `XF86AudioPrev` | previous track | `playerctl previous` |

Volume and brightness steps are configurable through the environment:
`NOVEX_VOLUME_STEP` and `NOVEX_BRIGHTNESS_STEP` (percent).

## Mouse

| Where | Button | Action |
| --- | --- | --- |
| desktop | right | desktop menu |
| desktop | middle | window list |
| titlebar | left drag | move |
| window edge | left drag | resize |
| any window | `Alt` + left drag | move without grabbing the titlebar |
| any window | `Alt` + right drag | resize |

These come from labwc's built-in defaults (`<mouse><default/></mouse>`).
Add your own under `<mouse><context name="Client">` in `rc.xml`.

## Changing a binding

1. Edit `config/labwc/rc.xml`.
2. Copy it into place, or re-run `./install.sh`.
3. `Super+R`, or `kill -HUP $(pidof labwc)` — no logout needed.
4. Add a row to this file, then run `./tests/run-tests.sh`.
