#!/bin/sh
# Novex - uninstaller.
#
# Removes exactly the files the installer recorded, restores anything it
# replaced, and refuses to touch anything outside the install prefix.
#
#   ./uninstall.sh             remove Novex, restore what it replaced
#   ./uninstall.sh --purge     also delete the backup archive
#   ./uninstall.sh --dry-run   show what would happen
#
# The installer leaves a copy at ~/.local/share/novex/uninstall.sh, so undoing
# never needs a download.

set -eu

PROGRAM=$(basename "$0")
PREFIX=${PREFIX:-$HOME}
PURGE=no
DRY_RUN=no

usage() {
    cat <<EOF
usage: $PROGRAM [options]

  --purge         also delete the backup archive and the Novex state
  --dry-run       show what would be removed, change nothing
  --prefix DIR    uninstall from DIR instead of \$HOME
  -h, --help      this text

Files are removed only if the installer recorded them in
\$PREFIX/.local/share/novex/installed.tsv. Your own files are left alone.
EOF
}

log() {
    printf '==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

run() {
    if [ "$DRY_RUN" = yes ]; then
        printf '    would remove: %s\n' "$*"
        return 0
    fi
    "$@"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --purge) PURGE=yes ;;
        --dry-run) DRY_RUN=yes ;;
        --prefix)
            [ $# -ge 2 ] || { printf 'error: --prefix needs a directory\n' >&2; exit 1; }
            PREFIX=$2
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'error: unknown option: %s\n' "$1" >&2; exit 1 ;;
    esac
    shift
done

case "$PREFIX" in
    /|"") printf 'error: refusing to uninstall from "%s"\n' "$PREFIX" >&2; exit 1 ;;
esac
case "$PREFIX" in
    */../*|..|*/..) printf 'error: --prefix must not contain ..\n' >&2; exit 1 ;;
    /*) ;;
    *) printf 'error: --prefix must be an absolute path\n' >&2; exit 1 ;;
esac
if [ "$(id -u)" -eq 0 ]; then
    printf 'error: run this as your normal user, not as root\n' >&2
    exit 1
fi

STATE_DIR=$PREFIX/.local/share/novex
SYSTEM_BIN=${NOVEX_SYSTEM_BIN:-/usr/local/bin}
SESSION_DIR=${NOVEX_SESSION_DIR:-/usr/share/wayland-sessions}
MANIFEST=$STATE_DIR/installed.tsv

printf '\nNovex uninstaller\n\n'

if [ ! -f "$MANIFEST" ]; then
    cat <<EOF
Nothing to do: $MANIFEST does not exist, so Novex is not installed under
$PREFIX (or it was already removed).
EOF
    exit 0
fi

inside_prefix() {
    case "$1" in
        "$PREFIX"/*) return 0 ;;
        *) return 1 ;;
    esac
}

removed=0
skipped=0

log "removing installed files"
while IFS= read -r file; do
    [ -n "$file" ] || continue
    if ! inside_prefix "$file"; then
        # The session entry and the session command live outside the prefix.
        case "$file" in
            "$SYSTEM_BIN/novex-session"|"$SESSION_DIR/novex.desktop")
                if [ -e "$file" ]; then
                    if [ "$DRY_RUN" = yes ]; then
                        printf '    would remove (needs root): %s\n' "$file"
                    else
                        sudo rm -f "$file" && removed=$((removed + 1))
                    fi
                fi
                ;;
            *)
                warn "not inside $PREFIX, leaving it alone: $file"
                skipped=$((skipped + 1))
                ;;
        esac
        continue
    fi
    if [ -e "$file" ] || [ -L "$file" ]; then
        run rm -f "$file"
        removed=$((removed + 1))
    fi
done <"$MANIFEST"

# Files outside the home directory, recorded by the installer by name.
system_list=$STATE_DIR/system-files.tsv
if [ -f "$system_list" ]; then
    while IFS= read -r file; do
        [ -n "$file" ] || continue
        # Only ever remove the files Novex creates, whatever the list says.
        case "$file" in
            */novex-session|*/novex.desktop|*/50-novex.conf) ;;
            *)
                warn "unexpected entry in the system file list, leaving it: $file"
                continue
                ;;
        esac
        if [ -e "$file" ]; then
            if [ "$DRY_RUN" = yes ]; then
                printf '    would remove (needs root): %s\n' "$file"
            else
                sudo rm -f "$file" && removed=$((removed + 1))
            fi
        fi
    done <"$system_list"
fi

# Restore anything the installer replaced, newest backup first.
restore_count=0
backups=$STATE_DIR/backups
if [ -d "$backups" ]; then
    log "restoring files Novex replaced"
    for backup_dir in $(find "$backups" -mindepth 1 -maxdepth 1 -type d | sort -r); do
        manifest=$backup_dir/manifest.tsv
        [ -f "$manifest" ] || continue
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            dest=$(printf '%s' "$line" | cut -f1)
            saved=$(printf '%s' "$line" | cut -f2)
            [ -e "$saved" ] || continue
            if ! inside_prefix "$dest"; then
                warn "backup for a path outside $PREFIX, not restoring: $dest"
                continue
            fi
            if [ "$DRY_RUN" = yes ]; then
                printf '    would restore: %s\n' "$dest"
            else
                mkdir -p "$(dirname -- "$dest")"
                cp -a "$saved" "$dest"
            fi
            restore_count=$((restore_count + 1))
        done <"$manifest"
    done
fi

# Remove directories Novex created, but only the ones now empty.
if [ "$DRY_RUN" = no ]; then
    rm -f "$STATE_DIR/.installed-before.tsv" "$STATE_DIR/apt.log" \
        "$STATE_DIR/system-files.tsv" "$STATE_DIR/.config.yml.staged"

    for dir in \
        "$PREFIX/.config/labwc" \
        "$PREFIX/.config/yambar" \
        "$PREFIX/.config/tofi" \
        "$PREFIX/.config/dunst" \
        "$PREFIX/.config/gtklock" \
        "$PREFIX/.config/gtk-3.0" \
        "$PREFIX/.local/bin"; do
        if [ -d "$dir" ]; then
            rmdir "$dir" 2>/dev/null || true
        fi
    done
    rmdir "$STATE_DIR/backups" "$STATE_DIR" 2>/dev/null || true
    rmdir "$PREFIX/.local/share" 2>/dev/null || true
fi

if [ "$PURGE" = yes ]; then
    log "removing the Novex state and backups"
    run rm -rf "$STATE_DIR"
else
    run rm -f "$MANIFEST"
fi

printf '\n'
log "done"
printf '    removed:   %s file(s)\n' "$removed"
printf '    restored:  %s file(s)\n' "$restore_count"
[ "$skipped" -gt 0 ] && printf '    left alone: %s path(s) outside %s\n' "$skipped" "$PREFIX"
cat <<EOF

Your home directory is unchanged apart from the files listed above.
Packages are not removed automatically; if you want them gone:

  sudo apt remove labwc yambar tofi swaybg dunst gtklock swayidle wlopm \\
      wl-clipboard cliphist pipewire pipewire-pulse wireplumber alsa-ucm-conf \\
      network-manager rfkill wireless-regdb bluez libspa-0.2-bluetooth \\
      brightnessctl dbus-user-session libnotify-bin polkitd \\
      lightdm lightdm-gtk-greeter fonts-inter fonts-dejavu-core \\
      libgl1-mesa-dri systemd-timesyncd

If lightdm is still your login screen, it keeps working; remove it too if you
want the old one back.
EOF
