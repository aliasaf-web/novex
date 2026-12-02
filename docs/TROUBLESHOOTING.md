# Troubleshooting

Start with the self check, inside the session if you can get one, otherwise
from a TTY:

```sh
novex-doctor
```

It reports every component, every configuration path and the session
environment variables.

## The session is not in the login screen

1. Check the session file exists:
   ```sh
   ls -l /usr/share/wayland-sessions/novex.desktop
   ```
   If the installer could not write there it used
   `~/.local/share/wayland-sessions/` and printed the `sudo install` line to
   fix it. Most greeters only read the system directory.
   ```sh
   sudo install -D -m644 ~/.local/share/wayland-sessions/novex.desktop \
       /usr/share/wayland-sessions/novex.desktop
   ```
   Installing a display manager *after* Novex is fine, but it does not
   re-register the session: if you added LightDM later, run the line above
   (or the installer again) and log out and back in.
2. Check the entry point is executable and on `PATH`:
   ```sh
   command -v novex-session && novex-session --help 2>&1 | head -1
   ```
3. Log out and back in to the greeter — session lists are cached.
4. greetd users must add a `[session Novex]` block, see
   [INSTALL.md](INSTALL.md#5-display-manager-notes).

## Login bounces back to the greeter

The compositor exited immediately. Get the error:

```sh
novex-session 2> /tmp/novex.log    # from a TTY
cat /tmp/novex.log
```

Common causes:

| Message | Fix |
| --- | --- |
| `XDG_RUNTIME_DIR is not set` | log in through the display manager, or set it in the TTY (`export XDG_RUNTIME_DIR=/run/user/$(id -u)`) |
| `labwc: command not found` | `sudo apt install labwc` |
| `failed to open wayland socket` | another compositor already owns the socket: don't launch Novex from inside an existing Wayland session |
| `gbm: failed to open any drm device` | user is not in the `video`/`render` groups, or the GPU driver is missing |

## The bar, wallpaper or notifications do not start

labwc starts `~/.config/labwc/autostart` once per session. Run its commands by
hand to see the error:

```sh
yambar                      # error messages on stderr
swaybg -i ~/.local/share/novex/wallpapers/novex-dusk.png -m fill
dunst -print
```

- **yambar exits with a config error** — YAML is strict about indentation:
  two spaces per level, no tabs.
- **The bar is hidden behind windows** — `layer` must stay `top` in
  `~/.config/yambar/config.yml`.
- **Wallpaper missing** — `ls ~/.local/share/novex/wallpapers/`; regenerate
  with `python3 assets/generate-wallpaper.py` in the repository, then re-run
  `./install.sh --no-packages`.
- **Notifications never appear** — another notification daemon (GNOME's,
  mako) may already own `org.freedesktop.Notifications`:
  ```sh
  busctl --user status org.freedesktop.Notifications
  ```
  Stop the other daemon or remove its autostart entry.

## No password prompt when an application needs privileges

The polkit agent is not running. Check:

```sh
pgrep -a lxpolkit || lxpolkit &
```

If `lxpolkit` is missing: `sudo apt install lxpolkit`. The agent is started
from `autostart`, so make sure that file is the installed one
(`cmp ~/.config/labwc/autostart <repo>/config/labwc/autostart`).

## The lock screen does not lock, or cannot be unlocked

```sh
gtklock -d          # daemon mode, prints errors
```

| Symptom | Cause |
| --- | --- |
| nothing appears | compositor lacks `ext-session-lock-v1`; labwc 0.8 has it, a nested session may not |
| unlock does nothing | PAM cannot read your password — check `journalctl -b -t gtklock` |
| screen locks while typing | idle timeout too aggressive: `NOVEX_LOCK_TIMEOUT=900 novex-idle` |

Test the idle policy without waiting five minutes:

```sh
NOVEX_LOCK_TIMEOUT=10 novex-idle
```

## Screenshots fail

```sh
grim /tmp/test.png          # full screen
slurp                       # region picker
```

- `compositor doesn't support wlr-screencopy` — you are in a nested session
  without screencopy; test on real hardware.
- Region selection cancels with no file: expected, `Esc` during `slurp` exits
  cleanly.
- Nothing lands on the clipboard: `wl-copy` needs `wl-clipboard`
  (`sudo apt install wl-clipboard`).

## Clipboard history is empty

`cliphist` only records what `wl-paste --watch` sees, and the watcher is
started by `autostart`:

```sh
pgrep -a wl-paste
cliphist list | head
```

Restart it manually if needed:

```sh
wl-paste --type text --watch cliphist store &
wl-paste --type image --watch cliphist store &
```

## No sound, or the volume keys do nothing

```sh
wpctl status                # is a sink present?
systemctl --user status wireplumber
```

PipeWire and WirePlumber are installed by `install.sh`; if you used
`--no-packages`, add them: `sudo apt install pipewire wireplumber`.

The volume overlay comes from `dunstify`, so it needs `dunst` running.

## Graphics

**NVIDIA.** Use the proprietary driver with kernel modesetting:

```sh
sudo apt install nvidia-driver firmware-misc-nonfree
```

and make sure `nvidia-drm.modeset=1` is set (Debian's driver does this for you
on recent kernels). Software fallback for troubleshooting: `WLR_RENDERER=pixman`.

**Intel/AMD.** Mesa is installed as a dependency; no configuration needed.

**Tearing in video.** labwc does not force vsync off; if a player tears, try
`WLR_DRM_NO_ATOMIC=1` and report the GPU in an issue.

**X11 applications (`xterm`, older Java apps).** They run through Xwayland,
installed as a dependency of labwc. If they do not appear, check
`echo $DISPLAY` inside the session; `XWAYLAND=0` in `environment` would break
them.

## Fonts look wrong or too large

Novex asks for **Inter**. If it is missing everything falls back to DejaVu and
the layout shifts:

```sh
fc-match Inter
sudo apt install fonts-inter
```

Scale on HiDPI is not automatic in labwc 0.8. Per-application scaling:

```sh
GDK_SCALE=2 foot
```

or set `XCURSOR_SIZE=36` and a larger `font` in `yambar/config.yml`.

## Something else

Collect the information an issue needs:

```sh
novex-doctor > /tmp/novex-doctor.txt 2>&1
journalctl -b --user -u 'labwc*' > /tmp/novex-journal.txt 2>&1
printf 'session=%s wayland=%s\n' "$XDG_SESSION_TYPE" "$WAYLAND_DISPLAY" >> /tmp/novex-doctor.txt
```

Reset the configuration to what ships with Novex, or remove Novex entirely,
using the copy the installer leaves behind:

```sh
~/.local/share/novex/uninstall.sh        # restores whatever install.sh replaced
```

Re-running the one-line installer is also safe: it archives whatever it finds
before replacing it.
