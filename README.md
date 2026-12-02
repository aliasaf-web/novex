# Novex

A calm, keyboard-first desktop environment for **Debian 13 "trixie"**.

Novex is not a fork or a remix: it is a small, explicit assembly of Wayland
components with one opinionated look and one set of key bindings, installed
into your home directory by a script you can undo.

```
compositor   labwc     stacking, Openbox-compatible, no animations
bar          yambar    text-only status line, 30 px, top edge
launcher     tofi      search-based, single frame
terminal     foot      Wayland-native, 10 000 lines of scrollback
notices      dunst     rounded, palette-matched
locker       gtklock   GTK screen lock with a styled password prompt
wallpaper    swaybg    one procedurally generated image, four scale modes
```

## What you get

- **A working session you can log into.** `install.sh` registers a "Novex"
  entry with your display manager, so it appears next to GNOME/KDE/Sway.
- **A consistent desk.** Windows, menus, bar, notifications, terminal, GTK
  applications and the lock screen share one palette (see
  [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#palette)).
- **Super-key driven habit.** Super+D launches, Super+Return opens a terminal,
  Super+X is the session menu, Super+1…4 are workspaces. The full table is in
  [docs/KEYBINDINGS.md](docs/KEYBINDINGS.md).
- **A reversible install.** Existing config files are archived before they are
  replaced, and a copy of the uninstaller is left at
  `~/.local/share/novex/uninstall.sh`, so undoing needs no download.
- **A self check.** The installer ends by running `novex-doctor`, which reports
  what is present, what is missing and where each file is expected to live.
- **An honest security note.** [docs/SECURITY.md](docs/SECURITY.md) lists what
  runs with what privilege, what leaves the machine (nothing), the audit
  findings and the risks that are accepted on purpose.

## Requirements

- Debian 13 (trixie) on x86-64, arm64 or any architecture Debian builds
  Wayland for. ARM boards work; Intel/AMD/NVIDIA GPUs all work, see
  [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md#graphics).
- A Wayland-capable graphics stack (Mesa or the vendor driver). NVIDIA needs
  the `nvidia-driver` package and kernel modesetting enabled.
- ~600 MB of disk space for the package set, and `sudo` for the package step.
- A display manager (LightDM, greetd, GDM, SDDM) to offer the session. Novex
  does not replace the login screen.

## Install

One command. It checks the distribution, asks for your password once, installs
the packages, writes the configuration, registers the session with your login
screen, and verifies the result — there is nothing to run afterwards.

```sh
curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh | bash
```

No `curl`? Use wget instead:

```sh
bash -c "$(wget -qO- https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh)"
```

Then reboot, pick **Novex** in the login screen's session menu, and log in.

Prefer git, or want to read the code first? Same result, one line:

```sh
git clone https://github.com/aliasaf-web/novex.git && ./novex/install.sh
```

(`git` comes with most Debian desktops; `sudo apt install -y git` if not.)

Both routes end by running `novex-doctor` themselves and exit non-zero if a
required piece is missing, so "installed" always means "checked".

Useful flags:

| Flag | Effect |
| --- | --- |
| `--no-packages` | skip `apt`, assume the packages are already installed |
| `--prefix DIR` | install under `DIR` instead of `$HOME` (for testing) |
| `--dry-run` | print every action, change nothing |
| `--force` | replace files without taking a backup |

Uninstall (packages are left in place on purpose — removing them can break
other sessions):

```sh
~/.local/share/novex/uninstall.sh      # or --purge to drop the backups too
```

## Key bindings at a glance

| Keys | Action |
| --- | --- |
| `Super+Return` | terminal |
| `Super+D` | application launcher |
| `Super+X` | session menu (lock, log out, suspend, reboot, shut down) |
| `Super+Escape` | desktop menu (right click does the same) |
| `Alt+Tab` | next window |
| `Super+Q` | close window |
| `Super+Tab` | next window |
| `Super+1…4` | switch workspace |
| `Super+Shift+←/→/↑/↓` | snap window to a half of the screen |
| `Super+L` | lock the screen |
| `Print` | screenshot of a region |

All fifty bindings, including the media keys, are listed in
[docs/KEYBINDINGS.md](docs/KEYBINDINGS.md).

## Repository layout

```
bin/                 helper commands (launcher, lock, volume, screenshots, doctor)
config/labwc/        compositor config, root menu, autostart, environment, theme
config/yambar/       status bar layout
config/foot/         terminal colours and font
config/dunst/        notification styling
config/gtklock/      lock screen config and stylesheet
config/gtk-3.0/      GTK 3 palette overrides for ordinary applications
config/gtk-4.0/      GTK 4 palette overrides (kept in sync by the tests)
config/wayland-sessions/  display-manager entry
assets/              wallpaper generator and the generated image
docs/                install, key bindings, architecture, troubleshooting, security
tests/run-tests.sh   validation suite (no graphical session required)
bootstrap.sh         one-command download-and-install wrapper
install.sh           per-user installer
uninstall.sh         restore and remove
```

## Development

```sh
make test        # same as ./tests/run-tests.sh
make check       # tests + shellcheck when installed
make wallpaper   # regenerate assets/wallpapers/novex-dusk.png
make install     # ./install.sh
```

The suite runs offline. It checks shell syntax, XML/YAML/INI parsing, that
every menu and key binding points at a program that exists, that the palette is
the same in every component, that the documentation covers every binding, and
that `install.sh` → `uninstall.sh` round-trips in a throwaway prefix.

What it cannot check is whether a session actually comes up on your hardware.
That is what `novex-doctor` inside the session is for.

## Customising

| Want | Edit |
| --- | --- |
| different palette | `config/gtk-3.0/gtk.css`, `config/gtk-4.0/gtk.css`, `config/labwc/themes/novex/themerc`, `config/foot/foot.ini`, `config/dunst/dunstrc`, `config/yambar/config.yml` |
| different keys | `config/labwc/rc.xml`, then `kill -HUP $(pidof labwc)` |
| different menu | `config/labwc/menu.xml`, then `kill -HUP $(pidof labwc)` |
| different font | `rc.xml` `<font>` blocks, `foot.ini`, `dunstrc`, `yambar/config.yml` |
| different wallpaper | drop images in `~/.local/share/novex/wallpapers/`, then `novex-wallpaper --next` |

After editing, re-run `./tests/run-tests.sh`; it fails on a binding that points
at nothing or a colour that only half the desktop knows about.

## Licence

MIT, see [LICENSE](LICENSE).
