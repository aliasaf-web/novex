# Architecture

## Goals

1. **Predictable.** A session should behave the same on every machine. Novex
   therefore avoids components that spawn their own agents, prefer explicit
   processes started from one autostart file, and keeps a single idle policy.
2. **Legible.** Every file in this repository is a text file a user can read
   and change. There is no build step, no daemon of our own, no patched
   package.
3. **Reversible.** The installer only writes into the user's home plus one
   session file, archives everything it replaces, and can undo itself.

Non-goals: animations, a dock, a widget system, a compositor fork, a login
manager, or supporting distributions other than Debian 13.

## Session lifecycle

```
greeter (LightDM, greetd, GDM, SDDM)
  └─ reads /usr/share/wayland-sessions/novex.desktop
      └─ Exec=novex-session
          ├─ exports XDG_SESSION_TYPE / XDG_CURRENT_DESKTOP=Novex:labwc
          └─ labwc -C ~/.config/labwc
              ├─ environment          (parsed by labwc, not sourced)
              ├─ rc.xml               (bindings, theme, desktops, libinput)
              ├─ menu.xml             (root menu)
              ├─ theme                (~/.local/share/themes/novex/labwc)
              └─ autostart            (POSIX shell, run once)
                  ├─ dbus-update-activation-environment  → portals work
                  ├─ lxpolkit            → privilege prompts
                  ├─ gnome-keyring-daemon→ secret storage
                  ├─ wl-paste --watch cliphist store
                  ├─ novex-wallpaper     → swaybg
                  ├─ yambar              → status bar
                  ├─ dunst               → notifications
                  └─ novex-idle          → swayidle → novex-lock
```

`autostart` ends with `wait`, so it stays alive as the parent of those
processes and reaps them instead of leaving zombies under the compositor.

## Why these components

| Role | Choice | Why | Rejected |
| --- | --- | --- | --- |
| compositor | **labwc** | stacking (a familiar desktop, not a tiling WM), Openbox config format, no animation machinery, packaged in Debian 13 (0.8.3) | sway/hyprland (tiling, animated), wayfire (plugins, effects), mutter/kwin (heavy, bring a whole DE) |
| bar | **yambar** | ~400 kB, layer-shell, no runtime Python/JS, config is a short YAML file | waybar (CSS + JSON, more moving parts), sfwbar (not in Debian 13), nwg-panel (needs sway IPC) |
| launcher | **tofi** | Wayland native, appears in one frame, drun + dmenu modes, used by the lock/clipboard/power helpers too | rofi (X11 first), wofi (GTK, slower start), fuzzel (also fine, tofi picked for size) |
| terminal | **foot** | Wayland-native, server-side decorations from labwc, config in one INI file | alacritty (GPU stack, larger), kitty (Python config) |
| notifications | **dunst** | mature, CSS-free `dunstrc`, `dunstify` gives stack tags for the volume OSD | mako (fine, less configurable), swaync (GTK4 + JS) |
| wallpaper | **swaybg** | tiny, four scale modes, one process per image | swww (animation daemon), hyprpaper (Hyprland only) |
| locker | **gtklock** | `ext-session-lock-v1` (correct lock semantics), GTK stylesheet, PAM | swaylock (no styling beyond colours), hyprlock (Hyprland only) |
| idle | **swayidle** | single policy owner, `before-sleep` hook | gtklock's own idle timer (double-lock races), hypridle |
| polkit | **lxpolkit** | GTK agent, packaged, no GNOME dependencies | polkit-gnome (unmaintained in Debian), hyprpolkitagent (not packaged in trixie) |

### What the bar shows

Date, the interfaces that are up, the sink volume (with `muted` in red when
muted) and the time in amber. Two deliberate omissions:

- **No task list.** labwc 0.8 has no IPC, so a bar cannot enumerate or raise
  windows; `Super+Tab` opens the compositor's own switcher with previews,
  which is faster anyway.
- **No battery.** `yambar`'s battery module requires naming the device
  (`name: BAT0`), and Novex has to work on machines that have no battery.
  Laptops can add it:

  ```yaml
      - battery:
          name: BAT0
          poll-interval: 30000
          content:
            string: {text: "{capacity}%"}
  ```

## Palette

One warm-dark palette, defined once here and repeated in every component
because no free desktop format lets us share it.

| Name | Hex | Used for |
| --- | --- | --- |
| base | `#14121a` | terminal background, lock screen, wallpaper deep tone |
| surface | `#1d1a26` | bar, menus, notifications, GTK window background |
| surface-2 | `#262234` | titlebar of the active window, header bars, menus titles |
| border | `#39344a` | inactive window borders, separators, entry outlines |
| text | `#ecebf2` | primary text |
| muted | `#9a94ab` | secondary text, inactive titles, bar labels |
| accent | `#f0b26b` | active border, selections, focus ring, volume/clock emphasis |
| accent-2 | `#8f7ff0` | links and the violet glow in the wallpaper |
| danger | `#e8697f` | critical notifications, lock errors |

The test suite asserts that the accent appears in every component's config, so
a half-recoloured desktop fails CI.

## Helper commands

All of these live in `bin/` and are installed to `~/.local/bin`, so they work
from any terminal in the session.

| Command | Purpose | Called from |
| --- | --- | --- |
| `novex-session` | starts the session (`export`s the XDG identity, then `exec`s labwc) | display manager |
| `novex-launcher` | application launcher; tofi-drun → tofi → bemenu-run | `Super+D`, menu |
| `novex-power` | session menu, or `lock`/`logout`/`suspend`/`reboot`/`poweroff` directly | `Super+X`, menu |
| `novex-lock` | locks the screen (gtklock, swaylock fallback) | `Super+L`, idle |
| `novex-idle` | swayidle policy: lock after `NOVEX_LOCK_TIMEOUT`, lock before sleep | autostart |
| `novex-volume` | `up`/`down`/`mute`/`status` on the default PipeWire sink | XF86 volume keys |
| `novex-brightness` | `up`/`down`/`status` via brightnessctl | XF86 brightness keys |
| `novex-screenshot` | `region` or `full` shot, saved, copied, announced | `Print`, menu |
| `novex-clipboard` | cliphist history through tofi | `Super+V`, menu |
| `novex-wallpaper` | applies the current image, or cycles with `--next`/`--prev` | autostart, menu |
| `novex-browser` | finds a browser (firefox, chromium, epiphany, x-www-browser…) | menu |
| `novex-doctor` | reports missing components and config paths | you, after login |

Each script is plain POSIX `sh`, prints usage on `--help`, and exits non-zero
with a one-line explanation when a dependency is missing — the desktop never
fails silently.

## File map

| In the repository | Installed to |
| --- | --- |
| `config/labwc/rc.xml`, `menu.xml`, `environment`, `autostart` | `~/.config/labwc/` |
| `config/labwc/themes/novex/themerc` | `~/.local/share/themes/novex/labwc/themerc` |
| `config/yambar/config.yml` | `~/.config/yambar/config.yml` |
| `config/foot/foot.ini` | `~/.config/foot/foot.ini` |
| `config/dunst/dunstrc` | `~/.config/dunst/dunstrc` |
| `config/gtklock/{config.ini,style.css}` | `~/.config/gtklock/` |
| `config/gtk-3.0/{settings.ini,gtk.css}`, `config/gtk-4.0/gtk.css` | `~/.config/gtk-3.0/`, `~/.config/gtk-4.0/` |
| `config/wayland-sessions/novex.desktop` | `/usr/share/wayland-sessions/` (falls back to `~/.local/share/wayland-sessions/`) |
| `bin/novex-*` | `~/.local/bin/` |
| `bootstrap.sh` | nothing — downloads a release and runs `install.sh` |
| `uninstall.sh` | copied to `~/.local/share/novex/uninstall.sh`, so undoing needs no download |
| `assets/wallpapers/*.png` | `~/.local/share/novex/wallpapers/` |

Install state lives in `~/.local/share/novex/`: `installed.tsv` (what was
written), `uninstall.sh` (a copy, so undoing needs no download) and
`backups/<timestamp>/` (what was replaced, plus `manifest.tsv`).

`install.sh` ends by running `novex-doctor` against what it just wrote and
exits non-zero when a required component is missing. That check is the reason
both install routes (one-line `bootstrap.sh` and `git clone && ./novex/install.sh`)
can be described as "install, reboot, log in" with no verification step.

## Reloading without logging out

| Changed | Command |
| --- | --- |
| `rc.xml`, `menu.xml`, `environment`, theme | `kill -HUP $(pidof labwc)` |
| `yambar/config.yml` | `pkill -x yambar && yambar &` |
| `dunstrc` | `dunstctl reload` |
| `foot.ini` | new terminals pick it up; existing ones need a restart |
| `gtklock/*` | takes effect at the next lock |
| `gtk-*.css` | takes effect for newly started GTK apps |
| wallpaper | `novex-wallpaper --next` |

## Testing strategy

`tests/run-tests.sh` is deliberately offline and graphical-free:

- parses every configuration file with the real parsers (ElementTree,
  configparser, PyYAML when available);
- resolves every `Execute` action and menu item to an existing program, so a
  typo cannot silently produce a dead binding;
- cross-checks documentation against `rc.xml`, and palette usage across
  components;
- round-trips `install.sh --prefix` → `uninstall.sh --prefix` in a temporary
  directory, asserting nothing is left behind.

It cannot verify that a session starts on real hardware — GPU, kernel and
display-manager behaviour are outside a container's reach. `novex-doctor`
covers that half inside a live session.
