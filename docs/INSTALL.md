# Installing Novex

## Requirements

- Debian 13 (trixie), any architecture Debian builds Wayland for.
- A Wayland-capable graphics stack (Mesa, or the vendor driver for NVIDIA).
- `sudo`, for the system parts: packages, the login-screen entry, services.
- ~400 MB of disk for the package set.

Novex installs **no applications**. If you want a terminal, a browser or a
file manager, install them yourself afterwards; the launcher will find them.

## Option 1: the Debian package

Recommended, because it is the only route with nothing to do afterwards: dpkg
runs the maintainer scripts, so the session is registered and made lightdm's
default as part of the install itself.

```sh
sudo apt install ./novex_1.0.0_all.deb
sudo reboot
```

Build the package from a checkout with `./packaging/build-deb.sh`; it lands in
`dist/`. `apt` pulls every dependency itself, including lightdm on a machine
that has no login screen yet.

What the package puts where:

- `/usr/bin/novex-*` — the nine commands, on the system `PATH`;
- `/usr/share/wayland-sessions/novex.desktop` — the session entry;
- `/usr/share/novex/` — the default configuration and the wallpaper, copied
  into `~/.config` and `~/.local/share` by `novex-session` the first time an
  account logs in, and never overwritten afterwards;
- `/etc/lightdm/lightdm.conf.d/50-novex.conf` — written by `postinst`, removed
  by `postrm`.

`novex-session --seed-config` re-runs the copy, which restores a file you
deleted or picks up new defaults after an upgrade, without touching anything
you have edited.

Removing it is `sudo apt remove novex`; `purge` removes it the same way, since
the package keeps nothing in `/etc` as a conffile.

If Novex was installed earlier with the script installer, remove that first —
the two would both claim `novex-session`:

```sh
~/.local/share/novex/uninstall.sh
```

## Option 2: git

```sh
sudo apt install -y git
git clone https://github.com/aliasaf-web/novex.git && ./novex/install.sh
sudo reboot
```

## Option 3: one pasted line

```sh
curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh | bash
```

This downloads the sources to a temporary directory, checks them, runs the
same installer, and leaves nothing behind. Without `curl`, use:

```sh
bash -c "$(wget -qO- https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh)"
```

To install a pinned version rather than whatever is on `main`:

```sh
curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh \
  | NOVEX_REF=v1.0.0 NOVEX_SHA256=<sha256> bash
```

With `NOVEX_SHA256` set, the installer refuses to run if the archive does not
match.

## What the installer does

1. Reads `/etc/os-release` and warns if this is not Debian 13.
2. Asks for your password once, then uses `sudo` where it needs to.
3. Installs 29 packages — the desktop and the laptop services, no apps.
   A machine that already has a login screen, or a time daemon other than
   `systemd-timesyncd`, gets three fewer: Novex does not replace what works.
4. Writes the configuration to `~/.config/{labwc,yambar,tofi,dunst,gtklock,gtk-3.0}`,
   archiving anything it replaces.
5. Writes the commands to `~/.local/bin/novex-*` and
   `/usr/local/bin/novex-session`.
6. Registers the session as `/usr/share/wayland-sessions/novex.desktop`.
7. Enables the login screen if the machine had none, starts Bluetooth, and
   enables the audio services.
8. Fills in the battery device name for the bar (or removes the battery block
   on a machine without one).
9. Runs `novex-doctor` and prints the result.

Nothing else is required from you.

## If you have no login screen

A machine installed with GNOME, KDE or Xfce already has one; Novex adds itself
to its list. A minimal installation has none. The installer installs and
enables LightDM in that case.

On a machine with no display manager, the installer also writes
`/etc/lightdm/lightdm.conf.d/50-novex.conf` with `user-session=novex`, so the
login screen starts Novex rather than the empty "Default Xsession" that LightDM
ships and would otherwise preselect. The uninstaller removes that file again.

The login screen itself is left alone: it is stock LightDM, not themed to match
the session. Restyling it would mean shipping a greeter configuration and a
world-readable copy of the wallpaper, which is a lot of system-file surface for
a screen you see for five seconds.

If you installed a display manager *after* Novex, it will not know about the
session if the session file lives only in your home directory. Check with:

```sh
novex-doctor
```

and follow the line it prints, or:

```sh
sudo install -D -m644 ~/.local/share/wayland-sessions/novex.desktop \
    /usr/share/wayland-sessions/novex.desktop
```

## Without a display manager at all

Log in on a text console (`Ctrl+Alt+F3`) and run:

```sh
novex-session
```

## Verifying

```sh
novex-doctor
```

It checks the programs, the configuration files, the login-screen entry, the
graphics drivers, the radios and the audio server, and exits non-zero if a
required piece is missing.

## Updating

```sh
cd novex && git pull && ./install.sh --no-packages
```

`--no-packages` keeps your packages and refreshes the configuration and
commands. Configuration you edited is archived before being replaced; find it
in `~/.local/share/novex/backups/<timestamp>/`. Changes to key bindings or the
bar take effect with `Super+Shift+R`; other changes need a new login.

## Removing

```sh
~/.local/share/novex/uninstall.sh           # restore what Novex replaced
~/.local/share/novex/uninstall.sh --purge   # also delete the backups
```

The uninstaller removes only the files the installer recorded, and only inside
your home directory (plus the two system files it created). Packages are left
installed; the uninstaller prints the command that removes them.

## Testing without installing

```sh
./install.sh --dry-run            # show every step; writes nothing at all
./install.sh --prefix /tmp/try --no-packages --no-verify   # try it for real
./tests/run-tests.sh              # the test suite
```
