# Installing Novex

## Requirements

- Debian 13 (trixie), installed with the standard system utilities
- A normal user account with `sudo` access
- Internet access to the official Debian repositories
- A machine supported by Sway/wlroots (Intel and AMD graphics work out of the box)

Novex does not require a desktop environment to be installed first.

## Install

```sh
git clone https://github.com/aliasaf-web/novex.git
cd novex
./install.sh
```

The installer:

1. Installs the desktop packages from the official Debian repositories.
2. Installs the `Novex` Wayland session and helper commands.
3. Links the configuration into `~/.config`.
4. Generates `~/.config/sway/local.conf` from your keyboard settings and
   optional `hosts/<hostname>/sway.conf` override.
5. Applies the dark GTK theme.
6. Configures TTY1 to start Novex after login.

Reboot when it finishes. Log in on TTY1 and the desktop starts automatically.
If you use a display manager, select **Novex** from the session menu instead.

## Options

| Option | Effect |
| --- | --- |
| `--dry-run` | Print actions without changing the system |
| `--yes` | Accept package prompts; does not enable network migration |
| `--no-packages` | Only install configuration; packages must already exist |
| `--with-printing` | Add CUPS and the printer configuration tool |
| `--migrate-network` | Let NetworkManager replace non-loopback `ifupdown` config |
| `--no-autostart` | Do not add the TTY1 autostart block |
| `--host NAME` | Use `hosts/NAME/sway.conf` as the machine override |
| `--skip-os-check` | Allow a non-Debian-13 system (unsupported) |

## Networking

Debian can configure interfaces through `/etc/network/interfaces` (`ifupdown`)
or NetworkManager, but not both at once. Novex installs NetworkManager so Wi-Fi
and VPN connections are easy to manage from the taskbar.

If the installer finds a non-loopback `ifupdown` configuration, it asks whether
to migrate. The default is **no**. To migrate explicitly:

```sh
./install.sh --migrate-network
```

The original file is backed up under `~/.local/state/novex/backups` and can be
restored with `./uninstall.sh`. Network connections may drop briefly during the
migration.

If you keep `ifupdown`, the network icon may show no managed connections. You
can still use the existing network configuration, or migrate later.

## Updating

```sh
cd novex
git pull
./install.sh
```

Configuration links are refreshed. An existing `~/.config/sway/local.conf` is
left alone.

## Recovery

If the graphical session does not start:

1. Switch to another TTY with `Ctrl+Alt+F2`.
2. Log in and inspect the installer log in `~/.local/state/novex/`.
3. Run `sway --validate --config ~/.config/sway/config`.
4. Start with software rendering if graphics are the problem:

   ```sh
   NOVEX_SOFTWARE_RENDERING=1 novex-session
   ```

The TTY1 autostart block is guarded, so other TTYs remain available.