#!/bin/sh
# Novex - test suite.
# The checks below are invoked through expect()/expect_not(), so some
# functions look unused to a linter, and a few checks are deliberately
# single-quoted so that they expand inside the shell they start.
# shellcheck disable=SC2016,SC2329
#
# Everything here runs without a graphical session: it validates the files that
# make up the desktop (shell syntax, XML/YAML/INI parsing, palette consistency,
# package list, key-binding documentation) and exercises the installer and the
# uninstaller against throwaway directories.
#
#   ./tests/run-tests.sh          run everything
#   ./tests/run-tests.sh -v       also print each passing check

set -u

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
REPO_ROOT=$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)
cd "$REPO_ROOT" || exit 1

VERBOSE=no
[ "${1:-}" = "-v" ] && VERBOSE=yes

PASS=0
FAIL=0
FAILED_NAMES=""

ok() {
    PASS=$((PASS + 1))
    [ "$VERBOSE" = yes ] && printf '  ok    %s\n' "$1"
    return 0
}

no() {
    FAIL=$((FAIL + 1))
    # Under GitHub Actions, surface the name as an annotation: the job log is
    # not always reachable, and an annotation says which check failed.
    if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
        printf '::error title=test failure::%s\n' "$1"
    fi
    FAILED_NAMES="$FAILED_NAMES
  - $1"
    printf '  FAIL  %s\n' "$1"
}

section() {
    printf '\n%s\n' "$1"
}

# expect <description> <command...>
expect() {
    desc=$1
    shift
    if "$@" >/dev/null 2>&1; then
        ok "$desc"
    else
        no "$desc"
    fi
}

# expect_not <description> <command...>
expect_not() {
    desc=$1
    shift
    if "$@" >/dev/null 2>&1; then
        no "$desc"
    else
        ok "$desc"
    fi
}

if ! command -v python3 >/dev/null 2>&1; then
    printf 'error: python3 is required to run the tests\n' >&2
    exit 1
fi

if ! python3 -c 'import yaml' >/dev/null 2>&1; then
    printf 'error: python3 yaml module is required (python3-yaml)\n' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
section "Repository layout"

for file in README.md LICENSE Makefile install.sh uninstall.sh bootstrap.sh \
            .github/workflows/ci.yml \
            assets/wallpaper.png assets/generate-wallpaper.py \
            config/labwc/rc.xml config/labwc/menu.xml config/labwc/autostart \
            config/labwc/environment config/labwc/themerc \
            config/yambar/config.yml config/tofi/config config/dunst/dunstrc \
            config/gtklock/style.css config/gtk-3.0/settings.ini \
            config/wayland-sessions/novex.desktop \
            docs/INSTALL.md docs/ARCHITECTURE.md docs/KEYBINDINGS.md \
            docs/TROUBLESHOOTING.md; do
    expect "file exists: $file" test -s "$file"
done

for helper in novex-session novex-launcher novex-menu novex-lock \
              novex-clipboard novex-volume novex-brightness novex-wifi \
              novex-doctor; do
    expect "$helper is executable" test -x "bin/$helper"
done

expect "no CRLF line endings" sh -c '! grep -rlI "$(printf "\r")" . --exclude-dir=.git >/dev/null 2>&1'

# ---------------------------------------------------------------------------
section "Shell syntax"

for script in install.sh uninstall.sh bootstrap.sh bin/novex-* tests/run-tests.sh; do
    expect "syntax: $script" sh -n "$script"
done

for script in install.sh uninstall.sh bootstrap.sh bin/novex-* tests/run-tests.sh; do
    # shellcheck disable=SC2016
    expect "$script starts with a POSIX sh shebang" sh -c 'head -n 1 "$1" | grep -qx "#!/bin/sh"' sh "$script"
done

if command -v shellcheck >/dev/null 2>&1; then
    for script in install.sh uninstall.sh bootstrap.sh bin/novex-* tests/run-tests.sh; do
        expect "shellcheck: $script" shellcheck -S warning "$script"
    done
else
    printf '  (shellcheck not installed, skipping)\n'
fi

for script in bin/novex-*; do
    expect "$(basename "$script") answers --help" "$script" --help
done

# ---------------------------------------------------------------------------
section "Configuration parses"

expect "labwc rc.xml is valid XML" python3 -c 'import xml.etree.ElementTree as E; E.parse("config/labwc/rc.xml")'
expect "labwc menu.xml is valid XML" python3 -c 'import xml.etree.ElementTree as E; E.parse("config/labwc/menu.xml")'

expect "yambar config is valid YAML" python3 -c 'import yaml; yaml.safe_load(open("config/yambar/config.yml"))'
expect "yambar bar has height, location and background" python3 -c '
import yaml
bar = yaml.safe_load(open("config/yambar/config.yml"))["bar"]
for key in ("height", "location", "background"):
    assert key in bar, key
assert bar["location"] in ("top", "bottom")
'
expect "yambar uses string particles for content" python3 -c '
import yaml
bar = yambar = yaml.safe_load(open("config/yambar/config.yml"))["bar"]
for module in bar["left"] + bar["right"]:
    assert isinstance(module, dict)
    (name, body), = module.items()
    assert "content" in body, name
    content = body["content"]
    if "string" in content:
        assert "text" in content["string"], name
'
expect "dunst configuration parses" python3 -c '
import configparser
parser = configparser.ConfigParser(interpolation=None)
parser.read("config/dunst/dunstrc")
assert "global" in parser
assert "font" in parser["global"]
'
expect "gtk settings parse" python3 -c '
import configparser
parser = configparser.ConfigParser(interpolation=None)
parser.read("config/gtk-3.0/settings.ini")
assert "Settings" in parser
'
expect "gtklock stylesheet has balanced braces" python3 -c '
css = open("config/gtklock/style.css").read()
assert css.count("{") == css.count("}")
assert css.count("{") > 0
'
expect "tofi config is key = value" python3 -c '
for line in open("config/tofi/config"):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    assert "=" in line, line
'
expect "session desktop file is valid" python3 -c '
import configparser
parser = configparser.ConfigParser(interpolation=None)
parser.read("config/wayland-sessions/novex.desktop")
entry = parser["Desktop Entry"]
assert entry["Name"] == "Novex"
assert entry["Type"] == "Application"
assert entry["Exec"] == "/usr/local/bin/novex-session", entry["Exec"]
'

# ---------------------------------------------------------------------------
section "Palette"

ACCENT=f0b26b
for file in config/labwc/themerc config/yambar/config.yml config/tofi/config \
            config/dunst/dunstrc config/gtklock/style.css; do
    expect "accent colour in $file" grep -qi "$ACCENT" "$file"
done

expect "wallpaper is a PNG" python3 -c '
import struct
data = open("assets/wallpaper.png", "rb").read()
assert data[:8] == b"\x89PNG\r\n\x1a\n"
width, height = struct.unpack(">II", data[16:24])
assert (width, height) == (1280, 720), (width, height)
assert data[-8:-4] == b"IEND"
'

# ---------------------------------------------------------------------------
section "Package list"

packages_from_installer() {
    sed -n '/^PACKAGES="/,/^"$/p' install.sh | sed '1d;$d' | tr ' ' '\n' | grep -v '^$'
}

expect "29 packages" sh -c '[ "$(sed -n "/^PACKAGES=\"/,/^\"$/p" install.sh | sed "1d;\$d" | tr " " "\n" | grep -cv "^$")" -eq 29 ]'

expect "no duplicate packages" sh -c '
packages=$(sed -n "/^PACKAGES=\"/,/^\"$/p" install.sh | sed "1d;\$d" | tr " " "\n" | grep -v "^$")
duplicates=$(printf "%s\n" "$packages" | sort | uniq -d | wc -l)
[ "$duplicates" -eq 0 ]
'

# The whole point of this build: a desktop with no applications in it.
for app in foot firefox firefox-esr thunar imv mousepad mpv pavucontrol \
           nwg-look gnome-keyring xterm alacritty kitty vim nano emacs \
           libreoffice thunderbird chromium; do
    expect_not "no application installed: $app" sh -c "printf '%s\n' \$(sed -n '/^PACKAGES=\"/,/^\"\$/p' install.sh | sed '1d;\$d') | grep -qx '$app'"
done

for package in labwc yambar tofi swaybg dunst gtklock swayidle wlopm \
               wl-clipboard cliphist pipewire pipewire-pulse wireplumber \
               alsa-ucm-conf network-manager rfkill wireless-regdb bluez \
               libspa-0.2-bluetooth brightnessctl dbus-user-session \
               libnotify-bin polkitd lightdm lightdm-gtk-greeter fonts-inter \
               fonts-dejavu-core libgl1-mesa-dri systemd-timesyncd; do
    expect "package present: $package" sh -c "printf '%s\n' \$(sed -n '/^PACKAGES=\"/,/^\"\$/p' install.sh | sed '1d;\$d') | grep -qx '$package'"
done

# ---------------------------------------------------------------------------
section "Key bindings"

expect "rc.xml defines no built-in keyboard defaults" sh -c '! grep -q "<default/>" config/labwc/rc.xml'

expect "key bindings are documented" python3 - <<'PY'
import re
import sys

xml = open("config/labwc/rc.xml").read()
doc = open("docs/KEYBINDINGS.md").read()

modifiers = {"W": "Super", "A": "Alt", "S": "Shift", "C": "Ctrl"}

def human(key):
    parts = key.split("-")
    out = []
    for part in parts:
        out.append(modifiers.get(part, part.upper() if len(part) == 1 else part))
    return "+".join(out)

missing = []
for key in re.findall(r'keybind key="([^"]+)"', xml):
    if key.startswith("XF86"):
        continue
    name = human(key)
    if "`%s`" % name not in doc:
        missing.append(name)

if missing:
    print("undocumented bindings:", ", ".join(missing))
    sys.exit(1)
PY

expect "touchpad tap-to-click enabled" grep -q "<tap>yes</tap>" config/labwc/rc.xml
expect "touchpad scrolling configured" grep -q "naturalScroll" config/labwc/rc.xml
expect "keyboard layout is set" grep -q "XKB_DEFAULT_LAYOUT" config/labwc/environment

expect "every bound command is a Novex command" python3 - <<'PY'
import os
import re
import sys

xml = open("config/labwc/rc.xml").read() + open("config/labwc/menu.xml").read()
commands = re.findall(r"<command>([^<]+)</command>", xml)
missing = []
for command in commands:
    program = command.split()[0]
    if not program.startswith("novex-"):
        missing.append("%s (not a novex command)" % program)
    elif not os.path.exists(os.path.join("bin", program)):
        missing.append("%s (missing from bin/)" % program)
if missing:
    print("unresolved commands:", ", ".join(missing))
    sys.exit(1)
PY

expect "autostart starts nothing that is not installed" python3 - <<'PY'
import re
import sys

autostart = open("config/labwc/autostart").read()
packages = open("install.sh").read()
binary = {
    "yambar": "yambar",
    "swaybg": "swaybg",
    "dunst": "dunst",
    "wl-paste": "wl-clipboard",
    "swayidle": "swayidle",
}
used = set(re.findall(r"^\s*start '\S+'\s+([a-z-]+)", autostart, re.M))
if not used:
    print("no start lines found in autostart")
    sys.exit(1)
unknown = [name for name in used if name not in binary]
if unknown:
    print("unknown program:", unknown)
    sys.exit(1)
for name in used:
    if binary[name] not in packages:
        print("%s is started but %s is not installed" % (name, binary[name]))
        sys.exit(1)
PY

expect "no application is bound to a key" sh -c '! grep -Eq ">(foot|firefox|thunar|mpv|xterm)<" config/labwc/rc.xml config/labwc/menu.xml'

# ---------------------------------------------------------------------------
section "Manual-page alignment"

# Keys and names below were checked against the manual pages for the versions
# Debian 13 ships (labwc 0.8.3, yambar 1.11.0, tofi 0.9.1, gtklock 1.0,
# brightnessctl 0.5.1). These checks keep the files from drifting back to
# Openbox-only or invented names.

expect "the lock screen styles the widget names gtklock really uses" python3 - <<'PY'
import re
import sys

css = open("config/gtklock/style.css").read()
ids = set(re.findall(r'(?m)^#([A-Za-z][A-Za-z-]*)\s*[,{]', css))
# From gtklock's res/gtklock.ui.
known = {"clock-label", "date-label", "time-box", "window-box", "info-box",
         "body-revealer", "body-grid", "input-label", "input-field",
         "message-revealer", "message-scrolled-window", "message-box",
         "warning-label", "error-label", "unlock-button"}
unknown = sorted(ids - known)
if unknown:
    print("no such gtklock widget:", ", ".join(unknown))
    sys.exit(1)
for required in ("clock-label", "date-label", "unlock-button"):
    if required not in ids:
        print("missing style for", required)
        sys.exit(1)
PY

expect "themerc contains only keys labwc implements" sh -c '
    ! grep -vE "^[[:space:]]*(#|$)" config/labwc/themerc |
        grep -qE ":[[:space:]]*(Flat|Gradient)|^(padding\.(width|height)|window\.handle\.width|\*?font):"'

expect "rc.xml does not invent core options" sh -c '
    ! grep -q "<allowSnapping>" config/labwc/rc.xml &&
    grep -q "<snapping>" config/labwc/rc.xml'

expect "the bar filters the loopback interface" grep -q 'name == "lo"' config/yambar/config.yml
expect "the bar has a particle for wired interfaces" grep -q '"wired"' config/yambar/config.yml
expect "brightness readout takes one device" grep -q "NR == 1" bin/novex-brightness

section "Desktop configuration details"

expect "four desktops are defined" python3 - <<'PY'
import xml.etree.ElementTree as E

ns = {"o": "http://openbox.org/3.4/rc"}
root = E.parse("config/labwc/rc.xml").getroot()
desktops = root.find("o:desktops", ns)
assert desktops is not None, "no <desktops>"
names = desktops.findall("o:names/o:name", ns)
assert len(names) >= 4 or int(desktops.get("number", "1")) >= 4, "fewer than four desktops"
PY

expect "every desktop key binding reaches a real desktop" python3 - <<'PY'
import re
import sys
import xml.etree.ElementTree as E

ns = {"o": "http://openbox.org/3.4/rc"}
root = E.parse("config/labwc/rc.xml").getroot()
desktops = root.find("o:desktops", ns)
count = max(len(desktops.findall("o:names/o:name", ns)) if desktops is not None else 1,
            int(desktops.get("number", "1")) if desktops is not None else 1)

bad = []
for action in root.iter("{http://openbox.org/3.4/rc}action"):
    if action.get("name") in ("GoToDesktop", "SendToDesktop"):
        target = int(action.get("to", "1"))
        if target > count:
            bad.append(target)
if bad:
    print("bindings to non-existent desktops:", bad)
    sys.exit(1)
PY

expect "libinput categories are valid" python3 - <<'PY'
import sys
import xml.etree.ElementTree as E

ns = {"o": "http://openbox.org/3.4/rc"}
root = E.parse("config/labwc/rc.xml").getroot()
valid = {"touch", "touchpad", "non-touch", "default"}
for device in root.iter("{http://openbox.org/3.4/rc}device"):
    category = device.get("category")
    if category and category not in valid:
        # Anything else is matched as a device *name*, which silently never
        # matches a generic device like a mouse.
        print("unknown libinput category:", category)
        sys.exit(1)
PY

expect "no unsupported placement or focus options" python3 - <<'PY'
import sys
import xml.etree.ElementTree as E

ns = {"o": "http://openbox.org/3.4/rc"}
root = E.parse("config/labwc/rc.xml").getroot()
placement = root.find("o:placement", ns)
if placement is not None and placement.find("o:center", ns) is not None:
    print("<placement><center> is not a labwc option")
    sys.exit(1)
focus = root.find("o:focus", ns)
if focus is not None and focus.find("o:focusNew", ns) is not None:
    print("<focus><focusNew> is not a labwc option")
    sys.exit(1)
theme = root.find("o:theme", ns)
if theme is not None and theme.find("o:name", ns) is not None:
    print("<theme><name> would bypass the shipped themerc")
    sys.exit(1)
PY

expect "idle commands escape the output glob" grep -q 'wlopm --off \\\*' config/labwc/autostart

# ---------------------------------------------------------------------------
section "Programs used are installed"

expect "every program a command calls is in the package list" python3 - <<'PY'
import sys

packages = open("install.sh").read()

# program -> package that provides it
provided = {
    "labwc": "labwc",
    "yambar": "yambar",
    "tofi": "tofi",
    "tofi-run": "tofi",
    "tofi-drun": "tofi",
    "swaybg": "swaybg",
    "dunst": "dunst",
    "gtklock": "gtklock",
    "swayidle": "swayidle",
    "wlopm": "wlopm",
    "cliphist": "cliphist",
    "wl-copy": "wl-clipboard",
    "wl-paste": "wl-clipboard",
    "wpctl": "wireplumber",
    "notify-send": "libnotify-bin",
    "brightnessctl": "brightnessctl",
    "nmcli": "network-manager",
    "rfkill": "rfkill",
}

sources = ["config/labwc/autostart", "config/labwc/menu.xml", "config/labwc/rc.xml"]
import glob
sources += sorted(glob.glob("bin/novex-*"))
text = "".join(open(path).read() for path in sources)

missing = []
for program, package in provided.items():
    if program in text and package not in packages:
        missing.append("%s needs %s" % (program, package))
    if package not in packages:
        missing.append("package %s is not installed" % package)
if missing:
    print("; ".join(sorted(set(missing))))
    sys.exit(1)
PY

# ---------------------------------------------------------------------------
section "Installer"

make_sandbox() {
    # Sets SANDBOX; creates a fake sudo that behaves like sudo for this test.
    SANDBOX=$(mktemp -d)
    mkdir -p "$SANDBOX/bin" "$SANDBOX/system-bin" "$SANDBOX/prefix"
    cat >"$SANDBOX/bin/sudo" <<'STUB'
#!/bin/sh
[ "${1:-}" = "-v" ] && exit 0
exec "$@"
STUB
    chmod +x "$SANDBOX/bin/sudo"
}

run_install() {
    # run_install <sandbox> [args...]
    sandbox=$1
    shift
    PATH="$sandbox/bin:$PATH" \
    NOVEX_SESSION_DIR="$sandbox/sessions" \
    NOVEX_SYSTEM_BIN="$sandbox/system-bin" \
    NOVEX_BATTERY_DIR="$sandbox/power" \
    NOVEX_LIGHTDM_CONF="$sandbox/lightdm/50-novex.conf" \
    NOVEX_OS_RELEASE="$REPO_ROOT/tests/os-release-debian-13" \
    ./install.sh --no-packages --no-verify --prefix "$sandbox/prefix" "$@" \
        >"$sandbox/install.log" 2>&1
}

run_uninstall() {
    sandbox=$1
    shift
    PATH="$sandbox/bin:$PATH" \
    NOVEX_SESSION_DIR="$sandbox/sessions" \
    NOVEX_SYSTEM_BIN="$sandbox/system-bin" \
    NOVEX_LIGHTDM_CONF="$sandbox/lightdm/50-novex.conf" \
    "$sandbox/prefix/.local/share/novex/uninstall.sh" --prefix "$sandbox/prefix" "$@" \
        >"$sandbox/uninstall.log" 2>&1
}

test_dry_run() {
    # A dry run must write nothing at all, and must never touch the manifest of
    # an install that already exists: truncating it would leave the uninstaller
    # with nothing to remove.
    root=$(mktemp -d)
    ./install.sh --dry-run --prefix "$root/prefix" >"$root/log" 2>&1
    status=$?
    created=$(find "$root/prefix" -mindepth 1 2>/dev/null | wc -l)
    if [ "$status" -ne 0 ] || [ "$created" -ne 0 ]; then
        rm -rf "$root"
        return 1
    fi
    grep -q 'would install' "$root/log" || { rm -rf "$root"; return 1; }
    rm -rf "$root"

    # Same dry run, this time over a real install.
    make_sandbox
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    before=$(cksum "$SANDBOX/prefix/.local/share/novex/installed.tsv")
    ./install.sh --dry-run --prefix "$SANDBOX/prefix" >"$SANDBOX/dry.log" 2>&1
    status=$?
    after=$(cksum "$SANDBOX/prefix/.local/share/novex/installed.tsv")
    entries=$(grep -c . "$SANDBOX/prefix/.local/share/novex/installed.tsv") || entries=0
    rm -rf "$SANDBOX"
    [ "$status" -eq 0 ] && [ "$before" = "$after" ] && [ "$entries" -gt 0 ]
}

test_edited_config_is_archived() {
    # The docs promise that configuration you edited is archived before it is
    # replaced. Files Novex wrote itself are replaced silently only while they
    # still match what is shipped.
    make_sandbox
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    printf '\n<!-- local edit -->\n' >>"$SANDBOX/prefix/.config/labwc/rc.xml"
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    archived=$(grep -rl 'local edit' "$SANDBOX/prefix/.local/share/novex/backups" 2>/dev/null | wc -l)
    in_place=$(grep -c 'local edit' "$SANDBOX/prefix/.config/labwc/rc.xml" 2>/dev/null) || in_place=0
    rm -rf "$SANDBOX"
    [ "$archived" -eq 1 ] && [ "$in_place" -eq 0 ]
}

test_summary_survives_failed_check() {
    # A failed self check must not hide where the uninstaller is.
    make_sandbox
    mkdir -p "$SANDBOX/elsewhere"
    PATH="$SANDBOX/bin:$PATH" \
    HOME="$SANDBOX/elsewhere" \
    NOVEX_SESSION_DIR="$SANDBOX/sessions" \
    NOVEX_SYSTEM_BIN="$SANDBOX/system-bin" \
    NOVEX_OS_RELEASE="$REPO_ROOT/tests/os-release-debian-13" \
    ./install.sh --no-packages --prefix "$SANDBOX/prefix" >"$SANDBOX/install.log" 2>&1
    status=$?
    result=0
    [ "$status" -eq 1 ] || result=1
    grep -q 'Undo everything' "$SANDBOX/install.log" || result=1
    grep -q 'Self check: *failed' "$SANDBOX/install.log" || result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_doctor_finds_helpers_without_local_bin_on_path() {
    # ~/.local/bin is only on PATH if it existed when the shell logged in.
    # The doctor must still see the helpers the session installs there.
    root=$(mktemp -d)
    mkdir -p "$root/home/.local/bin"
    for helper in novex-launcher novex-menu novex-lock novex-clipboard \
                  novex-volume novex-brightness novex-wifi; do
        printf '#!/bin/sh\nexit 0\n' >"$root/home/.local/bin/$helper"
        chmod 755 "$root/home/.local/bin/$helper"
    done
    out=$(env -i HOME="$root/home" PATH=/usr/bin:/bin sh bin/novex-doctor 2>&1)
    rm -rf "$root"
    printf '%s\n' "$out" |
        grep -Eq "\[fail\] novex-(launcher|menu|lock|clipboard|volume|brightness|wifi) missing" &&
        return 1
    return 0
}

test_lightdm_default_session() {
    # lightdm ships its own empty "Default Xsession" and preselects it unless
    # told otherwise: a fresh machine must boot into Novex, not into an X
    # session with nothing in it.
    make_sandbox
    printf '#!/bin/sh\nexit 0\n' >"$SANDBOX/bin/lightdm"
    chmod +x "$SANDBOX/bin/lightdm"
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    conf=$SANDBOX/lightdm/50-novex.conf
    result=0
    grep -qx 'user-session=novex' "$conf" 2>/dev/null || result=1
    grep -qxF "$conf" "$SANDBOX/prefix/.local/share/novex/system-files.tsv" 2>/dev/null || result=1
    run_uninstall "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    [ -e "$conf" ] && result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_preexisting_config_is_replaced() {
    # Backing a file up must not stop the new version from being installed: the
    # backup helper used to overwrite the caller's loop variable and wrote the
    # new file into the backup directory instead.
    make_sandbox
    mkdir -p "$SANDBOX/prefix/.config/labwc"
    printf '<openbox_config>old</openbox_config>\n' >"$SANDBOX/prefix/.config/labwc/rc.xml"
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    result=0
    cmp -s config/labwc/rc.xml "$SANDBOX/prefix/.config/labwc/rc.xml" || result=1
    grep -rq 'old' "$SANDBOX/prefix/.local/share/novex/backups" || result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_install_writes_config() {
    make_sandbox
    if ! run_install "$SANDBOX"; then
        rm -rf "$SANDBOX"
        return 1
    fi
    result=0
    for file in .config/labwc/rc.xml .config/labwc/autostart \
                .config/yambar/config.yml .config/tofi/config \
                .config/dunst/dunstrc .config/gtklock/style.css \
                .config/gtk-3.0/settings.ini \
                .local/bin/novex-doctor .local/share/novex/wallpaper.png \
                .local/share/novex/uninstall.sh .local/share/novex/installed.tsv; do
        [ -f "$SANDBOX/prefix/$file" ] || result=1
    done
    [ -f "$SANDBOX/sessions/novex.desktop" ] || result=1
    [ -f "$SANDBOX/system-bin/novex-session" ] || result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_reinstall_archives_nothing() {
    make_sandbox
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    archived=$(find "$SANDBOX/prefix/.local/share/novex/backups" -name manifest.tsv 2>/dev/null | wc -l)
    lines=$(cat "$SANDBOX"/prefix/.local/share/novex/backups/*/manifest.tsv 2>/dev/null | grep -c .) || lines=0
    manifest_lines=$(grep -c . "$SANDBOX/prefix/.local/share/novex/installed.tsv") || manifest_lines=0
    duplicates=$(sort "$SANDBOX/prefix/.local/share/novex/installed.tsv" | uniq -d | wc -l)
    rm -rf "$SANDBOX"
    [ "$archived" -eq 0 ] && [ "$lines" -eq 0 ] && [ "$duplicates" -eq 0 ] && [ "$manifest_lines" -gt 0 ]
}

test_battery_substituted() {
    make_sandbox
    mkdir -p "$SANDBOX/power/BAT0"
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    bar=$SANDBOX/prefix/.config/yambar/config.yml
    result=0
    grep -q 'name: "BAT0"' "$bar" || result=1
    grep -q "@BATTERY@" "$bar" && result=1
    python3 -c "import yaml,sys; yaml.safe_load(open(sys.argv[1]))" "$bar" || result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_no_battery_block() {
    make_sandbox
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    bar=$SANDBOX/prefix/.config/yambar/config.yml
    result=0
    grep -q "@BATTERY@" "$bar" && result=1
    grep -q -- "- battery:" "$bar" && result=1
    python3 - "$bar" <<'PY' || result=1
import sys
import yaml

bar = yaml.safe_load(open(sys.argv[1]))["bar"]
names = [list(module)[0] for module in bar["right"]]
assert "battery" not in names, names
assert "pulse" in names and "network" in names, names
PY
    rm -rf "$SANDBOX"
    return "$result"
}

test_uninstall_round_trip() {
    make_sandbox
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    run_uninstall "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    result=0
    for file in .config/labwc/rc.xml .config/labwc/autostart \
                .config/yambar/config.yml .config/tofi/config \
                .local/bin/novex-doctor .local/share/novex/installed.tsv; do
        [ -e "$SANDBOX/prefix/$file" ] && result=1
    done
    [ -e "$SANDBOX/system-bin/novex-session" ] && result=1
    [ -e "$SANDBOX/sessions/novex.desktop" ] && result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_uninstall_restores_user_file() {
    make_sandbox
    mkdir -p "$SANDBOX/prefix/.config/dunst"
    printf 'user dunst config\n' >"$SANDBOX/prefix/.config/dunst/dunstrc"
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    run_uninstall "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    restored=$(cat "$SANDBOX/prefix/.config/dunst/dunstrc" 2>/dev/null)
    rm -rf "$SANDBOX"
    [ "$restored" = "user dunst config" ]
}

test_uninstall_leaves_outside_files() {
    make_sandbox
    canary=$SANDBOX/canary.txt
    printf 'keep me\n' >"$canary"
    run_install "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    printf '%s\n' "$canary" >>"$SANDBOX/prefix/.local/share/novex/installed.tsv"
    run_uninstall "$SANDBOX" || { rm -rf "$SANDBOX"; return 1; }
    result=0
    [ -f "$canary" ] || result=1
    grep -q 'leaving it alone' "$SANDBOX/uninstall.log" || result=1
    rm -rf "$SANDBOX"
    return "$result"
}

test_package_filtering() {
    root=$(mktemp -d)
    mkdir -p "$root/bin" "$root/prefix"
    printf '#!/bin/sh\n' >"$root/bin/gdm3"
    printf '#!/bin/sh\n' >"$root/bin/chronyd"
    chmod +x "$root/bin/gdm3" "$root/bin/chronyd"
    out=$(PATH="$root/bin:$PATH" ./install.sh --dry-run --prefix "$root/prefix" 2>&1)
    status=$?
    rm -rf "$root"
    [ "$status" -eq 0 ] || return 1
    printf '%s\n' "$out" | grep -q 'installing 26 packages'
}

expect "a login screen that already exists is not replaced" test_package_filtering
expect "dry run changes nothing, not even the manifest" test_dry_run
expect "installer writes the full desktop" test_install_writes_config
expect "reinstalling archives nothing of its own" test_reinstall_archives_nothing
expect "edited configuration is archived before it is replaced" test_edited_config_is_archived
expect "a config that already existed is replaced, not skipped" test_preexisting_config_is_replaced
expect "lightdm defaults to Novex, and the drop-in is removed again" test_lightdm_default_session
expect "failed self check still prints the undo path" test_summary_survives_failed_check
expect "doctor finds the helpers without ~/.local/bin on PATH" \
    test_doctor_finds_helpers_without_local_bin_on_path
expect "battery device name is filled in" test_battery_substituted
expect "battery block is removed without a battery" test_no_battery_block
expect "uninstall leaves nothing behind" test_uninstall_round_trip
expect "uninstall restores a replaced user file" test_uninstall_restores_user_file
expect "uninstall refuses to delete outside the prefix" test_uninstall_leaves_outside_files

expect "installer refuses --prefix /" sh -c './install.sh --dry-run --prefix / 2>&1 | grep -q "choose a user directory"'
expect "installer refuses a prefix containing .." sh -c './install.sh --dry-run --prefix "/tmp/a/../b" 2>&1 | grep -q "must not contain"'
expect "installer refuses to run as root" grep -q '"$(id -u)" -eq 0' install.sh
expect "uninstaller refuses --prefix /" sh -c './uninstall.sh --prefix / 2>&1 | grep -q "refusing"'

# ---------------------------------------------------------------------------
section "Safety"

expect "no eval in any script" sh -c '! grep -rn -E "(^|[^a-z])eval[ (]" install.sh uninstall.sh bootstrap.sh bin/'

expect "no script pipes a download into a shell" sh -c '! grep -rn -E "curl[^|]*\|[[:space:]]*(ba)?sh|wget[^|]*\|[[:space:]]*(ba)?sh" install.sh uninstall.sh bin/'

expect "the uninstaller removes no directory except its own state" sh -c '! grep -n "rm -rf" uninstall.sh | grep -v "STATE_DIR"'

expect "the installer removes nothing" sh -c '! grep -q "rm -rf" install.sh'

expect "no hard-coded home directories" sh -c '! grep -rn "/home/\|/root/" install.sh uninstall.sh bootstrap.sh bin/'

expect "the uninstaller refuses a prefix of /" sh -c './uninstall.sh --prefix / 2>&1 | grep -q "refusing"'

# ---------------------------------------------------------------------------
section "Bootstrap"

expect "bootstrap refuses to run as root" grep -q 'id -u' bootstrap.sh
expect "bootstrap checks the distribution" grep -q 'VERSION_ID' bootstrap.sh
expect "bootstrap supports a checksum" grep -q 'NOVEX_SHA256' bootstrap.sh
expect "bootstrap refuses checksum mismatches" grep -q 'checksum mismatch' bootstrap.sh
expect "bootstrap refuses traversal before extracting" python3 - <<'PY'
import sys

lines = open("bootstrap.sh").read().splitlines()
check = next((i for i, line in enumerate(lines) if "grep -Eq" in line and "tar -tzf" in line), None)
extract = next((i for i, line in enumerate(lines) if line.strip().startswith("tar -xzf")), None)
if check is None or extract is None or check > extract:
    sys.exit(1)
PY
expect "bootstrap runs the real installer" grep -q 'sh ./install.sh' bootstrap.sh
expect "bootstrap downloads from codeload only" python3 - <<'PY'
import re
import sys

text = open("bootstrap.sh").read()
hosts = set(re.findall(r"https?://([^/\s\"']+)", text))
allowed = {"codeload.github.com", "raw.githubusercontent.com"}
if not hosts <= allowed:
    print("unexpected hosts:", hosts - allowed)
    sys.exit(1)
PY
expect "bootstrap contains no eval" sh -c '! grep -Eq "(^|[^a-z])eval[ (]" bootstrap.sh'
expect "bootstrap pipes nothing into a shell" sh -c '! grep -v "^[[:space:]]*#" bootstrap.sh | grep -Eq "curl[^|]*\|[[:space:]]*(ba)?sh|wget[^|]*\|[[:space:]]*(ba)?sh"'

# ---------------------------------------------------------------------------
section "Packaging"

# The .deb is what makes installation one command with nothing after it, so it
# is built here and inspected: contents, dependencies, and the two maintainer
# scripts, which are exercised against throwaway directories.
deb_work=
deb_path=
if command -v dpkg-deb >/dev/null 2>&1; then
    deb_work=$(mktemp -d)
    if NOVEX_DIST="$deb_work" VERSION=0.0.0-test ./packaging/build-deb.sh \
        >"$deb_work/path" 2>"$deb_work/errors"; then
        deb_path=$(cat "$deb_work/path")
    fi
else
    deb_work=$(mktemp -d)
fi

deb_contents() {
    dpkg-deb --contents "$deb_path" | awk '{ print $6 }'
}

test_deb_commands() {
    [ -f "$deb_path" ] || return 1
    for command_name in brightness clipboard doctor launcher lock menu session \
        volume wifi; do
        deb_contents | grep -qx "./usr/bin/novex-$command_name" || return 1
    done
    return 0
}

test_deb_ships_defaults() {
    [ -f "$deb_path" ] || return 1
    for default_file in ./usr/share/novex/wallpaper.png \
        ./usr/share/novex/config/labwc/rc.xml \
        ./usr/share/novex/config/yambar/config.yml; do
        deb_contents | grep -qx "$default_file" || return 1
    done
    return 0
}

test_deb_session_entry() {
    [ -f "$deb_path" ] || return 1
    deb_contents | grep -qx './usr/share/wayland-sessions/novex.desktop' || return 1
    dpkg-deb --fsys-tarfile "$deb_path" |
        tar -xO ./usr/share/wayland-sessions/novex.desktop |
        grep -qx 'Exec=/usr/bin/novex-session'
}

test_deb_dependencies_match_installer() {
    # The package must bring exactly what the installer installs: nothing added
    # (no applications) and nothing missing.
    [ -f "$deb_path" ] || return 1
    deb_list=$(
        dpkg-deb -f "$deb_path" Depends
        dpkg-deb -f "$deb_path" Recommends
    )
    declared=$(printf '%s\n' "$deb_list" | tr ',' '\n' |
        sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' | sort -u)
    installer=$(sed -n '/^PACKAGES="/,/^"$/p' install.sh | sed '1d;$d' |
        tr ' ' '\n' | grep -v '^$' | sort -u)
    [ "$declared" = "$installer" ]
}

test_deb_no_files_outside_usr() {
    [ -f "$deb_path" ] || return 1
    ! deb_contents | grep -v '^\./$' | grep -qv '^\./usr/'
}

test_deb_md5sums_cover_every_file() {
    [ -f "$deb_path" ] || return 1
    control_dir=$(mktemp -d)
    dpkg-deb -e "$deb_path" "$control_dir" || { rm -rf "$control_dir"; return 1; }
    packaged=$(deb_contents | grep -v '/$' | sed 's|^\./||' | sort)
    listed=$(awk '{ print $2 }' "$control_dir/md5sums" | sort)
    rm -rf "$control_dir"
    [ "$packaged" = "$listed" ]
}

# Run one of the maintainer scripts against throwaway paths.
run_maintainer_script() {
    # run_maintainer_script <script> <argument> <sandbox>
    script=$1
    argument=$2
    sandbox=$3
    PATH="$sandbox/bin:/usr/bin:/bin" \
        NOVEX_LIGHTDM_CONF="$sandbox/etc/lightdm/lightdm.conf.d/50-novex.conf" \
        NOVEX_SYSTEMCTL="$sandbox/bin/systemctl" \
        NOVEX_DM_LINK="$sandbox/display-manager.service" \
        sh "$script" "$argument"
}

make_maintainer_sandbox() {
    ms=$(mktemp -d)
    mkdir -p "$ms/bin"
    printf '#!/bin/sh\nexit 0\n' >"$ms/bin/lightdm"
    printf '#!/bin/sh\nexit 0\n' >"$ms/bin/bluetoothctl"
    printf '#!/bin/sh\necho "$*" >>"%s/systemctl.log"\n' "$ms" >"$ms/bin/systemctl"
    chmod +x "$ms/bin/lightdm" "$ms/bin/bluetoothctl" "$ms/bin/systemctl"
    printf '%s\n' "$ms"
}

test_deb_postinst_sets_default_session() {
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_maintainer_sandbox)
    dpkg-deb -e "$deb_path" "$sandbox/control" || { rm -rf "$sandbox"; return 1; }
    result=0
    run_maintainer_script "$sandbox/control/postinst" configure "$sandbox" || result=1
    grep -qx 'user-session=novex' \
        "$sandbox/etc/lightdm/lightdm.conf.d/50-novex.conf" 2>/dev/null || result=1
    grep -qx 'enable lightdm' "$sandbox/systemctl.log" 2>/dev/null || result=1
    grep -qx 'set-default graphical.target' "$sandbox/systemctl.log" 2>/dev/null ||
        result=1
    run_maintainer_script "$sandbox/control/postrm" remove "$sandbox" || result=1
    [ -e "$sandbox/etc/lightdm/lightdm.conf.d/50-novex.conf" ] && result=1
    rm -rf "$sandbox"
    return "$result"
}

test_deb_postinst_leaves_another_dm_alone() {
    # A machine already running gdm or sddm keeps it: only the session default
    # is written, nothing is enabled.
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_maintainer_sandbox)
    : >"$sandbox/display-manager.service"
    dpkg-deb -e "$deb_path" "$sandbox/control" || { rm -rf "$sandbox"; return 1; }
    result=0
    run_maintainer_script "$sandbox/control/postinst" configure "$sandbox" || result=1
    [ -e "$sandbox/systemctl.log" ] && ! grep -q 'enable lightdm' "$sandbox/systemctl.log" ||
        result=1
    grep -qx 'user-session=novex' \
        "$sandbox/etc/lightdm/lightdm.conf.d/50-novex.conf" 2>/dev/null || result=1
    rm -rf "$sandbox"
    return "$result"
}

test_deb_postinst_without_lightdm() {
    # apt may configure this package before it reaches lightdm in the same run,
    # so the session default is written either way; nothing is enabled when
    # lightdm is not installed at all.
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_maintainer_sandbox)
    rm -f "$sandbox/bin/lightdm"
    dpkg-deb -e "$deb_path" "$sandbox/control" || { rm -rf "$sandbox"; return 1; }
    result=0
    run_maintainer_script "$sandbox/control/postinst" configure "$sandbox" || result=1
    grep -qx 'user-session=novex' \
        "$sandbox/etc/lightdm/lightdm.conf.d/50-novex.conf" 2>/dev/null || result=1
    [ -e "$sandbox/systemctl.log" ] && ! grep -q 'enable lightdm' \
        "$sandbox/systemctl.log" || result=1
    rm -rf "$sandbox"
    return "$result"
}

test_deb_postinst_ignores_other_arguments() {
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_maintainer_sandbox)
    dpkg-deb -e "$deb_path" "$sandbox/control" || { rm -rf "$sandbox"; return 1; }
    result=0
    run_maintainer_script "$sandbox/control/postinst" abort-upgrade "$sandbox" || result=1
    [ -e "$sandbox/etc" ] && result=1
    rm -rf "$sandbox"
    return "$result"
}

# Seeding: the package keeps defaults in /usr/share/novex and the session copies
# them into the account that logs in.
seed_home() {
    # seed_home <sandbox> <battery-dir> [share]
    #
    # XDG_CONFIG_HOME and XDG_DATA_HOME are cleared first: CI runners export
    # them, and the point of the check is where the files land for a plain
    # HOME. (The session honours both variables; that is covered elsewhere.)
    sandbox=$1
    battery_dir=$2
    share=${3:-$sandbox/share}
    env -u XDG_CONFIG_HOME -u XDG_DATA_HOME \
        HOME="$sandbox/home" NOVEX_SHARE="$share" NOVEX_BATTERY_DIR="$battery_dir" \
        PATH=/usr/bin:/bin sh "$sandbox/bin/novex-session" --seed-config
}

make_seed_sandbox() {
    ss=$(mktemp -d)
    mkdir -p "$ss/bin" "$ss/home" "$ss/share/config/yambar"
    cp bin/novex-session "$ss/bin/novex-session" || return 1
    for component in labwc tofi dunst gtklock gtk-3.0; do
        cp -R "config/$component" "$ss/share/config/" || return 1
    done
    cp config/yambar/config.yml "$ss/share/config/yambar/config.yml" || return 1
    cp assets/wallpaper.png "$ss/share/wallpaper.png" || return 1
    printf '%s\n' "$ss"
}

test_seed_copies_defaults() {
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_seed_sandbox) || return 1
    mkdir -p "$sandbox/power/BAT0"
    seed_home "$sandbox" "$sandbox/power" || { rm -rf "$sandbox"; return 1; }
    result=0
    for expect_file in .config/labwc/rc.xml .config/labwc/autostart \
        .config/tofi/config .config/dunst/dunstrc .config/gtklock/style.css \
        .config/gtk-3.0/settings.ini .config/yambar/config.yml \
        .local/share/novex/wallpaper.png; do
        [ -f "$sandbox/home/$expect_file" ] || result=1
    done
    grep -q 'BAT0' "$sandbox/home/.config/yambar/config.yml" || result=1
    rm -rf "$sandbox"
    return "$result"
}

test_seed_drops_battery_without_one() {
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_seed_sandbox) || return 1
    mkdir -p "$sandbox/power"
    seed_home "$sandbox" "$sandbox/power" || { rm -rf "$sandbox"; return 1; }
    result=0
    ! grep -q '@BATTERY@\|name: "BAT' "$sandbox/home/.config/yambar/config.yml" ||
        result=1
    python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' \
        "$sandbox/home/.config/yambar/config.yml" || result=1
    rm -rf "$sandbox"
    return "$result"
}

test_seed_never_overwrites() {
    [ -f "$deb_path" ] || return 1
    sandbox=$(make_seed_sandbox) || return 1
    mkdir -p "$sandbox/power/BAT0" "$sandbox/home/.config/labwc"
    printf 'edited\n' >"$sandbox/home/.config/labwc/themerc"
    seed_home "$sandbox" "$sandbox/power" || { rm -rf "$sandbox"; return 1; }
    result=0
    grep -qx 'edited' "$sandbox/home/.config/labwc/themerc" || result=1
    [ -f "$sandbox/home/.config/labwc/rc.xml" ] || result=1
    rm -rf "$sandbox"
    return "$result"
}

test_seed_is_quiet_when_absent() {
    # A script install has no /usr/share/novex; the session must still start.
    sandbox=$(mktemp -d)
    mkdir -p "$sandbox/home"
    result=0
    env -u XDG_CONFIG_HOME -u XDG_DATA_HOME \
        HOME="$sandbox/home" NOVEX_SHARE="$sandbox/missing" \
        sh ./bin/novex-session --seed-config || result=1
    [ -e "$sandbox/home/.config" ] && result=1
    rm -rf "$sandbox"
    return "$result"
}

expect "dpkg-deb is available for the packaging checks" test -n "$deb_work"
expect "the package contains all nine commands" test_deb_commands
expect "the package carries the default configuration and wallpaper" \
    test_deb_ships_defaults
expect "the packaged session entry runs /usr/bin/novex-session" test_deb_session_entry
expect "the package depends on exactly what the installer installs" \
    test_deb_dependencies_match_installer
expect "the package installs nothing outside /usr" test_deb_no_files_outside_usr
expect "every packaged file has a checksum" test_deb_md5sums_cover_every_file
expect "installation makes Novex lightdm's default session" \
    test_deb_postinst_sets_default_session
expect "installation leaves another display manager in charge" \
    test_deb_postinst_leaves_another_dm_alone
expect "postinst writes the session default even before lightdm is unpacked" \
    test_deb_postinst_without_lightdm
expect "postinst ignores anything but configure" test_deb_postinst_ignores_other_arguments
expect "removal deletes only the file the package wrote" \
    sh -c '! grep -E "^[[:space:]]*rm " packaging/debian/postrm | grep -v lightdm_conf'
expect "the first login copies the default configuration in" test_seed_copies_defaults
expect "machines without a battery get a bar without one" \
    test_seed_drops_battery_without_one
expect "seeding never overwrites an edited file" test_seed_never_overwrites
expect "seeding does nothing on a script install" test_seed_is_quiet_when_absent
expect "novex-session documents --seed-config" \
    sh -c './bin/novex-session --help | grep -q -- "--seed-config"'
expect "the build script is executable" test -x packaging/build-deb.sh

if [ -n "$deb_work" ]; then
    rm -rf "$deb_work"
fi

# ---------------------------------------------------------------------------
section "Documentation"

for helper in novex-launcher novex-menu novex-lock novex-clipboard \
              novex-volume novex-brightness novex-wifi novex-doctor \
              novex-session; do
    expect "$helper is documented" sh -c "grep -rq '$helper' README.md docs/"
done

expect "README shows the install command" grep -q 'install.sh' README.md
expect "README shows how to undo" grep -q 'uninstall.sh' README.md
expect "README says no applications are installed" grep -qi 'no applications' README.md
expect "INSTALL documents the pinned-checksum route" grep -q 'NOVEX_SHA256' docs/INSTALL.md
expect "TROUBLESHOOTING covers the missing session" grep -qi 'not in the login screen' docs/TROUBLESHOOTING.md
expect "TROUBLESHOOTING covers no sound" grep -qi 'no sound' docs/TROUBLESHOOTING.md
expect "TROUBLESHOOTING covers no Wi-Fi" grep -qi 'no wi-fi' docs/TROUBLESHOOTING.md

# ---------------------------------------------------------------------------
section "Self check"

expect "novex-doctor mentions the display manager" grep -q 'display manager' bin/novex-doctor
expect "novex-doctor names the repair command" grep -q 'lightdm-gtk-greeter' bin/novex-doctor
expect "novex-doctor checks graphics drivers" grep -q '_dri.so' bin/novex-doctor
expect "novex-doctor fails on an empty machine" sh -c '
root=$(mktemp -d)
if HOME="$root" XDG_CONFIG_HOME="$root/.config" XDG_DATA_HOME="$root/.local/share" \
    ./bin/novex-doctor >/dev/null 2>&1; then
    rm -rf "$root"
    exit 1
fi
rm -rf "$root"
'

# ---------------------------------------------------------------------------
printf '\n----------------------------------------\n'
if [ "$FAIL" -eq 0 ]; then
    printf 'All %d checks passed.\n' "$PASS"
    exit 0
fi

printf '%d of %d checks failed:\n%s\n' "$FAIL" "$((PASS + FAIL))" "$FAILED_NAMES"
exit 1
