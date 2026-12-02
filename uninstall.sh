#!/usr/bin/env bash
# Remove Novex configuration and restore files replaced by the installer.
set -Eeuo pipefail

NOVEX_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export NOVEX_ROOT

# shellcheck source=lib/common.sh
source "${NOVEX_ROOT}/lib/common.sh"

NOVEX_PURGE=0

usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [options]

Remove the Novex session, commands, and user configuration. Files that existed
before installation are restored from the most recent Novex backup.

Options:
  -n, --dry-run   Show what would be removed without changing anything
  -y, --yes       Do not ask for confirmation
      --purge     Also delete Novex logs, manifests, and backup directories
  -h, --help      Show this help

Installed Debian packages are intentionally left in place.
EOF
}

while (($#)); do
    case "$1" in
        -n|--dry-run)
            NOVEX_DRY_RUN=1
            ;;
        -y|--yes)
            NOVEX_ASSUME_YES=1
            ;;
        --purge)
            NOVEX_PURGE=1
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
    die "Run this uninstaller as your normal user, not as root."
fi

if ! ((NOVEX_ASSUME_YES)); then
    confirm "Remove Novex and restore backed-up configuration?" n || {
        info "Uninstall cancelled."
        exit 0
    }
fi

if (( ! NOVEX_DRY_RUN )); then
    command -v sudo >/dev/null 2>&1 || die "sudo is required."
    sudo -v || die "Could not obtain sudo privileges."
fi

info "Removing Novex user configuration..."

remove_user_manifest() {
    local entries=()
    local kind=""
    local dest=""
    local backup=""
    local target=""
    local i=0

    [[ -f "$NOVEX_MANIFEST" ]] || return 0
    mapfile -t entries <"$NOVEX_MANIFEST"

    for ((i = ${#entries[@]} - 1; i >= 0; i--)); do
        IFS=$'\t' read -r kind dest backup <<<"${entries[i]}"
        [[ -n "${dest:-}" ]] || continue
        backup=${backup:--}

        case "$kind" in
            link)
                if [[ -L "$dest" ]]; then
                    target=$(readlink -f "$dest" 2>/dev/null || true)
                    if [[ -n "$target" && "$target" == "$NOVEX_ROOT"* ]]; then
                        run rm -f -- "$dest"
                    fi
                fi
                ;;
            file|local)
                if [[ -f "$dest" || -L "$dest" ]]; then
                    run rm -f -- "$dest"
                fi
                ;;
            *)
                continue
                ;;
        esac

        if [[ "$backup" != "-" && -e "$backup" ]]; then
            if [[ ! -e "$dest" && ! -L "$dest" ]]; then
                run mkdir -p -- "$(dirname -- "$dest")"
                run mv -- "$backup" "$dest"
                info "Restored ${dest}"
            else
                warn "${dest} still exists; its backup remains at ${backup}"
            fi
        fi
    done
}

remove_user_manifest

remove_marker_block \
    "${HOME}/.profile" \
    "# >>> novex autostart >>>" \
    "# <<< novex autostart <<<"

run rm -f -- "${HOME}/.cache/novex/welcomed"

info "Removing Novex system files..."

remove_system_manifest() {
    local entries=()
    local kind=""
    local dest=""
    local backup=""
    local target=""
    local i=0
    local network_restored=0

    if ((NOVEX_DRY_RUN)); then
        info "Would remove system files listed in ${NOVEX_SYSTEM_MANIFEST}"
        return 0
    fi

    sudo test -f "$NOVEX_SYSTEM_MANIFEST" || return 0
    mapfile -t entries < <(sudo cat "$NOVEX_SYSTEM_MANIFEST")

    for ((i = ${#entries[@]} - 1; i >= 0; i--)); do
        IFS=$'\t' read -r kind dest backup <<<"${entries[i]}"
        [[ -n "${dest:-}" ]] || continue
        backup=${backup:--}

        case "$kind" in
            link)
                if [[ -L "$dest" ]]; then
                    target=$(sudo readlink -f "$dest" 2>/dev/null || true)
                    if [[ -n "$target" && "$target" == "$NOVEX_ROOT"* ]]; then
                        sudo rm -f -- "$dest"
                    fi
                fi
                ;;
            file)
                if [[ -e "$dest" || -L "$dest" ]]; then
                    sudo rm -f -- "$dest"
                fi
                ;;
            *)
                continue
                ;;
        esac

        if [[ "$backup" != "-" ]] && sudo test -e "$backup"; then
            if ! sudo test -e "$dest" && ! sudo test -L "$dest"; then
                sudo mkdir -p -- "$(dirname -- "$dest")"
                sudo mv -- "$backup" "$dest"
                info "Restored ${dest}"
                [[ "$dest" == "/etc/network/interfaces" ]] && network_restored=1
            else
                warn "${dest} still exists; its backup remains at ${backup}"
            fi
        fi
    done

    if ((network_restored)); then
        warn "Network configuration was restored. Reboot to apply it."
    fi

    sudo rm -rf -- "$NOVEX_SYSTEM_STATE"
}

remove_system_manifest

if ((NOVEX_PURGE)); then
    info "Purging Novex state and backups..."
    run rm -rf -- "$NOVEX_STATE_HOME"
    if ((NOVEX_DRY_RUN)); then
        info "Would remove /var/backups/novex"
    else
        sudo rm -rf -- /var/backups/novex
    fi
fi

success "Novex has been removed. Installed Debian packages were left in place."
if (( ! NOVEX_PURGE )); then
    info "Backups and logs remain in ${NOVEX_STATE_HOME}"
fi
info "If the TTY1 autostart line was the only content you wanted removed, it is gone now."