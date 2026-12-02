#!/usr/bin/env bash
# Novex test suite — basic sanity checks.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

pass() { printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
skip() { printf 'SKIP %s\n' "$*"; }

# 1. Bash syntax
for f in install.sh uninstall.sh tests/run-tests.sh; do
  bash -n "$f" || fail "bash syntax $f"
done
pass "bash syntax"

# 2. Required files
for f in \
  README.md install.sh uninstall.sh \
  config/sway/config \
  config/waybar/config.jsonc config/waybar/style.css \
  config/fuzzel/fuzzel.ini \
  config/alacritty/alacritty.toml \
  config/mako/config \
  config/gtk-3.0/settings.ini config/gtk-4.0/settings.ini \
  config/xdg-desktop-portal/portals.conf \
  docs/INSTALL.md docs/KEYBINDINGS.md docs/TROUBLESHOOTING.md; do
  [[ -f "$f" ]] || fail "missing $f"
done
pass "required files"

# 3. Sway config has Super+Q kill
grep -q 'bindsym $mod+q kill' config/sway/config || fail "missing Super+Q kill"
grep -q 'bindsym $mod+Shift+q kill' config/sway/config || fail "missing Super+Shift+Q kill"
grep -q 'bindsym $mod+Return exec $term' config/sway/config || fail "missing Super+Return"
grep -q 'set $term alacritty' config/sway/config || fail "terminal should be alacritty"
pass "sway keybindings (Super+Q present)"

# 4. Waybar bottom position
grep -q '"position": "bottom"' config/waybar/config.jsonc || fail "waybar position bottom"
pass "waybar bottom bar"

# 5. No foot (user wants alacritty, not foot)
if grep -rq 'foot' config/sway/config; then
  fail "foot found in sway config (should be alacritty)"
fi
pass "no foot, alacritty only"

# 6. Executable scripts
[[ -x install.sh ]] || fail "install.sh not executable"
[[ -x uninstall.sh ]] || fail "uninstall.sh not executable"
pass "executable scripts"

# 7. No hardcoded home dirs in configs (except comments)
if grep -rn '/home/' config/ install.sh uninstall.sh; then
  fail "hardcoded /home/ found"
fi
pass "no hardcoded home dirs"

echo "All tests passed."
