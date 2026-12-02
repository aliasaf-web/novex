# Novex — Clean Debian 13 Desktop

A simple, lightweight desktop for Debian 13 (Trixie) built on Sway (Wayland).

**What you get:**
- Login page (LightDM) → enter name and password → desktop
- Bottom taskbar (Waybar) with workspaces, open apps, clock, network, sound, battery
- App launcher (Fuzzel) — press `Super+Space` to search and open apps
- Terminal (Alacritty) — press `Super+Enter`
- File manager (PCManFM) — press `Super+D`
- Notifications (Mako), screen lock (Swaylock), idle (Swayidle)
- Chromium browser, audio (PipeWire), Wi-Fi (NetworkManager), Bluetooth (Blueman)

**Key idea:** No desktop environment. Just Debian base + these packages + config files.

## Quick install

On a fresh Debian 13 base system:

```bash
git clone https://github.com/aliasaf-web/novex.git
cd novex
./install.sh
```

Then reboot. At the login screen, choose **Sway**, enter your password, and you're in.

## Keybindings

| Keys | Action |
|---|---|
| `Super+Enter` | Open terminal (Alacritty) |
| `Super+Space` | Open apps (Fuzzel) |
| `Super+Q` | Close focused window |
| `Super+Shift+Q` | Close focused window (official Sway style) |
| `Super+D` | Open file manager (PCManFM) |
| `Super+1` … `Super+9` | Switch workspace |
| `Super+Shift+1` … `Super+Shift+9` | Move window to workspace |
| `Super+Left/Down/Up/Right` | Move focus |
| `Super+Shift+Left/Down/Up/Right` | Move window |
| `Super+F` | Fullscreen |
| `Super+L` | Lock screen |
| `Super+Shift+E` | Exit Sway |
| `Super+Shift+R` | Reload Sway config |
| `Super+B` | Show/hide bottom bar |
| `Print` | Screenshot |

Full list: `docs/KEYBINDINGS.md`

## Docs

- `docs/INSTALL.md` — step-by-step install (one command at a time)
- `docs/KEYBINDINGS.md` — all shortcuts
- `docs/TROUBLESHOOTING.md` — login loop fix and common issues

## Uninstall

```bash
./uninstall.sh
```

Restores your previous configs from backup.

## Requirements

- Debian 13 (Trixie), amd64
- Internet for `apt`
- A user account with `sudo`

Only official Debian packages are used. No `curl | sh`.
