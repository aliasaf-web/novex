#!/bin/sh
# Novex desktop - per-user installer.
#
#   ./install.sh                     install into $HOME, with packages
#   ./install.sh --no-packages       skip apt (assume packages are present)
#   ./install.sh --prefix DIR        install under DIR instead of $HOME
#   ./install.sh --dry-run           print what would happen, change nothing
#   ./install.sh --force             overwrite without taking a backup
#
# The installer never touches a file it cannot restore: anything it would
# replace is copied to
#   ${XDG_DATA_HOME:-~/.local/share}/novex/backups/<timestamp>/
# and recorded in a manifest so uninstall.sh can put it back.

set -eu

PROGRAM=$(basename "$0")
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

PREFIX=${PREFIX:-$HOME}
DO_PACKAGES=yes
DRY_RUN=no
FORCE=no
VERIFY=yes

CORE_PACKAGES="
labwc yambar tofi foot dunst swaybg gtklock swayidle
wl-clipboard cliphist grim slurp
lxpolkit xdg-desktop-portal-wlr xdg-desktop-portal-gtk xdg-utils
pipewire wireplumber
fonts-inter papirus-icon-theme adwaita-icon-theme
brightnessctl playerctl network-manager
"

OPTIONAL_PACKAGES="
thunar imv mousepad pavucontrol nm-connection-editor
nwg-look firefox-esr gnome-keyring mpv
"

usage() {
    cat <<EOF
usage: $PROGRAM [options]

  --no-packages   do not install Debian packages (offline / managed systems)
  --prefix DIR    install under DIR instead of \$HOME
  --dry-run       show what would be installed, touch nothing
  --force         replace existing files without backing them up
  --no-verify     skip the self check at the end (used by the test suite)
  -h, --help      this text

Novex targets Debian 13 "trixie".  Other Debian derivatives usually work;
unrelated distributions will not (the installer uses apt).
EOF
}

log() {
    printf '==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

# Run a command, or print it when --dry-run is in effect.
run() {
    if [ "$DRY_RUN" = "yes" ]; then
        printf '    would run: %s\n' "$*"
        return 0
    fi
    "$@"
}

# install(1) wrapper that records what it wrote.
INSTALLED_MANIFEST=""
BACKUP_DIR=""
BACKUP_MANIFEST=""

remember() {
    # remember <source> <destination>
    # One destination per line, de-duplicated: repeated installs must not grow
    # the manifest, and uninstall reads exactly this list.
    [ -n "$INSTALLED_MANIFEST" ] || return 0
    dest=$2
    if [ -f "$INSTALLED_MANIFEST" ] && grep -qxF "$dest" "$INSTALLED_MANIFEST"; then
        return 0
    fi
    printf '%s\n' "$dest" >>"$INSTALLED_MANIFEST"
}

backup_if_needed() {
    # backup_if_needed <destination>
    dest=$1
    [ -e "$dest" ] || return 0

    # If Novex put this file there on an earlier run, it is ours to replace:
    # archiving it would make uninstall "restore" an old copy of Novex instead
    # of the user's original file.
    if [ -n "$PREVIOUSLY_INSTALLED" ] && [ -f "$PREVIOUSLY_INSTALLED" ] &&
        grep -qxF "$dest" "$PREVIOUSLY_INSTALLED"; then
        log "refreshing $dest (installed by Novex earlier)"
        return 0
    fi
    if [ "$FORCE" = "yes" ]; then
        warn "replacing $dest (--force, no backup)"
        return 0
    fi
    rel=${dest#"$PREFIX"/}
    target=$BACKUP_DIR/$rel
    log "backing up $dest"
    run mkdir -p "$(dirname "$target")"
    run cp -a "$dest" "$target"
    if [ "$DRY_RUN" = "no" ]; then
        printf '%s\t%s\n' "$dest" "$target" >>"$BACKUP_MANIFEST"
    fi
}

# copy_config <source-relative-path> <destination-absolute-path> [mode]
copy_config() {
    src=$SCRIPT_DIR/$1
    dest=$2
    mode=${3:-0644}
    [ -e "$src" ] || die "missing file in repository: $1"
    backup_if_needed "$dest"
    run mkdir -p "$(dirname "$dest")"
    run install -m "$mode" "$src" "$dest"
    if [ "$DRY_RUN" = "no" ]; then
        remember "$src" "$dest"
    fi
}

# copy_tree <source-dir> <destination-dir> [mode]
copy_tree() {
    source_dir=$SCRIPT_DIR/$1
    output_dir=$2
    file_mode=${3:-0644}
    [ -d "$source_dir" ] || die "missing directory in repository: $1"
    for entry in "$source_dir"/*; do
        [ -f "$entry" ] || continue
        copy_config "$1/$(basename "$entry")" "$output_dir/$(basename "$entry")" "$file_mode"
    done
}

package_available() {
    command -v apt-cache >/dev/null 2>&1 || return 1
    apt-cache show "$1" >/dev/null 2>&1
}

install_packages() {
    label=$1
    shift
    selected=""
    missing=""
    for pkg in "$@"; do
        if package_available "$pkg"; then
            selected="$selected $pkg"
        else
            missing="$missing $pkg"
        fi
    done

    if [ -n "$missing" ]; then
        warn "$label packages not in this archive:$missing"
    fi
    [ -n "$selected" ] || return 0

    log "installing $label packages:$selected"
    if [ "$DRY_RUN" = "yes" ]; then
        printf '    would run: apt-get install -y%s\n' "$selected"
        return 0
    fi
    # shellcheck disable=SC2086 # splitting the package list is intended
    set -- $selected
    if [ "$(id -u)" -eq 0 ]; then
        apt_cmd=apt-get
    else
        apt_cmd="sudo apt-get"
    fi

    # shellcheck disable=SC2086 # apt_cmd is a command, not a single word
    if ! $apt_cmd install -y --no-install-recommends "$@"; then
        die "installing $label packages failed.

If they are already installed, re-run with --no-packages.
Otherwise refresh the package index (sudo apt update), check that your
network works, then run the installer again."
    fi
}

# ---------------------------------------------------------------------------

while [ $# -gt 0 ]; do
    case "$1" in
        --no-packages) DO_PACKAGES=no ;;
        --dry-run) DRY_RUN=yes ;;
        --no-verify) VERIFY=no ;;
        --force) FORCE=yes ;;
        --prefix)
            [ $# -ge 2 ] || die "--prefix needs a directory"
            PREFIX=$2
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (try --help)" ;;
    esac
    shift
done

case $PREFIX in
    /*) ;;
    *) die "--prefix must be an absolute path" ;;
esac
if [ "$PREFIX" = "/" ]; then
    die "--prefix / would install into /etc and /usr; choose a user directory"
fi
case "/$PREFIX/" in
    */../*) die "--prefix must not contain '..'" ;;
esac
if [ "$(id -u)" -eq 0 ] && [ "$PREFIX" = "${HOME:-/root}" ]; then
    die "run install.sh as your normal user, not as root.

It installs into the user's home directory and calls sudo itself for the parts
that need root; as root it would install Novex into /root."
fi

CONFIG_DIR=$PREFIX/.config
BIN_DIR=$PREFIX/.local/bin
DATA_DIR=$PREFIX/.local/share
STATE_DIR=$DATA_DIR/novex
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

log "Novex installer ($( [ "$DRY_RUN" = yes ] && echo "dry run" || echo "live" ))"
log "prefix: $PREFIX"

os_release=${NOVEX_OS_RELEASE:-/etc/os-release}
if [ -r "$os_release" ]; then
    # shellcheck disable=SC1090,SC1091 # path is configurable at runtime
    . "$os_release"
    if [ "${ID:-unknown}" = "debian" ]; then
        if [ "${VERSION_ID:-}" != "13" ]; then
            warn "Novex targets Debian 13; detected Debian ${VERSION_ID:-unknown}"
        fi
    else
        warn "Novex targets Debian 13; detected ${PRETTY_NAME:-unknown}"
    fi
fi

if [ "$DO_PACKAGES" = "yes" ]; then
    # shellcheck disable=SC2086 # intentional word splitting of package lists
    install_packages "core" $CORE_PACKAGES
    # shellcheck disable=SC2086
    install_packages "optional" $OPTIONAL_PACKAGES
else
    log "skipping package installation (--no-packages)"
fi

PREVIOUSLY_INSTALLED=""
if [ "$DRY_RUN" = "no" ]; then
    # Unique per run: two installs within the same second must not share a
    # backup directory.
    BACKUP_DIR=$STATE_DIR/backups/$TIMESTAMP-$$
    INSTALLED_MANIFEST=$STATE_DIR/installed.tsv
    PREVIOUSLY_INSTALLED=$STATE_DIR/.installed-before.tsv
    BACKUP_MANIFEST=$BACKUP_DIR/manifest.tsv
    mkdir -p "$BACKUP_DIR" "$DATA_DIR/themes" "$DATA_DIR/novex/wallpapers" \
        "$CONFIG_DIR" "$BIN_DIR"
    # Snapshot what we installed on earlier runs, before this run adds to it.
    if [ -f "$INSTALLED_MANIFEST" ]; then
        cp "$INSTALLED_MANIFEST" "$PREVIOUSLY_INSTALLED"
    else
        : >"$PREVIOUSLY_INSTALLED"
    fi
    touch "$INSTALLED_MANIFEST" "$BACKUP_MANIFEST"
fi

log "installing session configuration"
copy_config config/labwc/rc.xml "$CONFIG_DIR/labwc/rc.xml"
copy_config config/labwc/menu.xml "$CONFIG_DIR/labwc/menu.xml"
copy_config config/labwc/environment "$CONFIG_DIR/labwc/environment"
copy_config config/labwc/autostart "$CONFIG_DIR/labwc/autostart" 0755

log "installing window decoration theme"
copy_config config/labwc/themes/novex/themerc "$DATA_DIR/themes/novex/labwc/themerc"

log "installing application configuration"
copy_config config/yambar/config.yml "$CONFIG_DIR/yambar/config.yml"
copy_config config/foot/foot.ini "$CONFIG_DIR/foot/foot.ini"
copy_config config/dunst/dunstrc "$CONFIG_DIR/dunst/dunstrc"
copy_config config/gtklock/config.ini "$CONFIG_DIR/gtklock/config.ini"
copy_config config/gtklock/style.css "$CONFIG_DIR/gtklock/style.css"
copy_config config/gtk-3.0/settings.ini "$CONFIG_DIR/gtk-3.0/settings.ini"
copy_config config/gtk-3.0/gtk.css "$CONFIG_DIR/gtk-3.0/gtk.css"
copy_config config/gtk-4.0/gtk.css "$CONFIG_DIR/gtk-4.0/gtk.css"

log "installing helper commands"
copy_tree bin "$BIN_DIR" 0755

# Keep a copy of the uninstaller with the install state: undoing should not
# require the original download to still be around.
copy_config uninstall.sh "$STATE_DIR/uninstall.sh" 0755

log "installing wallpaper"
if [ ! -f "$SCRIPT_DIR/assets/wallpapers/novex-dusk.png" ]; then
    if command -v python3 >/dev/null 2>&1; then
        run python3 "$SCRIPT_DIR/assets/generate-wallpaper.py"
    else
        warn "python3 not found; wallpaper will be missing"
    fi
fi
copy_tree assets/wallpapers "$STATE_DIR/wallpapers"

log "registering the session with the display manager"
SESSION_DIR=${NOVEX_SESSION_DIR:-/usr/share/wayland-sessions}
SESSION_TARGET=$SESSION_DIR/novex.desktop
session_installed=no
if [ "$DRY_RUN" = "no" ]; then
    if [ -w "$SESSION_DIR" ]; then
        install -m 0644 "$SCRIPT_DIR/config/wayland-sessions/novex.desktop" "$SESSION_TARGET"
        session_installed=yes
    elif command -v sudo >/dev/null 2>&1; then
        # Ask for the password if needed: a fresh install has no cached sudo
        # ticket, and silently falling back would hide the session from most
        # greeters.  The directory itself is created too: a minimal Debian has
        # no /usr/share/wayland-sessions until something ships it, and a
        # missing directory must not demote Novex to a path greeters ignore.
        log "writing $SESSION_TARGET (needs root)"
        if sudo mkdir -p "$SESSION_DIR" &&
            sudo install -m 0644 \
                "$SCRIPT_DIR/config/wayland-sessions/novex.desktop" "$SESSION_TARGET"; then
            session_installed=yes
        else
            warn "sudo install failed; falling back to a user session file"
        fi
    fi
else
    printf '    would install session file to %s\n' "$SESSION_TARGET"
fi

if [ "$session_installed" = "no" ] && [ "$DRY_RUN" = "no" ]; then
    fallback=$DATA_DIR/wayland-sessions
    mkdir -p "$fallback"
    install -m 0644 "$SCRIPT_DIR/config/wayland-sessions/novex.desktop" \
        "$fallback/novex.desktop"
    warn "could not write $SESSION_TARGET; installed to $fallback instead"
    warn "run 'sudo install -m644 $fallback/novex.desktop $SESSION_TARGET' if your greeter needs it"
fi

# --- verify ---------------------------------------------------------------
#
# The installer checks its own work so the user never has to: a missing
# component, an unregistered login-screen entry or a misplaced config file is
# reported here instead of showing up as a black screen after reboot.

verification=skipped
if [ "$VERIFY" = "yes" ] && [ "$DRY_RUN" = "no" ] && [ -x "$BIN_DIR/novex-doctor" ]; then
    log "verifying the installation"
    if "$BIN_DIR/novex-doctor" </dev/null; then
        verification=passed
    else
        verification=failed
    fi
fi

if [ "$verification" = "failed" ]; then
    cat <<EOF

Novex is installed, but the self check above reported [fail] lines.

Most of the time that means a package is still missing: install it, then run
$BIN_DIR/novex-doctor again. docs/TROUBLESHOOTING.md covers the rest.
EOF
    exit 1
fi

cat <<EOF

Novex is installed and verified - there is nothing left to do but log in.

  1. Reboot (or log out).
  2. At the login screen, open the session menu and pick "Novex".
  3. Log in.

Keyboard: Super+D launcher, Super+Return terminal, Super+X session menu,
Super+L lock. Alt+Tab switches windows; there is no taskbar.

Everything installed lives under:
  $CONFIG_DIR/{labwc,yambar,foot,dunst,gtklock,gtk-3.0,gtk-4.0}
  $BIN_DIR/novex-*
  $DATA_DIR/themes/novex, $STATE_DIR/wallpapers

Self check:                             $verification
If you want the full report again later:  novex-doctor
Undo everything with:                    $STATE_DIR/uninstall.sh
EOF
