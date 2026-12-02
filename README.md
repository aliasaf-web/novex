# Novex

A small, clean desktop for **Debian 13 "trixie"** — assembled from official
Debian packages, with **no applications installed at all**.

Novex is a desktop, not a distribution. It gives you a compositor, a status
bar, a launcher, a wallpaper, notifications, a lock screen, idle management
and the system services a laptop needs: audio, Wi-Fi, Bluetooth, brightness
and the power keys. Installing an application is your decision, not the
installer's.

```
compositor   labwc     windows, key bindings, desktop menu
bar          yambar    battery, volume, Wi-Fi, date and time
launcher     tofi      Super+D, and a run dialog when nothing is installed
wallpaper    swaybg    one generated image
notices      dunst     volume, brightness and battery messages
lock         gtklock   screen lock
idle         swayidle  blank the screen, lock, lock before suspend
display      wlopm     screen off/on
clipboard    cliphist  history behind Super+V
```

## What you get

- **A desktop that boots to a login screen.** The installer registers the
  session and, on a machine with no login screen, sets one up.
- **Zero applications.** No terminal, no browser, no file manager, no editor,
  no media player, no settings app.
- **A laptop that works.** Touchpad tap-to-click and two-finger scroll,
  Wi-Fi, Bluetooth (including headphones), brightness keys, volume keys,
  suspend on lid close, screen blanking and locking when idle.
- **One command, then restart.** The installer checks its own work and reports
  what it found.
- **A way back.** Everything it replaces is archived first, and an uninstaller
  is left behind at `~/.local/share/novex/uninstall.sh`.

## Requirements

- Debian 13 (trixie), x86-64 or arm64, with a Wayland-capable graphics stack.
- `sudo` for the system parts (packages, login screen).
- About 400 MB of disk for the package set.

## Install

As a Debian package — nothing to do afterwards, the login screen already starts
Novex:

```sh
sudo apt install ./novex_1.0.0_all.deb
sudo reboot
```

From source, with the same result:

```sh
sudo apt install -y git
git clone https://github.com/aliasaf-web/novex.git && ./novex/install.sh
sudo reboot
```

The package is built from a checkout with `./packaging/build-deb.sh`; it lands
in `dist/`. Installing by package is the recommended route because dpkg runs
the maintainer scripts, so registering the session and making it the login
screen's default happen inside the install rather than as a step afterwards.

Prefer a single pasted line? It downloads the sources, checks them and runs
the same installer:

```sh
curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh | bash
```

To pin an exact version, set a tag and its checksum:

```sh
curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh \
  | NOVEX_REF=v1.0.0 NOVEX_SHA256=<sha256 of the archive> bash
```

## After installing

| Keys | |
|---|---|
| `Super+D` | launcher |
| `Super+V` | clipboard history |
| `Super+X` | session menu: lock, log out, suspend, reboot, shut down |
| `Super+L` | lock the screen |
| `Super+1…4` | switch desktop |
| `Alt+Tab` | switch window |
| volume / brightness / wireless keys | work as labelled |

Full list: [docs/KEYBINDINGS.md](docs/KEYBINDINGS.md).

## Undo

```sh
~/.local/share/novex/uninstall.sh
```

Removes only the files the installer recorded, and restores anything it
replaced. `--purge` also deletes the backup archive.

## Documentation

- [docs/INSTALL.md](docs/INSTALL.md) — install, verify, update, remove
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — how the pieces fit together
- [docs/KEYBINDINGS.md](docs/KEYBINDINGS.md) — every key
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — when something is wrong

## Honest limits

Novex has been tested as far as a machine without a screen allows: the
installer, the configuration files, the key bindings and the package list are
checked by `tests/run-tests.sh`, and the installer verifies its own work with
`novex-doctor`. It has not yet been run on physical Debian 13 hardware. If
something does not work on your laptop, `novex-doctor` and
[docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) are the place to start.

## Licence

MIT. See [LICENSE](LICENSE).
