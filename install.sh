#!/usr/bin/env bash
# Novex installer for Debian 13.
set -Eeuo pipefail

NOVEX_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export NOVEX_ROOT

# shellcheck source=lib/common.sh
source "${NOVEX_ROOT}/lib/common.sh"
# shellcheck source=lib/packages.sh
source "${NOVEX_ROOT}/lib/packages.sh"

NOVEX_SKIP_OS_CHECK=0
NOVEX_NO_PACKAGES=0
NOVEX_WITH_PRINTING=0
NOVEX_MIGRATE_NETWORK=0
NOVEX_AUTOSTART=1
NOVEX_HOST=""

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Install the Novex desktop on Debian 13.

Options:
  -n, --dry-run          Show what would be done without changing the system
  -y, --yes              Accept package-installation prompts
      --no-packages      Configure Novex without installing Debian packages
      --with-printing    Also install CUPS and the printer configuration tool
      --migrate-network  Replace /etc/network/interfaces with a loopback-only
                         file and let NetworkManager manage all interfaces
      --no-autostart     Do not start Novex automatically on TTY1
      --host NAME        Use hosts/NAME/sway.conf as the machine override
      --skip-os-check    Allow installation on a non-Debian-13 system
      --uninstall        Remove Novex and restore backed-up configuration
  -h, --help             Show this help

The installer is safe to run repeatedly. Existing configuration is backed up
under ~/.local/state/novex/backups before it is replaced.
EOF
}

if [[ "${1:-}" == "--uninstall" ]]; then
    shift
    exec "${NOVEX_ROOT}/uninstall.sh" "$@"
fi

while (($#)); do
    case "$1" in
        -n|--dry-run)
            NOVEX_DRY_RUN=1
            ;;
        -y|--yes)
            NOVEX_ASSUME_YES=1
            ;;
        --no-packages)
            NOVEX_NO_PACKAGES=1
            ;;
        --with-printing)
            NOVEX_WITH_PRINTING=1
            ;;
        --migrate-network)
            NOVEX_MIGRATE_NETWORK=1
            ;;
        --no-autostart)
            NOVEX_AUTOSTART=0
            ;;
        --uninstall)
            shift
            exec "${NOVEX_ROOT}/uninstall.sh" "$@"
            ;;
        --host)
            shift
            [[ $# -gt 0 && -n "${1:-}" ]] || die "--host requires a name"
            NOVEX_HOST=$1
            ;;
        --skip-os-check)
            NOVEX_SKIP_OS_CHECK=1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "Unknown option: $1 (use --help)"
            ;;
    esac
    shift
done

export NOVEX_DRY_RUN NOVEX_ASSUME_YES

if ((EUID == 0)); then
    die "Run this installer as your normal user, not as root. It will use sudo when needed."
fi

if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
fi

if [[ "${ID:-}" != "debian" || "${VERSION_ID:-}" != "13" ]]; then
    if ((NOVEX_SKIP_OS_CHECK)); then
        warn "This system is not Debian 13. Continuing because --skip-os-check was given."
    else
        die "Novex targets Debian 13. Detected: ${PRETTY_NAME:-unknown}. Use --skip-os-check to override."
    fi
fi

command -v sudo >/dev/null 2>&1 || die "sudo is required. Install it and add your user to the sudo group."
if (( ! NOVEX_DRY_RUN )); then
    sudo -v || die "Could not obtain sudo privileges."
fi

NOVEX_HOST=${NOVEX_HOST:-$(hostname -s 2>/dev/null || printf 'unknown')}
NOVEX_HOST=${NOVEX_HOST//[^[:alnum:]._-]/_}

if (( ! NOVEX_DRY_RUN )); then
    mkdir -p -- "$NOVEX_STATE_HOME"
    touch "$NOVEX_MANIFEST"
    exec > >(tee -a "${NOVEX_STATE_HOME}/install-${NOVEX_TIMESTAMP}.log") 2>&1
fi

on_error() {
    local line=$1
    error "Installation failed near line ${line}."
    error "Log: ${NOVEX_STATE_HOME}/install-${NOVEX_TIMESTAMP}.log"
    exit 1
}
trap 'on_error $LINENO' ERR

info "Novex installer"
info "Repository: ${NOVEX_ROOT}"
info "Machine:    ${NOVEX_HOST}"

install_packages() {
    local packages=("${NOVEX_BASE_PACKAGES[@]}")

    if ((NOVEX_WITH_PRINTING)); then
        packages+=("${NOVEX_PRINTING_PACKAGES[@]}")
    fi

    if ((NOVEX_NO_PACKAGES)); then
        info "Skipping package installation (--no-packages)."
        return 0
    fi

    info "Installing ${#packages[@]} packages from the official Debian repositories..."
    sudo_run apt-get update
    sudo_run env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"

    sudo_run systemctl enable --now NetworkManager || warn "Could not enable NetworkManager."
    sudo_run systemctl enable --now bluetooth || warn "Could not enable Bluetooth."

    if ((NOVEX_WITH_PRINTING)); then
        sudo_run systemctl enable --now cups
    fi
}

check_required_commands() {
    local command_name=""
    local -a missing=()

    for command_name in sway swaymsg waybar foot fuzzel swayidle swaylock \
        mako nm-applet blueman-applet udiskie jq; do
        if ! command -v "$command_name" >/dev/null 2>&1; then
            missing+=("$command_name")
        fi
    done

    if ((${#missing[@]} > 0)); then
        warn "Commands not currently available: ${missing[*]}"
        warn "Install the Novex packages before starting the desktop."
    fi
}

install_system_files() {
    local script=""

    info "Installing the Novex session and commands..."

    for script in "${NOVEX_ROOT}"/bin/novex-*; do
        [[ -f "$script" ]] || continue
        system_link "$script" "/usr/local/bin/$(basename "$script")"
    done

    system_install_file \
        "${NOVEX_ROOT}/config/session/novex.desktop" \
        "/usr/share/wayland-sessions/novex.desktop" \
        0644

    system_install_file \
        "${NOVEX_ROOT}/assets/novex.svg" \
        "/usr/local/share/icons/hicolor/scalable/apps/novex.svg" \
        0644
}

sanitize_xkb_value() {
    local value=$1
    value=$(printf '%s' "$value" | tr -cd '[:alnum:]_,:+ -')
    printf '%s' "$value"
}

install_local_sway_config() {
    local dest="${HOME}/.config/sway/local.conf"
    local host_config="${NOVEX_ROOT}/hosts/${NOVEX_HOST}/sway.conf"
    local layout="us"
    local variant=""
    local options=""
    local content=""

    if [[ -e "$dest" || -L "$dest" ]]; then
        info "Keeping existing ${dest}"
        return 0
    fi

    if ((NOVEX_DRY_RUN)); then
        if [[ -f "$host_config" ]]; then
            info "Would install host override ${host_config}"
        else
            info "Would generate ${dest} from /etc/default/keyboard"
        fi
        return 0
    fi

    mkdir -p -- "$(dirname -- "$dest")"

    if [[ -f "$host_config" ]]; then
        install -m 0644 -- "$host_config" "$dest"
        printf 'local\t%s\t-\n' "$dest" >>"$NOVEX_MANIFEST"
        info "Installed machine override for ${NOVEX_HOST}."
        return 0
    fi

    if [[ -r /etc/default/keyboard ]]; then
        # shellcheck disable=SC1091
        source /etc/default/keyboard
        layout=$(sanitize_xkb_value "${XKBLAYOUT:-us}")
        variant=$(sanitize_xkb_value "${XKBVARIANT:-}")
        options=$(sanitize_xkb_value "${XKBOPTIONS:-}")
    fi

    layout=${layout:-us}

    content=$(cat <<EOF
# Generated by Novex on ${NOVEX_TIMESTAMP} for host ${NOVEX_HOST}.
# Edit this file freely; the installer will not overwrite it.
# Machine-specific output and input settings belong here.

input type:keyboard {
    xkb_layout "${layout}"
    xkb_variant "${variant}"
    xkb_options "${options}"
    repeat_delay 300
    repeat_rate 40
}

input type:touchpad {
    tap enabled
    dwt enabled
    natural_scroll disabled
    middle_emulation enabled
}

# Example monitor overrides (uncomment and adjust for this machine):
# output eDP-1 mode 1920x1080@60Hz position 0,0 scale 1
# output HDMI-A-1 mode 2560x1440@60Hz position 1920,0 scale 1
EOF
)

    printf '%s\n' "$content" >"$dest"
    printf 'local\t%s\t-\n' "$dest" >>"$NOVEX_MANIFEST"
    info "Generated ${dest} (keyboard layout: ${layout})."
}

install_user_configs() {
    info "Installing user configuration..."

    link_user_file "${NOVEX_ROOT}/config/sway/config" "${HOME}/.config/sway/config"
    link_user_file "${NOVEX_ROOT}/config/sway/config.d" "${HOME}/.config/sway/config.d"
    link_user_file "${NOVEX_ROOT}/config/waybar/config.jsonc" "${HOME}/.config/waybar/config.jsonc"
    link_user_file "${NOVEX_ROOT}/config/waybar/style.css" "${HOME}/.config/waybar/style.css"
    link_user_file "${NOVEX_ROOT}/config/fuzzel/fuzzel.ini" "${HOME}/.config/fuzzel/fuzzel.ini"
    link_user_file "${NOVEX_ROOT}/config/mako/config" "${HOME}/.config/mako/config"
    link_user_file "${NOVEX_ROOT}/config/foot/foot.ini" "${HOME}/.config/foot/foot.ini"
    link_user_file "${NOVEX_ROOT}/config/swaylock/config" "${HOME}/.config/swaylock/config"
    link_user_file "${NOVEX_ROOT}/config/gtk-3.0/settings.ini" "${HOME}/.config/gtk-3.0/settings.ini"
    link_user_file "${NOVEX_ROOT}/config/gtk-4.0/settings.ini" "${HOME}/.config/gtk-4.0/settings.ini"
    link_user_file "${NOVEX_ROOT}/config/xdg-desktop-portal/portals.conf" "${HOME}/.config/xdg-desktop-portal/portals.conf"
    link_user_file "${NOVEX_ROOT}/config/novex" "${HOME}/.config/novex"

    install_local_sway_config

    if command -v xdg-user-dirs-update >/dev/null 2>&1; then
        run xdg-user-dirs-update
    fi
}

install_gtk_theme() {
    if ! command -v gsettings >/dev/null 2>&1; then
        return 0
    fi

    info "Applying the dark GTK theme..."

    if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
        run gsettings set org.gnome.desktop.interface color-scheme prefer-dark || warn "Could not set the GTK color scheme."
        run gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark || true
        run gsettings set org.gnome.desktop.interface icon-theme Adwaita || true
        run gsettings set org.gnome.desktop.interface font-name 'Noto Sans 10' || true
        run gsettings set org.gnome.desktop.interface cursor-theme Adwaita || true
    elif command -v dbus-run-session >/dev/null 2>&1; then
        run dbus-run-session -- bash -c '
            gsettings set org.gnome.desktop.interface color-scheme prefer-dark &&
            gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark &&
            gsettings set org.gnome.desktop.interface icon-theme Adwaita &&
            gsettings set org.gnome.desktop.interface font-name "Noto Sans 10" &&
            gsettings set org.gnome.desktop.interface cursor-theme Adwaita
        ' || warn "Could not save GTK settings; the provided settings.ini files will still be used."
    fi
}

install_autostart() {
    local profile="${HOME}/.profile"
    local start_marker="# >>> novex autostart >>>"
    local end_marker="# <<< novex autostart <<<"
    local backup=""

    if (( ! NOVEX_AUTOSTART )); then
        info "Skipping TTY1 autostart (--no-autostart)."
        return 0
    fi

    if [[ -f "$profile" ]] && grep -qF "$start_marker" "$profile"; then
        info "TTY1 autostart is already configured."
        return 0
    fi

    if ((NOVEX_DRY_RUN)); then
        info "Would configure Novex to start on TTY1 login."
        return 0
    fi

    if [[ -f "$profile" ]]; then
        backup="${NOVEX_BACKUP_ROOT}/${NOVEX_TIMESTAMP}${profile}"
        mkdir -p -- "$(dirname -- "$backup")"
        cp -a -- "$profile" "$backup"
    fi

    cat >>"$profile" <<'EOF'

# >>> novex autostart >>>
# Start Novex when logging in on TTY1. Other TTYs stay available for recovery.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty 2>/dev/null)" = "/dev/tty1" ] && command -v novex-session >/dev/null 2>&1; then
    exec novex-session
fi
# <<< novex autostart <<<
EOF

    info "Novex will start automatically when you log in on TTY1."
}

network_has_non_loopback_config() {
    if [[ -d /etc/network/interfaces.d ]] && \
        grep -RqsEv '^[[:space:]]*(#|$)' /etc/network/interfaces.d; then
        return 0
    fi

    [[ -r /etc/network/interfaces ]] || return 1

    awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*$/ { next }
        /^[[:space:]]*(auto|allow-hotplug)[[:space:]]+lo([[:space:]]|$)/ { next }
        /^[[:space:]]*iface[[:space:]]+lo[[:space:]]/ { next }
        /^[[:space:]]*source[[:space:]]/ { next }
        { found = 1 }
        END { exit(found ? 0 : 1) }
    ' /etc/network/interfaces
}

migrate_network() {
    local tmp=""

    info "Migrating network interfaces to NetworkManager..."
    warn "Network connections may drop briefly while NetworkManager restarts."

    tmp=$(mktemp)
    cat >"$tmp" <<'EOF'
# Generated by Novex. The original file is in the Novex backup directory.
auto lo
iface lo inet loopback
EOF
    system_install_file "$tmp" /etc/network/interfaces 0644
    rm -f -- "$tmp"

    tmp=$(mktemp)
    cat >"$tmp" <<'EOF'
# Generated by Novex. NetworkManager manages all non-loopback interfaces.
[ifupdown]
managed=true
EOF
    system_install_file "$tmp" /etc/NetworkManager/conf.d/10-novex.conf 0644
    rm -f -- "$tmp"

    sudo_run systemctl enable NetworkManager
    sudo_run systemctl restart NetworkManager || warn "NetworkManager could not be restarted. Reboot to apply the network configuration."
}

maybe_migrate_network() {
    if ((NOVEX_MIGRATE_NETWORK)); then
        migrate_network
        return 0
    fi

    if ((NOVEX_ASSUME_YES)) || [[ ! -t 0 ]]; then
        return 0
    fi

    if network_has_non_loopback_config; then
        if confirm "Let NetworkManager manage your network interfaces? (recommended for Wi-Fi)" n; then
            migrate_network
        else
            info "Keeping the existing network configuration."
            info "You can migrate later with: ./install.sh --migrate-network"
        fi
    fi
}

install_packages
check_required_commands
install_system_files
install_user_configs
install_gtk_theme
install_autostart
maybe_migrate_network

success "Novex installation is complete."
cat <<EOF

Next steps:
  1. Reboot, or log out of your current session.
  2. Log in on TTY1. Novex starts automatically.
     If you use a display manager, select the "Novex" session instead.
  3. Use Super+Space for applications, Super+/ for shortcuts,
     and Super+Esc for power options.

Configuration: ~/.config/sway/local.conf (machine-specific settings)
Backups:       ${NOVEX_BACKUP_ROOT}
Uninstall:     ${NOVEX_ROOT}/uninstall.sh

If Wi-Fi is not managed yet, run:
  cd ${NOVEX_ROOT} && ./install.sh --migrate-network
EOF