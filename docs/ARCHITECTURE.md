# How Novex is put together

Novex is an assembly, not a fork. Each part is an official Debian 13 package
doing one job, configured so that all of them look and behave like one desktop.

## The session

```
display manager (lightdm, or the one you already had)
        │  reads /usr/share/wayland-sessions/novex.desktop
        │  (the directory every greeter scans; lightdm(1) itself
        │   only documents --xsessions-dir for X sessions)
        ▼
/usr/local/bin/novex-session            sets the environment, starts audio
        ▼
labwc                                   windows, keys, menus
        ├── yambar                      the bar
        ├── swaybg                      the wallpaper
        ├── dunst                       notifications
        ├── swayidle → gtklock, wlopm   idle, lock, screen power
        └── wl-paste --watch cliphist   clipboard history
```

`novex-session` puts `~/.local/bin` on `PATH`, sets `XDG_CURRENT_DESKTOP`,
publishes the environment to the session bus and to systemd user services, and
starts PipeWire. Then it becomes labwc.

Everything else is started by `~/.config/labwc/autostart`, which checks
whether each program is already running before starting it — reloading the
configuration with `Super+Shift+R` therefore never leaves you with two bars.

## Files

```
~/.config/labwc/rc.xml          windows, key bindings, touchpad
~/.config/labwc/menu.xml        desktop menu
~/.config/labwc/autostart       what runs when the session starts
~/.config/labwc/environment     keyboard layout, cursor
~/.config/labwc/themerc         title bars and menus
~/.config/yambar/config.yml     the bar
~/.config/tofi/config           the launcher
~/.config/dunst/dunstrc         notifications
~/.config/gtklock/style.css     lock screen
~/.config/gtk-3.0/settings.ini  fonts and theme for GTK programs
~/.local/bin/novex-*            the commands
~/.local/share/novex/           wallpaper, backups, uninstaller, manifest
/usr/local/bin/novex-session    what the login screen runs
/usr/share/wayland-sessions/novex.desktop
```

## Commands

All of these are small POSIX shell scripts; each answers `--help`.

| Command | Job | Called by |
|---|---|---|
| `novex-session` | sets the environment, starts audio, becomes labwc | the login screen |
| `novex-launcher` | applications, or a run dialog when none are installed | `Super+D`, desktop menu |
| `novex-clipboard` | clipboard history | `Super+V`, desktop menu |
| `novex-menu` | lock, log out, suspend, reboot, shut down | `Super+X`, desktop menu |
| `novex-lock` | locks the screen with gtklock | `Super+L`, the idler |
| `novex-volume` | volume up/down/mute with an on-screen level | volume keys |
| `novex-brightness` | backlight up/down with an on-screen level | brightness keys |
| `novex-wifi` | turns the wireless radio off and on | the wireless key |
| `novex-doctor` | checks the installation and reports | you, and the installer |

## No applications

The package list contains nothing you would launch to do work. That is a
deliberate constraint, not an omission:

- The launcher is not an application — it is part of the desktop. With no
  applications installed it becomes a run dialog, so it still does something
  useful.
- The bar, the wallpaper, the notifier, the locker and the clipboard manager
  are background parts of the session; none of them opens a window for you to
  work in.
- The session menu covers lock, log out, suspend, reboot and shut down, so you
  never need a terminal to leave.

The moment you install an application, it appears in the launcher; Novex needs
no change.

## Palette

One palette is used by every component:

| Role | Colour |
|---|---|
| base | `#14121a` |
| surface | `#1d1a26` |
| surface 2 | `#262234` |
| border | `#39344a` |
| text | `#ecebf2` |
| muted | `#9a94ab` |
| accent | `#f0b26b` |
| danger | `#e8697f` |

The wallpaper is generated from the same colours by
`assets/generate-wallpaper.py`, which uses only the Python standard library.

## Two ways to install the same desktop

The files are the desktop; there are two ways to put them on a machine.

`install.sh` copies them into one account: configuration in `~/.config`,
commands in `~/.local/bin`, the session wrapper in `/usr/local/bin`. It suits a
checkout and it is what CI exercises.

`packaging/build-deb.sh` builds a Debian package that carries the same files
system-wide, because that is the only route where the installation finishes by
itself: dpkg runs `postinst`, which registers the session with lightdm and
makes it the default, and `postrm`, which takes that file away again. Novex
ships its defaults in `/usr/share/novex` rather than in each home directory —
`novex-session --seed-config` copies them in at first login, and only the files
that are missing, so an edited configuration survives every upgrade.

The dependency list is the same in both routes, and the test suite compares the
package's `Depends`/`Recommends` against `PACKAGES` in `install.sh` so they
cannot drift apart.

## Why these components

- **labwc** — a small stacking compositor, Openbox-compatible configuration,
  no animations. Supports the session-lock and output-power protocols that
  locking and screen blanking need.
- **yambar** — a text bar with no toolkit behind it, so the bar costs almost
  nothing and needs no icon theme.
- **tofi** — one small binary that is both an application launcher and a
  dmenu; the clipboard and session menus reuse it.
- **gtklock** — locks through `ext-session-lock-v1`, so the compositor, not
  the locker, guarantees that nothing is shown over the lock screen.

## Resource use

Nothing here polls faster than once a second. The bar polls the battery every
30 seconds and the network every 5; the clock updates once a minute. With no
applications running, a Novex session idles at a few hundred MB, most of which
is the compositor's graphics buffers.
