#!/bin/sh
# Novex desktop - uninstaller.
#
#   ./uninstall.sh                remove Novex, restore the files it replaced
#   ./uninstall.sh --dry-run      show what would be removed
#   ./uninstall.sh --prefix DIR   uninstall from DIR instead of $HOME
#   ./uninstall.sh --keep-config  keep configuration, remove only commands
#   ./uninstall.sh --purge        also delete Novex's own backup archives
#
# Packages installed by install.sh are left alone: removing them could break
# other sessions on the machine.  The list is printed at the end instead.

set -eu

PROGRAM=$(basename "$0")
PREFIX=${PREFIX:-$HOME}
DRY_RUN=no
KEEP_CONFIG=no
PURGE=no

usage() {
    cat <<EOF
usage: $PROGRAM [options]

  --prefix DIR   uninstall from DIR instead of \$HOME
  --dry-run      show what would be removed, touch nothing
  --keep-config  remove helper commands but keep configuration files
  --purge        delete the Novex state directory including backups
  -h, --help     this text
EOF
}

log() {
    printf '==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

run() {
    if [ "$DRY_RUN" = "yes" ]; then
        printf '    would run: %s\n' "$*"
        return 0
    fi
    "$@"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY_RUN=yes ;;
        --keep-config) KEEP_CONFIG=yes ;;
        --purge) PURGE=yes ;;
        --prefix)
            [ $# -ge 2 ] || { printf 'error: --prefix needs a directory\n' >&2; exit 2; }
            PREFIX=$2
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'error: unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done

case $PREFIX in
    /*) ;;
    *) printf 'error: --prefix must be an absolute path\n' >&2; exit 2 ;;
esac

CONFIG_DIR=$PREFIX/.config
BIN_DIR=$PREFIX/.local/bin
DATA_DIR=$PREFIX/.local/share
STATE_DIR=$DATA_DIR/novex
INSTALLED_MANIFEST=$STATE_DIR/installed.tsv

log "Novex uninstaller ($( [ "$DRY_RUN" = yes ] && echo "dry run" || echo "live" ))"
log "prefix: $PREFIX"

# 1. Helper commands (all of them, always).
if [ -d "$BIN_DIR" ]; then
    for file in "$BIN_DIR"/novex-*; do
        [ -e "$file" ] || continue
        log "removing $file"
        run rm -f "$file"
    done
fi

# 2. Session configuration.
#
# Only files this installer actually wrote are removed, and only inside the
# prefix: a stale or hand-edited manifest can therefore never delete something
# outside the install location. Older installs without a manifest fall back to
# the known file list.
if [ "$KEEP_CONFIG" = "no" ]; then
    removed=no

    if [ -f "$INSTALLED_MANIFEST" ]; then
        while IFS= read -r entry; do
            [ -n "$entry" ] || continue
            case $entry in
                "$PREFIX"/*) ;;
                *)
                    warn "ignoring manifest entry outside $PREFIX: $entry"
                    continue
                    ;;
            esac
            [ -e "$entry" ] || continue
            log "removing $entry"
            run rm -f "$entry"
            removed=yes
        done <"$INSTALLED_MANIFEST"
    fi

    if [ "$removed" = "no" ]; then
        for entry in \
            "$CONFIG_DIR/labwc/rc.xml" \
            "$CONFIG_DIR/labwc/menu.xml" \
            "$CONFIG_DIR/labwc/environment" \
            "$CONFIG_DIR/labwc/autostart" \
            "$CONFIG_DIR/yambar/config.yml" \
            "$CONFIG_DIR/foot/foot.ini" \
            "$CONFIG_DIR/dunst/dunstrc" \
            "$CONFIG_DIR/gtklock/config.ini" \
            "$CONFIG_DIR/gtklock/style.css" \
            "$CONFIG_DIR/gtk-3.0/settings.ini" \
            "$CONFIG_DIR/gtk-3.0/gtk.css" \
            "$CONFIG_DIR/gtk-4.0/gtk.css" \
            "$DATA_DIR/themes/novex/labwc/themerc"
        do
            [ -e "$entry" ] || continue
            log "removing $entry"
            run rm -f "$entry"
        done
    fi

    # Directories that only exist because of Novex.
    for dir in \
        "$DATA_DIR/themes/novex/labwc" \
        "$DATA_DIR/themes/novex" \
        "$CONFIG_DIR/gtklock" \
        "$CONFIG_DIR/yambar" \
        "$CONFIG_DIR/labwc"
    do
        if [ -d "$dir" ] && [ -z "$(ls -A "$dir" 2>/dev/null)" ]; then
            run rmdir "$dir"
        fi
    done
fi

# 3. The session file registered with the display manager.
SESSION_FILE=/usr/share/wayland-sessions/novex.desktop
if [ -f "$SESSION_FILE" ]; then
    if [ -w /usr/share/wayland-sessions ]; then
        log "removing $SESSION_FILE"
        run rm -f "$SESSION_FILE"
    elif command -v sudo >/dev/null 2>&1; then
        log "removing $SESSION_FILE (sudo)"
        run sudo rm -f "$SESSION_FILE"
    else
        warn "cannot remove $SESSION_FILE without root: sudo rm $SESSION_FILE"
    fi
fi
if [ -f "$DATA_DIR/wayland-sessions/novex.desktop" ]; then
    log "removing $DATA_DIR/wayland-sessions/novex.desktop"
    run rm -f "$DATA_DIR/wayland-sessions/novex.desktop"
fi

# 4. Restore everything that install.sh moved into the backup archive.
if [ -f "$INSTALLED_MANIFEST" ] && [ "$KEEP_CONFIG" = "no" ]; then
    latest_backup=""
    if [ -d "$STATE_DIR/backups" ]; then
        latest_backup=$(find "$STATE_DIR/backups" -mindepth 1 -maxdepth 1 -type d |
            LC_ALL=C sort | tail -n 1)
    fi
    if [ -n "$latest_backup" ] && [ -f "$latest_backup/manifest.tsv" ]; then
        log "restoring files from $latest_backup"
        while IFS="$(printf '\t')" read -r original saved; do
            [ -n "$original" ] || continue
            [ -f "$saved" ] || continue
            case $original in
                "$PREFIX"/*) ;;
                *)
                    warn "refusing to restore outside $PREFIX: $original"
                    continue
                    ;;
            esac
            log "restoring $original"
            run mkdir -p "$(dirname "$original")"
            run cp -a "$saved" "$original"
        done <"$latest_backup/manifest.tsv"
    fi
fi

# 5. State directory (wallpapers, manifests, backups).
if [ "$PURGE" = "yes" ] && [ -d "$STATE_DIR" ]; then
    log "removing $STATE_DIR"
    run rm -rf "$STATE_DIR"
else
    if [ -d "$STATE_DIR/wallpapers" ]; then
        log "removing $STATE_DIR/wallpapers"
        run rm -rf "$STATE_DIR/wallpapers"
    fi
    run rm -f "$INSTALLED_MANIFEST"
    warn "backups kept in $STATE_DIR/backups (use --purge to delete them)"
fi

cat <<EOF

Novex has been removed from $PREFIX.

The Debian packages install.sh added were left in place.  To remove them:
  sudo apt-get remove labwc yambar tofi foot dunst swaybg gtklock swayidle \\
      cliphist wl-clipboard grim slurp lxpolkit xdg-desktop-portal-wlr
EOF
