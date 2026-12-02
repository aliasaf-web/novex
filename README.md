# Novex

A clean, lightweight desktop for **Debian 13**, built on the Sway Wayland
compositor. Novex combines automatic tiling with a familiar Windows 10-style
bottom taskbar: a bottom-left Start button, visible open applications, and
system status on the right.

No top bar, dock, desktop icons, widgets, animations, or vendor lock-in.

```
[Novex] [1] [2] [open applications]          [tray] [Online] [Vol 60%] [22%] [12:30] [Power]
```

## Features

- **Simple by default:** click the Novex button for applications, click an open
  app to switch to it, and use the tray for network, sound, battery, and power.
- **Clean tiling:** windows arrange themselves and fill the screen. Dialogs
  still float, and any single window can be toggled floating when needed.
- **Lightweight:** Sway, Waybar, Fuzzel, Mako, Foot, and a small set of GTK
  utilities. No GNOME or KDE stack.
- **Portable:** one repository for a laptop and desktop. Username, keyboard
  layout, monitors, battery, backlight, and GPU are detected or configured per
  machine.
- **Official packages only:** no third-party repositories or `curl | sh`
  installers.
- **Safe to try:** every replaced configuration file is backed up, and
  `./uninstall.sh` restores it.

## Install

On a Debian 13 system with standard utilities and a sudo-capable user:

```sh
git clone https://github.com/aliasaf-web/novex.git
cd novex
./install.sh
```

Reboot and log in on TTY1. Novex starts automatically. If you use a display
manager, select the **Novex** session.

For Wi-Fi management on a system currently configured through
`/etc/network/interfaces`, the installer will offer to migrate to
NetworkManager. You can also do this explicitly:

```sh
./install.sh --migrate-network
```

See [docs/INSTALL.md](docs/INSTALL.md) for options, updates, and recovery.

## Everyday use

| Action | How |
| --- | --- |
| Open an application | Click **Novex**, or press `Super+Space` |
| Switch applications | Click its icon in the bottom bar |
| Switch workspace | Click a number, or press `Super+1` … `Super+9` |
| Close a window | `Super+Q` |
| Lock the screen | `Super+L` |
| Power off or restart | Click **Power**, or press `Super+Esc` |
| See all shortcuts | `Super+/` |

Full list: [docs/KEYBINDINGS.md](docs/KEYBINDINGS.md).

## Multiple machines

The shared configuration is hardware-independent. Machine-specific settings
live in `~/.config/sway/local.conf`, generated on first install from the
machine's keyboard configuration. To reproduce a machine's setup from the
repository, place its settings in:

```
hosts/<hostname>/sway.conf
```

See [hosts/README.md](hosts/README.md) and
[docs/HARDWARE.md](docs/HARDWARE.md).

## Uninstall

```sh
./uninstall.sh
```

This removes Novex and restores backed-up configuration. Installed Debian
packages are left in place. See [docs/UNINSTALL.md](docs/UNINSTALL.md).

## Development checks

```sh
./tests/run-tests.sh
```

The test suite checks shell syntax, package-list consistency, the Waybar
configuration, installer entry points, and Sway configuration when Sway is
available.