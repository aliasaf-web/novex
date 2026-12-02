#!/usr/bin/env bash
# Novex installer — Debian 13 (Trixie), Sway desktop
# Installs official Debian packages and links config files.
# Safe to re-run. Backs up existing configs to ~/.config/novex-backup/
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.config/novex-backup"
MANIFEST="$HOME/.config/novex-manifest.txt"

# Packages — exactly what we installed one-by-one on the clean laptop.
# Only official Debian packages. No third-party repos.
PACKAGES=(
  # Window manager + bar + launcher + notifications
  sway waybar fuzzel mako-notifier
  # Terminal (modern, lite — not foot)
  alacritty
  # Background, idle, lock
  swaybg swayidle swaylock
  # X11 compatibility (Android Studio etc.)
  xwayland
  # Audio
  pipewire pipewire-audio pipewire-pulse wireplumber pavucontrol
  # Network + Bluetooth
  network-manager network-manager-gnome blueman
  # Auth (password prompts for system settings)
  polkitd mate-polkit
  # Portals (file pickers, screen share)
  xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk
  # Desktop integration
  xdg-utils xdg-user-dirs gvfs gvfs-backends udisks2 udiskie
  # Screenshots + clipboard
  grim slurp wl-clipboard
  # Brightness + media keys
  brightnessctl playerctl libnotify-bin
  # Fonts + icons + themes
  fonts-noto-core fonts-noto-color-emoji fonts-dejavu-core
  adwaita-icon-theme hicolor-icon-theme gnome-themes-extra
  # Session + tools
  dbus-daemon dbus-user-session pciutils jq git
  # Apps
  chromium pcmanfm
  # Login page
  lightdm lightdm-gtk-greeter
)

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# Flags: --no-packages (skip apt), --dry-run (print only), --skip-os-check
NO_PACKAGES=0
DRY_RUN=0
SKIP_OS_CHECK=0
for arg in "$@"; do
  case "$arg" in
    --no-packages) NO_PACKAGES=1 ;;
    --dry-run) DRY_RUN=1; NO_PACKAGES=1 ;;
    --skip-os-check) SKIP_OS_CHECK=1 ;;
    --yes|-y) : ;;
    *) die "Unknown option: $arg (try --help)" ;;
  esac
done

run() {
  if [[ "$DRY_RUN" == 1 ]]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

# --- Check Debian 13 ---
if [[ "$SKIP_OS_CHECK" != 1 ]]; then
  if [[ -f /etc/debian_version ]]; then
    ver="$(cat /etc/debian_version)"
    log "Debian version: $ver"
    if [[ "$ver" != 13.* ]]; then
      printf 'Warning: Novex targets Debian 13 (Trixie). You have %s. Continue? [y/N] ' "$ver"
      read -r ans
      [[ "$ans" == y || "$ans" == Y ]] || die "Aborted."
    fi
  else
    die "Not a Debian system (/etc/debian_version missing)."
  fi
fi

# --- Install packages ---
if [[ "$NO_PACKAGES" == 1 ]]; then
  log "Skipping package install (--no-packages)"
else
  log "Updating package lists..."
  sudo apt update
  log "Installing ${#PACKAGES[@]} packages..."
  sudo apt install -y "${PACKAGES[@]}"
fi

# --- Create config dirs ---
log "Creating config directories..."
mkdir -p \
  "$HOME/.config/sway" \
  "$HOME/.config/waybar" \
  "$HOME/.config/fuzzel" \
  "$HOME/.config/alacritty" \
  "$HOME/.config/mako" \
  "$HOME/.config/gtk-3.0" \
  "$HOME/.config/gtk-4.0" \
  "$HOME/.config/xdg-desktop-portal" \
  "$BACKUP_DIR"

# --- Backup + link helper ---
link_config() {
  local src="$1" dst="$2"
  if [[ -e "$dst" && ! -L "$dst" ]]; then
    local rel="${dst#"$HOME"/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp -a "$dst" "$BACKUP_DIR/$rel"
    log "Backed up $dst -> $BACKUP_DIR/$rel"
    rm -rf "$dst"
  fi
  mkdir -p "$(dirname "$dst")"
  ln -sfn "$src" "$dst"
  echo "$dst" >> "$MANIFEST.tmp"
  log "Linked $dst"
}

: > "$MANIFEST.tmp"

link_config "$SCRIPT_DIR/config/sway/config"                 "$HOME/.config/sway/config"
link_config "$SCRIPT_DIR/config/waybar/config.jsonc"          "$HOME/.config/waybar/config.jsonc"
link_config "$SCRIPT_DIR/config/waybar/style.css"             "$HOME/.config/waybar/style.css"
link_config "$SCRIPT_DIR/config/fuzzel/fuzzel.ini"            "$HOME/.config/fuzzel/fuzzel.ini"
link_config "$SCRIPT_DIR/config/alacritty/alacritty.toml"     "$HOME/.config/alacritty/alacritty.toml"
link_config "$SCRIPT_DIR/config/mako/config"                  "$HOME/.config/mako/config"
link_config "$SCRIPT_DIR/config/gtk-3.0/settings.ini"         "$HOME/.config/gtk-3.0/settings.ini"
link_config "$SCRIPT_DIR/config/gtk-4.0/settings.ini"         "$HOME/.config/gtk-4.0/settings.ini"
link_config "$SCRIPT_DIR/config/xdg-desktop-portal/portals.conf" "$HOME/.config/xdg-desktop-portal/portals.conf"

mv "$MANIFEST.tmp" "$MANIFEST"

# --- Sway session file for LightDM ---
if [[ "$DRY_RUN" == 1 ]]; then
  log "[dry-run] Would create /usr/share/wayland-sessions/sway.desktop and enable lightdm"
else
  log "Creating Sway session file for LightDM..."
  sudo mkdir -p /usr/share/wayland-sessions
  sudo tee /usr/share/wayland-sessions/sway.desktop >/dev/null <<'EOF'
[Desktop Entry]
Name=Sway
Comment=Sway Window Manager
Exec=/usr/bin/sway
Type=Application
DesktopNames=Sway
EOF

  # --- Enable LightDM ---
  log "Enabling LightDM..."
  sudo systemctl enable lightdm 2>/dev/null || true
  # Tell Debian to use LightDM as default display manager
  sudo mkdir -p /etc/X11
  echo "lightdm" | sudo tee /etc/X11/default-display-manager >/dev/null || true

  # --- Enable NetworkManager ---
  log "Enabling NetworkManager..."
  sudo systemctl enable NetworkManager 2>/dev/null || true
fi

# --- User dirs ---
command -v xdg-user-dirs-update >/dev/null 2>&1 && xdg-user-dirs-update 2>/dev/null || true

log "Done. Reboot now:"
log "  sudo reboot"
log "At the login screen, choose Sway, enter your password."
log "Then press Super+Enter for terminal, Super+Space for apps."
