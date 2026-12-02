#!/usr/bin/env bash
# Shared helpers for the Novex installer and uninstaller.

if [[ -n "${NOVEX_COMMON_SH_LOADED:-}" ]]; then
    return 0
fi
NOVEX_COMMON_SH_LOADED=1

NOVEX_ROOT="${NOVEX_ROOT:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}"
NOVEX_TIMESTAMP="${NOVEX_TIMESTAMP:-$(date +%Y%m%d-%H%M%S)}"
NOVEX_STATE_HOME="${XDG_STATE_HOME:-${HOME}/.local/state}/novex"
NOVEX_BACKUP_ROOT="${NOVEX_STATE_HOME}/backups"
NOVEX_MANIFEST="${NOVEX_STATE_HOME}/manifest"
NOVEX_SYSTEM_STATE="/var/lib/novex"
NOVEX_SYSTEM_MANIFEST="${NOVEX_SYSTEM_STATE}/manifest"
NOVEX_DRY_RUN="${NOVEX_DRY_RUN:-0}"
NOVEX_ASSUME_YES="${NOVEX_ASSUME_YES:-0}"

if [[ -t 1 ]]; then
    NOVEX_C_BLUE=$'\033[1;34m'
    NOVEX_C_GREEN=$'\033[1;32m'
    NOVEX_C_YELLOW=$'\033[1;33m'
    NOVEX_C_RED=$'\033[1;31m'
    NOVEX_C_RESET=$'\033[0m'
else
    NOVEX_C_BLUE=""
    NOVEX_C_GREEN=""
    NOVEX_C_YELLOW=""
    NOVEX_C_RED=""
    NOVEX_C_RESET=""
fi

info() {
    printf '%s\n' "${NOVEX_C_BLUE}::${NOVEX_C_RESET} $*"
}

success() {
    printf '%s\n' "${NOVEX_C_GREEN}::${NOVEX_C_RESET} $*"
}

warn() {
    printf '%s\n' "${NOVEX_C_YELLOW}Warning:${NOVEX_C_RESET} $*" >&2
}

error() {
    printf '%s\n' "${NOVEX_C_RED}Error:${NOVEX_C_RESET} $*" >&2
}

die() {
    error "$*"
    exit 1
}

run() {
    if ((NOVEX_DRY_RUN)); then
        printf 'DRY-RUN:'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi
    "$@"
}

sudo_run() {
    if ((NOVEX_DRY_RUN)); then
        printf 'DRY-RUN: sudo'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi
    sudo "$@"
}

confirm() {
    local prompt=$1
    local default=${2:-n}
    local reply=""

    if ((NOVEX_ASSUME_YES)); then
        return 0
    fi

    if [[ ! -t 0 ]]; then
        [[ "$default" == "y" ]]
        return
    fi

    if [[ "$default" == "y" ]]; then
        read -r -p "${prompt} [Y/n] " reply || reply=""
    else
        read -r -p "${prompt} [y/N] " reply || reply=""
    fi

    reply=${reply:-$default}
    [[ "$reply" == "y" || "$reply" == "Y" ]]
}

# Move an existing destination out of the way and print its backup path.
# Prints "-" when there was nothing to back up.
backup_destination() {
    local dest=$1
    local backup_root=$2
    local target=""
    local backup=""

    if [[ -L "$dest" ]]; then
        target=$(readlink -f "$dest" 2>/dev/null || true)
        if [[ -n "$target" && "$target" == "$NOVEX_ROOT"* ]]; then
            rm -f -- "$dest"
            printf '%s\n' "-"
            return 0
        fi
    fi

    if [[ -e "$dest" || -L "$dest" ]]; then
        backup="${backup_root}/${NOVEX_TIMESTAMP}${dest}"
        mkdir -p -- "$(dirname -- "$backup")"
        mv -- "$dest" "$backup"
        printf '%s\n' "$backup"
    else
        printf '%s\n' "-"
    fi
}

link_user_file() {
    local src=$1
    local dest=$2
    local backup="-"

    if [[ -L "$dest" && "$(readlink -f "$dest" 2>/dev/null || true)" == "$src" ]]; then
        return 0
    fi

    if ((NOVEX_DRY_RUN)); then
        info "Would link ${dest} -> ${src}"
        return 0
    fi

    backup=$(backup_destination "$dest" "$NOVEX_BACKUP_ROOT")
    mkdir -p -- "$(dirname -- "$dest")"
    ln -s -- "$src" "$dest"
    printf 'link\t%s\t%s\n' "$dest" "$backup" >>"$NOVEX_MANIFEST"
}

system_link() {
    local src=$1
    local dest=$2
    local backup="-"
    local target=""

    if ((NOVEX_DRY_RUN)); then
        info "Would link ${dest} -> ${src}"
        return 0
    fi

    sudo mkdir -p -- "$NOVEX_SYSTEM_STATE"
    sudo touch "$NOVEX_SYSTEM_MANIFEST"

    if [[ -L "$dest" ]]; then
        target=$(readlink -f "$dest" 2>/dev/null || true)
        if [[ "$target" == "$src" ]]; then
            return 0
        fi
        if [[ -n "$target" && "$target" == "$NOVEX_ROOT"* ]]; then
            sudo rm -f -- "$dest"
        else
            backup="/var/backups/novex/${NOVEX_TIMESTAMP}${dest}"
            sudo mkdir -p -- "$(dirname -- "$backup")"
            sudo mv -- "$dest" "$backup"
        fi
    elif [[ -e "$dest" ]]; then
        backup="/var/backups/novex/${NOVEX_TIMESTAMP}${dest}"
        sudo mkdir -p -- "$(dirname -- "$backup")"
        sudo mv -- "$dest" "$backup"
    fi

    sudo mkdir -p -- "$(dirname -- "$dest")"
    sudo ln -s -- "$src" "$dest"
    printf 'link\t%s\t%s\n' "$dest" "$backup" | sudo tee -a "$NOVEX_SYSTEM_MANIFEST" >/dev/null
}

system_install_file() {
    local src=$1
    local dest=$2
    local mode=${3:-0644}
    local backup="-"
    local target=""

    if ((NOVEX_DRY_RUN)); then
        info "Would install ${dest}"
        return 0
    fi

    sudo mkdir -p -- "$NOVEX_SYSTEM_STATE"
    sudo touch "$NOVEX_SYSTEM_MANIFEST"

    if [[ -L "$dest" ]]; then
        target=$(readlink -f "$dest" 2>/dev/null || true)
        if [[ -n "$target" && "$target" == "$NOVEX_ROOT"* ]]; then
            sudo rm -f -- "$dest"
        else
            backup="/var/backups/novex/${NOVEX_TIMESTAMP}${dest}"
            sudo mkdir -p -- "$(dirname -- "$backup")"
            sudo mv -- "$dest" "$backup"
        fi
    elif [[ -e "$dest" ]]; then
        if [[ -f "$dest" ]] && cmp -s -- "$src" "$dest"; then
            return 0
        fi
        backup="/var/backups/novex/${NOVEX_TIMESTAMP}${dest}"
        sudo mkdir -p -- "$(dirname -- "$backup")"
        sudo mv -- "$dest" "$backup"
    fi

    sudo install -D -m "$mode" -- "$src" "$dest"
    printf 'file\t%s\t%s\n' "$dest" "$backup" | sudo tee -a "$NOVEX_SYSTEM_MANIFEST" >/dev/null
}

# Remove a marker-delimited block from a file while preserving its permissions.
remove_marker_block() {
    local file=$1
    local start_marker=$2
    local end_marker=$3
    local tmp=""

    [[ -f "$file" ]] || return 0
    grep -qF "$start_marker" "$file" || return 0

    if ((NOVEX_DRY_RUN)); then
        info "Would remove the Novex block from ${file}"
        return 0
    fi

    tmp=$(mktemp "${file}.novex.XXXXXX")
    awk -v start="$start_marker" -v end="$end_marker" '
        $0 == start { skipping = 1; next }
        $0 == end   { skipping = 0; next }
        !skipping   { print }
    ' "$file" >"$tmp"
    cat "$tmp" >"$file"
    rm -f -- "$tmp"
}