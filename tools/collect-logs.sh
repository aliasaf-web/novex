#!/bin/sh
# collect-logs.sh - Gather Novex diagnostics for physical-machine verification.
#
# Usage:
#   ./tools/collect-logs.sh               # write novex-logs-<host>-<date>.tar.gz in cwd
#   ./tools/collect-logs.sh /tmp/out.tar.gz
#
# Collects OS/version, Novex install/uninstall logs, backups, and relevant
# hardware/display information useful for verifying Novex on Debian 13.
set -eu

OUT="${1:-}"
HOST="$(hostname 2>/dev/null || echo unknown)"
DATE="$(date +%Y%m%d-%H%M%S)"
BASE="${HOME:-/root}/.local/state/novex"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

run() {
    # run a command, recording its output (or a note if it fails/missing)
    _desc="$1"; shift
    _file="$TMPDIR/$_desc.txt"
    {
        echo "### $_desc"
        echo "### command: $*"
        if "$@" 2>&1; then
            echo "### exit: 0"
        else
            echo "### exit: $?"
        fi
    } > "$_file" 2>&1 || true
}

echo "Collecting Novex diagnostics (host=$HOST, date=$DATE)..."

# --- OS / version -----------------------------------------------------------
run os-release           sh -c 'cat /etc/os-release 2>/dev/null || true'
run debian-version       sh -c 'cat /etc/debian_version 2>/dev/null || true'
run uname                uname -a
run lsb-release          sh -c 'lsb_release -a 2>/dev/null || true'

# --- Novex install state ----------------------------------------------------
run novex-version        sh -c 'grep -R "Novex" "$BASE" 2>/dev/null | head -50 || true'
run install-log          sh -c 'ls -la "$BASE" 2>/dev/null; find "$BASE" -type f 2>/dev/null | sort'
run backups              sh -c 'find "$BASE/backups" -type f 2>/dev/null | sort || true'

# --- Novex runtime config (symlinked from repo) -----------------------------
for d in sway waybar fuzzel foot mako swaylock gtk-3.0 gtk-4.0 xdg-desktop-portal novex; do
    run "config-$d" sh -c "ls -la \"\$HOME/.config/$d\" 2>/dev/null; cat \"\$HOME/.config/$d/*\" 2>/dev/null || true"
done

run sway-local-conf      sh -c 'cat "$HOME/.config/sway/local.conf" 2>/dev/null || true'

# --- Session / autostart ----------------------------------------------------
run novex-desktop        sh -c 'cat /usr/share/wayland-sessions/novex.desktop 2>/dev/null || true'
run bin-novex            sh -c 'ls -la /usr/local/bin/novex-* 2>/dev/null || true'
run profile-autostart    sh -c 'grep -n novex "$HOME/.profile" "$HOME/.bashrc" "$HOME/.bash_profile" 2>/dev/null || true'

# --- Hardware / display -----------------------------------------------------
run sway-outputs         sh -c 'swaymsg -t get_outputs 2>/dev/null || true'
run sway-workspaces      sh -c 'swaymsg -t get_workspaces 2>/dev/null || true'
run lspci                lspci
run lsusb                lsusb
run glxinfo              sh -c 'glxinfo 2>/dev/null || true'
run vulkan-info          sh -c 'vulkaninfo 2>/dev/null | head -40 || true'
run loaded-modules       lsmod
run cpu-info             sh -c 'cat /proc/cpuinfo | head -40'
run mem-info             sh -c 'cat /proc/meminfo'

# --- Package availability ---------------------------------------------------
run dpkg-novex-pkgs      sh -c 'dpkg -l 2>/dev/null | grep -Ei "sway|waybar|fuzzel|mako|foot|swaylock|swayidle|brightnessctl|wpctl|network-manager|nm-applet|udiskie|polkit" || true'

# --- Pack into tarball ------------------------------------------------------
if [ -n "$OUT" ]; then
    TARBALL="$OUT"
else
    TARBALL="novex-logs-${HOST}-${DATE}.tar.gz"
fi

tar -czf "$TARBALL" -C "$TMPDIR" .
echo "Wrote $TARBALL"
echo "Contents:"
tar -tzf "$TARBALL"
