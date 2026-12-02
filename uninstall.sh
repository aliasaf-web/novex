#!/usr/bin/env bash
# Novex uninstaller — removes Novex configs, restores backups.
set -Eeuo pipefail

BACKUP_DIR="$HOME/.config/novex-backup"
MANIFEST="$HOME/.config/novex-manifest.txt"

log() { printf '\n==> %s\n' "$*"; }

if [[ -f "$MANIFEST" ]]; then
  log "Removing Novex config links..."
  while IFS= read -r f; do
    [[ -L "$f" ]] && rm -f "$f"
    # Restore backup if it exists
    rel="${f#"$HOME"/}"
    if [[ -e "$BACKUP_DIR/$rel" ]]; then
      mkdir -p "$(dirname "$f")"
      cp -a "$BACKUP_DIR/$rel" "$f"
      log "Restored $f from backup"
    fi
  done < "$MANIFEST"
  rm -f "$MANIFEST"
else
  log "No manifest found — removing known Novex configs..."
  rm -f "$HOME/.config/sway/config" \
        "$HOME/.config/waybar/config.jsonc" \
        "$HOME/.config/waybar/style.css" \
        "$HOME/.config/fuzzel/fuzzel.ini" \
        "$HOME/.config/alacritty/alacritty.toml" \
        "$HOME/.config/mako/config"
fi

log "Removing Sway session file..."
sudo rm -f /usr/share/wayland-sessions/sway.desktop

log "Done. Packages were left installed (remove with apt if you want)."
log "To fully remove packages: sudo apt purge sway waybar fuzzel alacritty lightdm"
