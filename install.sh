#!/bin/sh
# Novex - installer.
#
#   ./install.sh                  install into $HOME, with packages
#   ./install.sh --no-packages    skip apt (packages assumed present)
#   ./install.sh --prefix DIR     install under DIR instead of $HOME
#   ./install.sh --dry-run        show what would happen, change nothing
#   ./install.sh --force          overwrite without backing up
#   ./install.sh --no-verify      skip the self check (used by the tests)
#
# Novex installs no applications. It installs the desktop itself (compositor,
# bar, launcher, wallpaper, notifications, lock, idle, clipboard), the system
# services a laptop needs (audio, Wi-Fi, Bluetooth, brightness, power keys)
# and the login screen, then checks its own work.
#
# Anything it replaces is first copied to
#   ${XDG_DATA_HOME:-~/.local/share}/novex/backups/<timestamp>/
# and recorded in a manifest, so uninstall.sh can put it back.

set -eu

PROGRAM=$(basename "$0")
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

PREFIX=${PREFIX:-$HOME}
DO_PACKAGES=yes
DRY_RUN=no
FORCE=no
VERIFY=yes
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

# The complete package set. Every entry is an official Debian 13 package and
# every entry is either part of the desktop or part of what a laptop needs to
# work. There is no application in this list.
PACKAGES="
labwc yambar tofi swaybg dunst gtklock swayidle wlopm
wl-clipboard cliphist
pipewire pipewire-pulse wireplumber alsa-ucm-conf
network-manager rfkill wireless-regdb
bluez libspa-0.2-bluetooth
brightnessctl
dbus-user-session libnotify-bin polkitd
lightdm lightdm-gtk-greeter fonts-inter fonts-dejavu-core
libgl1-mesa-dri systemd-timesyncd
"

usage() {
    cat <<EOF
usage: $PROGRAM [options]

  --no-packages   do not install Debian packages (offline / managed systems)
  --prefix DIR    install under DIR instead of \$HOME
  --dry-run       show what would be installed, touch nothing
  --force         replace existing files without backing them up
  --no-verify     skip the self check at the end
  -h, --help      this text

Novex targets Debian 13 "trixie". It installs no applications.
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

run() {
    if [ "$DRY_RUN" = yes ]; then
        printf '    would run: %s\n' "$*"
        return 0
    fi
    "$@"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --no-packages) DO_PACKAGES=no ;;
        --no-verify) VERIFY=no ;;
        --dry-run) DRY_RUN=yes ;;
        --force) FORCE=yes ;;
        --prefix)
            [ $# -ge 2 ] || die "--prefix needs a directory"
            PREFIX=$2
            shift
            ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (see --help)" ;;
    esac
    shift
done

case "$PREFIX" in
    /) die "--prefix / would install into /etc and /usr; choose a user directory" ;;
    "") die "empty prefix" ;;
esac
case "$PREFIX" in
    */../*|..|*/..) die "--prefix must not contain '..'" ;;
    /*) ;;
    *) die "--prefix must be an absolute path" ;;
esac
if [ "$(id -u)" -eq 0 ]; then
    die "run this as your normal user, not as root: it installs into $PREFIX and uses sudo for the system parts"
fi
if [ "$PREFIX" = /root ] || [ "$PREFIX" = "$HOME/.." ]; then
    die "refusing to install into $PREFIX"
fi

# --- layout ---------------------------------------------------------------

CONFIG_DIR=$PREFIX/.config
BIN_DIR=$PREFIX/.local/bin
DATA_DIR=$PREFIX/.local/share
STATE_DIR=$DATA_DIR/novex
SYSTEM_BIN=${NOVEX_SYSTEM_BIN:-/usr/local/bin}
SESSION_DIR=${NOVEX_SESSION_DIR:-/usr/share/wayland-sessions}
LIGHTDM_CONF=${NOVEX_LIGHTDM_CONF:-/etc/lightdm/lightdm.conf.d/50-novex.conf}

INSTALLED_MANIFEST=$STATE_DIR/installed.tsv
BACKUP_DIR=$STATE_DIR/backups/$TIMESTAMP-$$
BACKUP_MANIFEST=$BACKUP_DIR/manifest.tsv
PREVIOUSLY_INSTALLED=$STATE_DIR/.installed-before.tsv

# --- distribution check ---------------------------------------------------

os_release=${NOVEX_OS_RELEASE:-/etc/os-release}
if [ -r "$os_release" ]; then
    # shellcheck disable=SC1090,SC1091
    . "$os_release"
    distro=${ID:-unknown}
    version=${VERSION_ID:-unknown}
    if [ "$distro" != debian ]; then
        warn "this is $distro, not Debian; Novex uses apt and Debian package names"
    elif [ "$version" != 13 ]; then
        warn "Novex targets Debian 13 (trixie); detected Debian $version"
    fi
else
    warn "cannot read $os_release; skipping the distribution check"
fi

printf '\nNovex installer\n\n'
printf '  installing into: %s\n' "$PREFIX"
printf '  packages:        %s\n' "$([ "$DO_PACKAGES" = yes ] && echo yes || echo no)"
printf '  mode:            %s\n\n' "$([ "$DRY_RUN" = yes ] && echo 'dry run, nothing changed' || echo 'install')"

if [ "$DRY_RUN" = no ]; then
    if ! command -v sudo >/dev/null 2>&1; then
        die "sudo is required for the system parts (packages, login screen). Install it, or re-run with --no-packages and add the login-screen file by hand."
    fi
    log "asking for your password once"
    sudo -v || die "sudo failed; nothing was changed"
fi

# --- packages -------------------------------------------------------------

# Remember whether the machine already had a login screen, before this
# install adds lightdm. If it did, that one keeps the job and Novex simply
# appears in its session list.
DM_BEFORE=no
for candidate in gdm3 sddm gdm greetd ly; do
    if command -v "$candidate" >/dev/null 2>&1; then
        DM_BEFORE=yes
        break
    fi
done

# Likewise for time sync: systemd-timesyncd conflicts with the other time
# daemons, so never install it over one that is already doing the job.
TIME_DAEMON=no
for candidate in chronyd ntpd openntpd; do
    if command -v "$candidate" >/dev/null 2>&1; then
        TIME_DAEMON=yes
        break
    fi
done

if [ "$DO_PACKAGES" = yes ]; then
    # Skip what this machine already has: a second login screen is not an
    # improvement, and a second time daemon is a conflict.
    # One package per line, so that filtering below works on names rather
    # than on the grouping used for readability in $PACKAGES.
    # shellcheck disable=SC2086
    install_packages=$(printf '%s\n' $PACKAGES | tr ' ' '\n' | grep -v '^$')
    if [ "$DM_BEFORE" = yes ]; then
        install_packages=$(printf '%s\n' "$install_packages" |
            grep -vx -e lightdm -e lightdm-gtk-greeter)
    fi
    if [ "$TIME_DAEMON" = yes ]; then
        install_packages=$(printf '%s\n' "$install_packages" | grep -vx systemd-timesyncd)
    fi

    package_list=$(printf '%s\n' "$install_packages" | sort -u | tr '\n' ' ')
    count=$(printf '%s\n' "$install_packages" | sort -u | grep -c .) || count=0
    log "installing $count packages (no applications among them)"
    if [ "$DRY_RUN" = no ]; then
        command -v apt-get >/dev/null 2>&1 || die "apt-get not found; this is not a Debian system"

        # Pick the display manager without asking. On a machine that already
        # has one, leave that one in charge.
        if [ "$DM_BEFORE" = no ] && command -v debconf-set-selections >/dev/null 2>&1; then
            printf 'lightdm shared/default-x-display-manager select lightdm\n' \
                | sudo debconf-set-selections
        fi

        apt_log=$STATE_DIR/apt.log
        mkdir -p "$STATE_DIR"
        # The log is written by this user, not by root, hence the redirect
        # outside sudo.
        # shellcheck disable=SC2024,SC2086
        if ! sudo DEBIAN_FRONTEND=noninteractive apt-get install -y $package_list \
                >"$apt_log" 2>&1; then
            printf '\n' >&2
            warn "the package step failed; the last lines were:"
            tail -n 15 "$apt_log" >&2 || true
            die "nothing was installed. Check your network and the sources in /etc/apt/sources.list, then run this script again."
        fi
        log "packages installed (full log: $apt_log)"
    else
        printf '    would install: %s\n' "$package_list"
    fi
else
    log "skipping packages (--no-packages)"
fi

# Refuse to walk on if a required program is still missing: a half-installed
# desktop is worse than a clear error.
missing=
for program in labwc yambar tofi swaybg dunst gtklock swayidle wlopm \
               wl-copy cliphist wpctl nmcli brightnessctl; do
    if ! command -v "$program" >/dev/null 2>&1; then
        missing="$missing $program"
    fi
done
if [ -n "$missing" ]; then
    if [ "$DRY_RUN" = yes ]; then
        printf '    would check for:%s\n' "$missing"
    elif [ "$DO_PACKAGES" = yes ]; then
        die "these programs are still missing after the package step:$missing"
    else
        warn "these programs are missing (--no-packages):$missing"
    fi
fi

# --- file helpers ---------------------------------------------------------

# Only a real install touches the state directory. A dry run must not create
# files, and above all must not truncate the manifest: that is what tells the
# uninstaller what to remove.
if [ "$DRY_RUN" = no ]; then
    mkdir -p "$STATE_DIR"
    if [ -f "$INSTALLED_MANIFEST" ]; then
        cp -f "$INSTALLED_MANIFEST" "$PREVIOUSLY_INSTALLED" 2>/dev/null || :
    else
        : >"$PREVIOUSLY_INSTALLED"
    fi
    : >"$INSTALLED_MANIFEST"
fi

# Every variable here is prefixed: this file is POSIX sh, so these are global,
# and a plain $dest or $target would overwrite the caller's loop variable.
backup_if_needed() {
    # backup_if_needed <destination> [file-about-to-be-installed]
    backup_dest=$1
    backup_incoming=${2:-}
    [ -e "$backup_dest" ] || return 0
    [ "$FORCE" = yes ] && return 0
    # Files Novex installed on an earlier run are ours to replace - except when
    # they no longer match what is about to be written, which means you edited
    # them. Edits are archived before being replaced.
    if [ -f "$PREVIOUSLY_INSTALLED" ] &&
        grep -qxF "$backup_dest" "$PREVIOUSLY_INSTALLED"; then
        if [ -z "$backup_incoming" ] || cmp -s "$backup_incoming" "$backup_dest"; then
            return 0
        fi
    fi
    mkdir -p "$BACKUP_DIR"
    [ -f "$BACKUP_MANIFEST" ] || : >"$BACKUP_MANIFEST"
    backup_copy=$BACKUP_DIR$backup_dest
    mkdir -p "$(dirname -- "$backup_copy")"
    cp -a "$backup_dest" "$backup_copy"
    printf '%s\t%s\n' "$backup_dest" "$backup_copy" >>"$BACKUP_MANIFEST"
    printf '    backed up: %s\n' "$backup_dest"
}

remember() {
    # remember <destination>
    remember_dest=$1
    [ -n "${INSTALLED_MANIFEST:-}" ] || return 0
    if [ -f "$INSTALLED_MANIFEST" ] &&
        grep -qxF "$remember_dest" "$INSTALLED_MANIFEST"; then
        return 0
    fi
    printf '%s\n' "$remember_dest" >>"$INSTALLED_MANIFEST"
}

install_tree() {
    # install_tree <source-dir> <destination-dir>
    source_dir=$1
    output_dir=$2
    [ -d "$source_dir" ] || die "missing source directory: $source_dir"
    find "$source_dir" -type f | while IFS= read -r file; do
        relative=${file#"$source_dir"/}
        target=$output_dir/$relative
        if [ "$DRY_RUN" = yes ]; then
            printf '    would install: %s\n' "$target"
            continue
        fi
        mkdir -p "$(dirname -- "$target")"
        backup_if_needed "$target" "$file"
        cp -f "$file" "$target"
        case "$target" in
            */bin/*) chmod 755 "$target" ;;
            *) chmod 644 "$target" ;;
        esac
        remember "$target"
    done
}

# --- configuration --------------------------------------------------------

log "installing configuration"
install_tree "$SCRIPT_DIR/config/labwc" "$CONFIG_DIR/labwc"
install_tree "$SCRIPT_DIR/config/tofi" "$CONFIG_DIR/tofi"
install_tree "$SCRIPT_DIR/config/dunst" "$CONFIG_DIR/dunst"
install_tree "$SCRIPT_DIR/config/gtklock" "$CONFIG_DIR/gtklock"
install_tree "$SCRIPT_DIR/config/gtk-3.0" "$CONFIG_DIR/gtk-3.0"

log "installing commands"
install_tree "$SCRIPT_DIR/bin" "$BIN_DIR"

# --- bar configuration ----------------------------------------------------

# The battery device name differs between laptops, and a wrong name stops
# yambar from starting at all. Detect it, then fill it in - or drop the
# battery block entirely on a machine without one.
log "configuring the status bar"
battery=
power_supply=${NOVEX_BATTERY_DIR:-/sys/class/power_supply}
for candidate in "$power_supply"/BAT* "$power_supply"/CMB*; do
    if [ -d "$candidate" ]; then
        battery=$(basename "$candidate")
        break
    fi
done

bar_source=$SCRIPT_DIR/config/yambar/config.yml
bar_target=$CONFIG_DIR/yambar/config.yml
if [ "$DRY_RUN" = yes ]; then
    printf '    would install: %s (battery: %s)\n' "$bar_target" "${battery:-none}"
else
    mkdir -p "$CONFIG_DIR/yambar"
    # Render first, then compare: a reinstall that changes nothing must not
    # archive anything, but a bar you edited must be archived before it is
    # replaced.
    bar_staged=$STATE_DIR/.config.yml.staged
    if [ -n "$battery" ]; then
        sed "s/@BATTERY@/$battery/" "$bar_source" >"$bar_staged"
    else
        awk '
            /# battery-start/ { skip = 1 }
            !skip { print }
            /# battery-end/ { skip = 0 }
        ' "$bar_source" >"$bar_staged"
    fi
    chmod 644 "$bar_staged"
    backup_if_needed "$bar_target" "$bar_staged"
    mv -f "$bar_staged" "$bar_target"
    rm -f "$bar_staged"
    remember "$bar_target"
    log "bar shows battery ${battery:-not present on this machine}"
fi

# --- wallpaper ------------------------------------------------------------

log "installing wallpaper"
if [ ! -f "$SCRIPT_DIR/assets/wallpaper.png" ]; then
    die "assets/wallpaper.png is missing; regenerate it with: python3 assets/generate-wallpaper.py"
fi
if [ "$DRY_RUN" = no ]; then
    mkdir -p "$STATE_DIR"
    cp -f "$SCRIPT_DIR/assets/wallpaper.png" "$STATE_DIR/wallpaper.png"
    chmod 644 "$STATE_DIR/wallpaper.png"
    remember "$STATE_DIR/wallpaper.png"
fi

# --- session entry point --------------------------------------------------

# The login screen runs the session by absolute path, and the helpers are
# called by name, so both places must be real paths rather than $PATH luck.
log "installing the session entry point"
if [ "$DRY_RUN" = no ]; then
    sudo install -m 755 "$SCRIPT_DIR/bin/novex-session" "$SYSTEM_BIN/novex-session" \
        || die "could not install $SYSTEM_BIN/novex-session"
fi

# --- login screen ---------------------------------------------------------

log "registering the session with the login screen"
SESSION_FILE=$SESSION_DIR/novex.desktop
session_installed=no
if [ "$DRY_RUN" = no ]; then
    if sudo mkdir -p "$SESSION_DIR" &&
        sudo install -m 644 "$SCRIPT_DIR/config/wayland-sessions/novex.desktop" "$SESSION_FILE"; then
        session_installed=yes
    else
        warn "could not write $SESSION_FILE"
    fi
else
    printf '    would install: %s\n' "$SESSION_FILE"
fi

if [ "$session_installed" = no ] && [ "$DRY_RUN" = no ]; then
    fallback=$DATA_DIR/wayland-sessions
    mkdir -p "$fallback"
    install -m 644 "$SCRIPT_DIR/config/wayland-sessions/novex.desktop" \
        "$fallback/novex.desktop"
    remember "$fallback/novex.desktop"
    warn "installed the session file to $fallback instead"
    warn "fix it with: sudo install -D -m644 $fallback/novex.desktop $SESSION_FILE"
fi

# Tell lightdm to start Novex unless the person logging in picks something
# else. Without this it preselects the "Default Xsession" it ships, which is an
# empty X session: no bar, no wallpaper, nothing.
lightdm_conf_installed=no
if command -v lightdm >/dev/null 2>&1; then
    if [ "$DRY_RUN" = yes ]; then
        printf '    would install: %s (user-session=novex)\n' "$LIGHTDM_CONF"
    else
        staged_conf=$STATE_DIR/.50-novex.conf
        {
            printf '[Seat:*]\n'
            printf 'user-session=novex\n'
        } >"$staged_conf"
        if sudo install -D -m 644 "$staged_conf" "$LIGHTDM_CONF"; then
            lightdm_conf_installed=yes
        else
            warn "could not write $LIGHTDM_CONF; lightdm will not default to Novex"
        fi
        rm -f "$staged_conf"
    fi
fi

# Record the files that live outside the home directory, so the uninstaller
# knows to remove them.
if [ "$DRY_RUN" = no ]; then
    : >"$STATE_DIR/system-files.tsv"
    printf '%s\n' "$SYSTEM_BIN/novex-session" >>"$STATE_DIR/system-files.tsv"
    if [ "$session_installed" = yes ]; then
        printf '%s\n' "$SESSION_FILE" >>"$STATE_DIR/system-files.tsv"
    fi
    if [ "$lightdm_conf_installed" = yes ]; then
        printf '%s\n' "$LIGHTDM_CONF" >>"$STATE_DIR/system-files.tsv"
    fi
fi

if [ "$DRY_RUN" = no ] && command -v systemctl >/dev/null 2>&1; then
    if [ "$DM_BEFORE" = no ] && command -v lightdm >/dev/null 2>&1; then
        log "making lightdm the login screen"
        sudo systemctl enable lightdm >/dev/null 2>&1 ||
            warn "could not enable lightdm; enable it with: sudo systemctl enable lightdm"
        # Boot to the graphical login rather than a text console.
        sudo systemctl set-default graphical.target >/dev/null 2>&1 ||
            warn "could not set graphical.target as the default"
    else
        log "keeping your existing login screen; Novex is added to its list"
    fi

    # Bluetooth: present on most laptops, harmless where it is not.
    if command -v bluetoothctl >/dev/null 2>&1; then
        sudo systemctl enable --now bluetooth >/dev/null 2>&1 ||
            warn "could not start bluetooth; start it with: sudo systemctl enable --now bluetooth"
    fi

    # Audio: enable the user services so sound works at the first login.
    systemctl --user enable pipewire.socket pipewire.service wireplumber.service \
        >/dev/null 2>&1 || warn "could not enable the audio services; sound may need a re-login"
fi

# --- hardware report ------------------------------------------------------

if [ "$DRY_RUN" = no ]; then
    echo
    echo "Hardware"
    if command -v nmcli >/dev/null 2>&1; then
        if nmcli -t device status 2>/dev/null | grep -q '^.*:wifi:'; then
            echo "  [ ok ] Wi-Fi adapter present"
        else
            echo "  [warn] no Wi-Fi adapter seen; if this laptop has one, it may need firmware:"
            echo "         sudo apt install firmware-iwlwifi   (Intel) or firmware-<vendor>"
        fi
    fi
    if command -v rfkill >/dev/null 2>&1; then
        blocked=$(rfkill list 2>/dev/null | grep -c 'blocked: yes') || blocked=0
        if [ "$blocked" -gt 0 ]; then
            echo "  [warn] $blocked radio(s) blocked: sudo rfkill unblock all"
        else
            echo "  [ ok ] wireless radios not blocked"
        fi
    fi
    if ! command -v nmcli >/dev/null 2>&1 && ! command -v rfkill >/dev/null 2>&1; then
        echo "  [warn] no wireless tools found; run novex-doctor after logging in"
    fi
fi

# --- undo -----------------------------------------------------------------

log "leaving the uninstaller behind"
if [ "$DRY_RUN" = no ]; then
    install -m 755 "$SCRIPT_DIR/uninstall.sh" "$STATE_DIR/uninstall.sh"
    remember "$STATE_DIR/uninstall.sh"
fi

# --- verify ---------------------------------------------------------------

verification=skipped
if [ "$VERIFY" = yes ] && [ "$DRY_RUN" = no ] && [ -x "$BIN_DIR/novex-doctor" ]; then
    log "checking the installation"
    if "$BIN_DIR/novex-doctor" </dev/null; then
        verification=passed
    else
        verification=failed
    fi
fi

if [ "$DRY_RUN" = yes ]; then
    printf '\nDry run finished. Nothing was changed.\n'
    exit 0
fi

cat <<EOF

Novex is installed. There is nothing left to do but restart and log in.

  1. Restart:   sudo reboot
  2. At the login screen, choose "Novex" in the session menu, then log in.

Keyboard
  Super+D          launcher
  Super+V          clipboard history
  Super+X          session menu (lock, log out, suspend, reboot, shut down)
  Super+L          lock
  Super+1..4       desktops        Alt+Tab   switch windows
  volume/brightness keys work, as does the wireless key

Installed under
  $CONFIG_DIR/{labwc,yambar,tofi,dunst,gtklock,gtk-3.0}
  $BIN_DIR/novex-*
  $SYSTEM_BIN/novex-session
  $SESSION_FILE

Self check:        $verification
Undo everything:   $STATE_DIR/uninstall.sh
EOF

# The install itself finished; only the self check disagreed. Say so after the
# summary above, so the undo path is always printed, and exit non-zero so a
# scripted install still notices.
if [ "$verification" = failed ]; then
    cat <<EOF

The check above reported [fail] lines. Novex is installed and will start, but
something it expects is missing - usually a package, or a graphics driver.
Run $BIN_DIR/novex-doctor once more after fixing the cause;
docs/TROUBLESHOOTING.md covers the rest.
EOF
    exit 1
fi
