#!/usr/bin/env bash
# Validation for the Novex repository. Safe to run on a development machine.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
failures=0

pass() {
    printf 'PASS  %s\n' "$1"
}

fail() {
    printf 'FAIL  %s\n' "$1" >&2
    failures=$((failures + 1))
}

skip() {
    printf 'SKIP  %s\n' "$1"
}

# Shell syntax.
mapfile -t shell_files < <(
    find "$ROOT" -type f \
        \( -name '*.sh' -o -path "${ROOT}/bin/*" \) \
        -not -path '*/.git/*' | sort
)

syntax_ok=1
for file in "${shell_files[@]}"; do
    if ! bash -n "$file"; then
        fail "bash syntax: ${file#"$ROOT"/}"
        syntax_ok=0
    fi
done
if ((syntax_ok)); then
    pass "bash syntax (${#shell_files[@]} files)"
fi

# ShellCheck when available.
if command -v shellcheck >/dev/null 2>&1; then
    if shellcheck -x -S warning "${shell_files[@]}"; then
        pass "shellcheck"
    else
        fail "shellcheck"
    fi
else
    skip "shellcheck (not installed)"
fi

# Waybar uses JSONC, so strip comments and trailing commas before parsing.
if python3 - "$ROOT/config/waybar/config.jsonc" <<'PY'
import json
import re
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    text = handle.read()
text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
text = re.sub(r"^\s*//.*$", "", text, flags=re.M)
text = re.sub(r",\s*([}\]])", r"\1", text)
json.loads(text)
PY
then
    pass "waybar configuration is valid JSONC"
else
    fail "waybar configuration is valid JSONC"
fi

# Package list sanity.
# shellcheck source=../lib/packages.sh
# shellcheck disable=SC1091
source "$ROOT/lib/packages.sh"
duplicates=$(printf '%s\n' "${NOVEX_BASE_PACKAGES[@]}" "${NOVEX_PRINTING_PACKAGES[@]}" | sort | uniq -d)
if [[ -z "$duplicates" ]]; then
    pass "package list has no duplicates (${#NOVEX_BASE_PACKAGES[@]} base packages)"
else
    fail "duplicate packages: ${duplicates}"
fi

# Required files.
required_files=(
    install.sh
    uninstall.sh
    config/sway/config
    config/waybar/config.jsonc
    config/waybar/style.css
    config/fuzzel/fuzzel.ini
    config/mako/config
    config/foot/foot.ini
    config/swaylock/config
    config/xdg-desktop-portal/portals.conf
    config/session/novex.desktop
    config/novex/keybindings.txt
    assets/novex.svg
    bin/novex-session
    bin/novex-start
    bin/novex-power
)
missing=0
for file in "${required_files[@]}"; do
    if [[ ! -f "$ROOT/$file" ]]; then
        fail "missing required file: $file"
        missing=1
    fi
done
if (( ! missing )); then
    pass "required files are present"
fi

# Installer entry points.
if bash "$ROOT/install.sh" --help >/dev/null && bash "$ROOT/uninstall.sh" --help >/dev/null; then
    pass "installer and uninstaller entry points"
else
    fail "installer and uninstaller entry points"
fi

# Every helper referenced by the desktop configuration must exist.
referenced_helpers=$(grep -hoE 'novex-[a-z-]+' \
    "$ROOT/config/sway/config" \
    "$ROOT/config/waybar/config.jsonc" | sort -u)
helpers_ok=1
while IFS= read -r helper; do
    [[ -n "$helper" ]] || continue
    if [[ ! -x "$ROOT/bin/$helper" ]]; then
        fail "referenced helper is missing or not executable: bin/$helper"
        helpers_ok=0
    fi
done <<<"$referenced_helpers"
if ((helpers_ok)); then
    pass "referenced helper commands"
fi

# No hardcoded user home directories.
if grep -RInE --exclude-dir=.git --exclude='*.md' '/home/[A-Za-z0-9._-]' "$ROOT"; then
    fail "hardcoded /home/ path found"
else
    pass "no hardcoded home directories"
fi

# Validate Sway configuration when Sway is installed.
if command -v sway >/dev/null 2>&1; then
    tmp_home=$(mktemp -d)
    mkdir -p "$tmp_home/.config/sway/config.d"
    cp "$ROOT/config/sway/config" "$tmp_home/.config/sway/config"
    : >"$tmp_home/.config/sway/local.conf"
    if HOME="$tmp_home" sway --validate --config "$tmp_home/.config/sway/config" >/dev/null 2>&1; then
        pass "sway configuration"
    else
        fail "sway configuration"
    fi
    rm -rf -- "$tmp_home"
else
    skip "sway configuration validation (sway not installed)"
fi

# Validate the desktop entry when the tool is available.
if command -v desktop-file-validate >/dev/null 2>&1; then
    if desktop-file-validate "$ROOT/config/session/novex.desktop"; then
        pass "desktop entry"
    else
        fail "desktop entry"
    fi
else
    skip "desktop entry validation (desktop-file-validate not installed)"
fi

if ((failures > 0)); then
    printf '\n%d check(s) failed.\n' "$failures" >&2
    exit 1
fi

printf '\nAll checks passed.\n'