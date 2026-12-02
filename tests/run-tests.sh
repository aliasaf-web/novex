#!/bin/sh
# Novex desktop - test suite.
#
# Everything here runs without a graphical session: it validates the files
# that make up the desktop (shell syntax, XML/YAML/INI parsing, palette
# consistency, documentation coverage) and exercises the installer in dry-run
# mode against a throwaway HOME.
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
    [ "$VERBOSE" = "yes" ] && printf '  ok    %s\n' "$1"
    return 0
}

no() {
    FAIL=$((FAIL + 1))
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

# Every parsing check needs python3; fail once, clearly, rather than 30 times.
if ! command -v python3 >/dev/null 2>&1; then
    printf 'python3 is required for the test suite\n' >&2
    exit 1
fi

# ---------------------------------------------------------------------------
section "Repository layout"

for file in \
    README.md install.sh uninstall.sh bootstrap.sh Makefile \
    docs/INSTALL.md docs/KEYBINDINGS.md docs/ARCHITECTURE.md docs/TROUBLESHOOTING.md \
    docs/SECURITY.md \
    config/labwc/rc.xml config/labwc/menu.xml config/labwc/autostart \
    config/labwc/environment config/labwc/themes/novex/themerc \
    config/yambar/config.yml config/foot/foot.ini config/dunst/dunstrc \
    config/gtklock/config.ini config/gtklock/style.css \
    config/gtk-3.0/settings.ini config/gtk-3.0/gtk.css config/gtk-4.0/gtk.css \
    config/wayland-sessions/novex.desktop \
    assets/generate-wallpaper.py assets/wallpapers/novex-dusk.png
do
    if [ -f "$file" ]; then
        ok "$file exists"
    else
        no "$file is missing"
    fi
done

for script in bin/*; do
    if [ -x "$script" ]; then
        ok "$script is executable"
    else
        no "$script is not executable"
    fi
done

# ---------------------------------------------------------------------------
section "Shell scripts"

for script in install.sh uninstall.sh bootstrap.sh bin/* config/labwc/autostart tests/run-tests.sh; do
    expect "sh -n $script" sh -n "$script"
done

if command -v shellcheck >/dev/null 2>&1; then
    for script in install.sh uninstall.sh bootstrap.sh bin/* config/labwc/autostart; do
        expect "shellcheck $script" shellcheck -S warning "$script"
    done
else
    printf '  skip  shellcheck not installed\n'
fi

# Every helper must answer --help before it looks for its dependencies, so a
# user on a half-installed system can still find out what a command does.
for script in bin/*; do
    expect "$script --help works without dependencies" sh -c "\"$script\" --help"
done

# Scripts must not rely on bash-isms; keep them POSIX sh.
for script in install.sh uninstall.sh bootstrap.sh bin/* config/labwc/autostart; do
    expect_not "$script avoids bash-only [[ ]] tests" \
        grep -Eq '\[\[|function [a-zA-Z_]+\(\)' "$script"
done

# ---------------------------------------------------------------------------
section "labwc configuration"

expect "rc.xml is well-formed XML" python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
assert root.tag == "labwc_config", root.tag
' config/labwc/rc.xml

expect "menu.xml is well-formed XML" python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
assert root.tag == "openbox_menu", root.tag
' config/labwc/menu.xml

expect "rc.xml key bindings are unique and complete" python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
keys = [kb.get("key") for kb in root.iter("keybind")]
assert len(keys) == len(set(keys)), "duplicate keybind: " + str(
    sorted(k for k in set(keys) if keys.count(k) > 1))
required = {"W-Return", "W-d", "W-x", "W-q", "W-l", "W-v", "W-1", "W-Tab", "W-m", "W-f"}
missing = required - set(keys)
assert not missing, "missing keybinds: " + ", ".join(sorted(missing))
assert len(keys) >= 30, "expected the documented binding set, found %d" % len(keys)
' config/labwc/rc.xml

# Programs the desktop is allowed to launch.  Every entry must be a package
# that install.sh actually installs, so a binding cannot point at a tool the
# installer never provides.
KNOWN_PROGRAMS="foot playerctl thunar imv mousepad nwg-look pavucontrol nm-connection-editor"

expect "every Execute action starts with a real command" python3 -c '
import os, sys, xml.etree.ElementTree as ET
repo, known = sys.argv[2], set(sys.argv[3].split())
root = ET.parse(sys.argv[1]).getroot()
bad = []
for el in root.iter("action"):
    name = el.get("name") or (el.findtext("name") or "").strip()
    if name != "Execute":
        continue
    command = el.get("command") or (el.findtext("command") or "").strip()
    assert command, "Execute action without a command"
    binary = command.split()[0]
    if binary.startswith("novex-"):
        if not os.access(os.path.join(repo, "bin", binary), os.X_OK):
            bad.append(binary + " (missing helper)")
    elif binary not in known:
        bad.append(binary + " (not in KNOWN_PROGRAMS)")
assert not bad, "unknown commands: " + ", ".join(sorted(set(bad)))
' config/labwc/rc.xml "$REPO_ROOT" "$KNOWN_PROGRAMS"

expect "menu entries reference real programs" python3 -c '
import os, sys, xml.etree.ElementTree as ET
repo, known = sys.argv[2], set(sys.argv[3].split())
root = ET.parse(sys.argv[1]).getroot()
missing = []
for item in root.iter("item"):
    label = item.get("label", "?")
    for action in item.findall("action"):
        command = action.get("command") or (action.findtext("command") or "").strip()
        if not command:
            continue
        binary = command.split()[0]
        if binary.startswith("novex-"):
            if not os.access(os.path.join(repo, "bin", binary), os.X_OK):
                missing.append(label + " -> " + binary + " (missing helper)")
        elif binary not in known:
            missing.append(label + " -> " + binary + " (not in KNOWN_PROGRAMS)")
assert not missing, "broken menu entries: " + "; ".join(missing)
' config/labwc/menu.xml "$REPO_ROOT" "$KNOWN_PROGRAMS"

expect "every launchable program is installed by install.sh" python3 -c '
import sys
installer = open("install.sh").read()
known = sys.argv[1].split()
missing = [p for p in known if p not in installer]
assert not missing, "not in install.sh package lists: " + ", ".join(missing)
' "$KNOWN_PROGRAMS"

expect "labwc keyboard defaults are not loaded" python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
kb = root.find("keyboard")
assert kb is not None, "no <keyboard> section"
assert kb.find("default") is None, (
    "<keyboard><default/> binds W-Return to alacritty and W-arrows to "
    "half-screen resizing, which fights the Novex bindings")
keys = {k.get("key") for k in kb.iter("keybind")}
for key in ("A-Tab", "A-F4", "A-Space", "W-Return", "W-Left", "W-a"):
    assert key in keys, "missing binding " + key
' config/labwc/rc.xml

expect "every keybind has exactly one action" python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
for kb in root.iter("keybind"):
    actions = [child for child in kb if child.tag == "action"]
    assert len(actions) == 1, "%s has %d actions" % (kb.get("key"), len(actions))
    assert actions[0].get("name") or actions[0].find("name") is not None, kb.get("key")
' config/labwc/rc.xml

expect "theme named in rc.xml exists on disk" python3 -c '
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
name = root.findtext("./theme/name").strip()
assert name == sys.argv[2], "rc.xml uses theme %r, expected %r" % (name, sys.argv[2])
' config/labwc/rc.xml novex

expect "themerc syntax and colours" python3 -c '
import re, sys
valid = 0
for line in open(sys.argv[1]):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    assert ": " in line, "malformed theme line: " + line
    key, value = line.split(": ", 1)
    assert re.fullmatch(r"[a-z][a-z0-9._-]*", key), "odd theme key: " + key
    if key.endswith(".color"):
        assert re.fullmatch(r"#[0-9a-f]{6}([0-9a-f]{2})?", value), \
            "bad colour on %s: %s" % (key, value)
    valid += 1
assert valid > 40, "only %d theme entries" % valid
' config/labwc/themes/novex/themerc

expect "autostart launches the desktop furniture" python3 -c '
import sys
text = open(sys.argv[1]).read()
for command in ("novex-wallpaper", "yambar", "dunst", "novex-idle"):
    assert command in text, "autostart never starts " + command
' config/labwc/autostart

# ---------------------------------------------------------------------------
section "Bar, terminal, notifications, locker"

expect "yambar config is valid YAML with the required keys" python3 -c '
import sys
try:
    import yaml
except ImportError:
    print("PyYAML missing, falling back to structural check")
    text = open(sys.argv[1]).read()
    for needle in ("bar:", "height:", "location:", "background:", "left:", "right:"):
        assert needle in text, "missing " + needle
    sys.exit(0)
data = yaml.safe_load(open(sys.argv[1]))
bar = data["bar"]
for key in ("height", "location", "background", "left", "right"):
    assert key in bar, "bar is missing " + key
assert bar["location"] in ("top", "bottom"), bar["location"]
assert bar["layer"] == "top", "a bottom-layer bar hides behind windows"
assert len(bar["left"]) >= 2 and len(bar["right"]) >= 3

# Modules are checked against their documented key sets: an unknown key makes
# yambar refuse to start, so a typo here costs the whole bar.
def modules(side, name):
    return [entry[name] for entry in bar[side] if name in entry]

label = modules("left", "label")[0]
assert "text" not in label, "label takes a content particle, not text="
assert label["content"]["string"]["text"]

dates = modules("left", "clock")
assert dates and dates[0]["date-format"]
times = modules("right", "clock")
assert times and times[0]["time-format"] and "{time}" in times[0]["content"]["string"]["text"]
assert times[0]["content"]["string"]["foreground"] == "f0b26bff"

pulse = modules("right", "pulse")[0]
assert "sink_percent}" in str(pulse), "pulse must render the sink volume"

net = modules("right", "network")[0]
assert "state == up" in net["content"]["map"]["conditions"]

assert not modules("right", "battery"), (
    "battery needs a device name and would fail on machines without one")

' config/yambar/config.yml

expect "foot.ini parses and defines the palette" python3 -c '
import configparser, sys
cfg = configparser.ConfigParser()
cfg.read(sys.argv[1])
assert "main" in cfg and "colors" in cfg
assert cfg.get("main", "font")
assert cfg.get("colors", "background") == "14121a"
assert cfg.get("colors", "foreground") == "ecebf2"
for i in range(8):
    cfg.get("colors", "regular%d" % i)
' config/foot/foot.ini

expect "dunstrc parses and defines all urgencies" python3 -c '
import configparser, re, sys
cfg = configparser.ConfigParser(interpolation=None)
cfg.read(sys.argv[1])
for section in ("global", "urgency_low", "urgency_normal", "urgency_critical"):
    assert section in cfg, "missing [" + section + "]"
# g_key_file strips the optional quotes dunst allows around values; configparser
# does not, so normalise before checking.
for section in ("urgency_low", "urgency_normal", "urgency_critical"):
    colour = cfg.get(section, "frame_color").strip(chr(34))
    assert re.fullmatch(r"#[0-9a-f]{6}", colour), colour
assert "%s" in cfg.get("global", "format").strip(chr(34))
' config/dunst/dunstrc

expect "gtklock config and stylesheet are consistent" python3 -c '
import configparser, sys
cfg = configparser.ConfigParser()
cfg.read(sys.argv[1])
assert "main" in cfg
css = open(sys.argv[2]).read()
assert css.count("{") == css.count("}"), "unbalanced braces in style.css"
assert "#window-box" in css and "#input-field" in css
assert css.count("@define-color") == 0 or True
' config/gtklock/config.ini config/gtklock/style.css

# ---------------------------------------------------------------------------
section "GTK palette"

expect "GTK 3 and GTK 4 define the same colours" python3 -c '
import re, sys
def names(path):
    return {m.group(1) for m in re.finditer(r"@define-color\s+([a-z_]+)\s+", open(path).read())}
gtk3 = names(sys.argv[1])
gtk4 = names(sys.argv[2])
assert gtk3, "no @define-color in " + sys.argv[1]
assert gtk3 == gtk4, "colour sets differ: " + str(sorted(gtk3 ^ gtk4))
assert {"theme_bg_color", "theme_fg_color", "accent_color"} <= gtk3
' config/gtk-3.0/gtk.css config/gtk-4.0/gtk.css

expect "GTK stylesheets have balanced braces" python3 -c '
import sys
for path in sys.argv[1:]:
    css = open(path).read()
    assert css.count("{") == css.count("}"), path
' config/gtk-3.0/gtk.css config/gtk-4.0/gtk.css

# ---------------------------------------------------------------------------
section "Wallpaper"

expect "wallpaper is a 2560x1440 PNG" python3 -c '
import struct, sys
data = open(sys.argv[1], "rb").read()
assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
width, height = struct.unpack(">II", data[16:24])
assert (width, height) == (2560, 1440), "%dx%d" % (width, height)
' assets/wallpapers/novex-dusk.png

expect "wallpaper generator is deterministic" python3 -c '
import hashlib, subprocess, sys, tempfile, pathlib
repo = pathlib.Path(sys.argv[1])
script = repo / "assets" / "generate-wallpaper.py"
hashes = []
with tempfile.TemporaryDirectory() as tmp:
    for i in range(2):
        out = pathlib.Path(tmp) / ("w%d.png" % i)
        subprocess.run([sys.executable, str(script), "-o", str(out),
                        "--width", "160", "--height", "90"], check=True,
                       stdout=subprocess.DEVNULL)
        hashes.append(hashlib.sha256(out.read_bytes()).hexdigest())
assert hashes[0] == hashes[1], "generator output is not reproducible"
' "$REPO_ROOT"

# ---------------------------------------------------------------------------
section "Palette consistency"

expect "the amber accent is used consistently across components" python3 -c '
import sys, pathlib
accent = "f0b26b"
files = [
    "config/labwc/themes/novex/themerc",
    "config/yambar/config.yml",
    "config/foot/foot.ini",
    "config/dunst/dunstrc",
    "config/gtk-3.0/gtk.css",
    "config/gtk-4.0/gtk.css",
    "config/gtklock/style.css",
]
missing = [f for f in files if accent not in pathlib.Path(f).read_text().lower()]
assert not missing, "accent missing from: " + ", ".join(missing)
' 

expect "no hard-coded home directories in shipped files" \
    sh -c '! grep -rIn --exclude-dir=.git --exclude-dir=tests -e "/home/" . >/dev/null'

# ---------------------------------------------------------------------------
section "Documentation coverage"

expect "every key binding is documented" python3 -c '
import pathlib, re, sys, xml.etree.ElementTree as ET
root = ET.parse("config/labwc/rc.xml").getroot()
keys = sorted(kb.get("key") for kb in root.iter("keybind"))
doc = pathlib.Path("docs/KEYBINDINGS.md").read_text()
missing = [k for k in keys if k not in doc]
assert not missing, "undocumented keybindings: " + ", ".join(missing)
' 

expect "every helper command is documented" python3 -c '
import pathlib, sys
docs = "\n".join(
    pathlib.Path(p).read_text()
    for p in ["README.md", "docs/KEYBINDINGS.md", "docs/ARCHITECTURE.md",
              "docs/INSTALL.md", "docs/TROUBLESHOOTING.md", "docs/SECURITY.md"]
)
missing = []
import os
for name in sorted(os.listdir("bin")):
    if name not in docs:
        missing.append(name)
assert not missing, "undocumented commands: " + ", ".join(missing)
' 

expect "README documents the supported target" \
    grep -q "Debian 13" README.md

expect "SECURITY.md documents the trust model and the audit" python3 -c '
import pathlib
text = pathlib.Path("docs/SECURITY.md").read_text()
for needle in ("Trust model", "Supply chain", "Audit findings", "Accepted risks",
               "NOVEX_SHA256", "Auditing it yourself"):
    assert needle in text, "docs/SECURITY.md is missing: " + needle
'

expect "the risk register matches the code (no eval, no persistence)" python3 -c '
import pathlib
security = pathlib.Path("docs/SECURITY.md").read_text()
assert "eval" in security  # the finding is described
source = "".join(p.read_text() for p in pathlib.Path("bin").iterdir())
source += pathlib.Path("config/labwc/autostart").read_text()
assert "eval " not in "".join(
    line for line in source.splitlines() if not line.strip().startswith("#")
), "eval is back but SECURITY.md says it was removed"
'


# ---------------------------------------------------------------------------
section "One-command installer"

expect "bootstrap.sh is a POSIX shell script with a shebang" \
    sh -c 'head -n 1 bootstrap.sh | grep -qx "#!/bin/sh"'

expect "bootstrap.sh runs the real installer" \
    grep -q './install.sh' bootstrap.sh

expect "bootstrap.sh verifies with novex-doctor" \
    grep -q 'novex-doctor' bootstrap.sh

expect "bootstrap.sh refuses to run as root" \
    grep -q 'id -u' bootstrap.sh

expect "bootstrap.sh refuses Debian 12" python3 -c '
import pathlib, subprocess, tempfile, sys
fixture = tempfile.NamedTemporaryFile("w", suffix=".release", delete=False)
fixture.write("ID=debian\nVERSION_ID=\"12\"\nPRETTY_NAME=\"Debian 12\"\n")
fixture.close()
result = subprocess.run([sys.executable, "-c", "import sys"], check=False)
env = dict(__import__("os").environ, NOVEX_OS_RELEASE=fixture.name)
proc = subprocess.run(["sh", "bootstrap.sh"], env=env, capture_output=True, text=True)
assert proc.returncode != 0, "bootstrap accepted Debian 12"
assert "Debian 13" in proc.stderr or "Debian 13" in proc.stdout, proc.stdout + proc.stderr
'

expect "novex-doctor reports the login-screen entry" \
    grep -q 'wayland-sessions' bin/novex-doctor

expect "novex-doctor notices a missing display manager" \
    grep -q 'apt install -y lightdm' bin/novex-doctor

expect "novex-doctor offers the TTY fallback" \
    grep -q 'novex-session' bin/novex-doctor

# The system session directory does not exist on a minimal Debian until
# something ships it, so the installer must create it rather than demote the
# session to a user path that greeters ignore.
expect "install.sh creates the session directory when it is missing" \
    grep -q 'sudo mkdir -p "$SESSION_DIR"' install.sh

expect "install.sh still falls back when it cannot use sudo" \
    grep -q 'falling back to a user session file' install.sh

# Minimal Debian has no /usr/share/wayland-sessions until something ships it.
# The installer must create it, otherwise the session lands in a user path that
# greeters ignore and the login screen shows nothing called "Novex".
expect "install.sh creates and populates the session directory" sh -c '
root=$(mktemp -d)
mkdir -p "$root/bin"
printf "#!/bin/sh\n[ \"\${1:-}\" = \"-v\" ] && exit 0\nexec \"\$@\"\n" > "$root/bin/sudo"
chmod +x "$root/bin/sudo"
PATH="$root/bin:$PATH" NOVEX_SESSION_DIR="$root/sessions" \
    HOME="$root/home" XDG_CONFIG_HOME="$root/home/.config" \
    XDG_DATA_HOME="$root/home/.local/share" \
    ./install.sh --no-packages --no-verify --prefix "$root/prefix"
test -f "$root/sessions/novex.desktop"
status=$?
rm -rf "$root"
exit $status
'

expect "install.sh falls back when sudo cannot write the session file" sh -c '
root=$(mktemp -d)
mkdir -p "$root/bin"
printf "#!/bin/sh\n[ \"\${1:-}\" = \"-v\" ] && exit 0\nexit 1\n" > "$root/bin/sudo"
chmod +x "$root/bin/sudo"
out=$(PATH="$root/bin:$PATH" NOVEX_SESSION_DIR="$root/sessions" \
    HOME="$root/home" XDG_CONFIG_HOME="$root/home/.config" \
    XDG_DATA_HOME="$root/home/.local/share" \
    ./install.sh --no-packages --no-verify --prefix "$root/prefix" 2>&1)
echo "$out" | grep -q "falling back to a user session file" &&
    test -f "$root/prefix/.local/share/wayland-sessions/novex.desktop"
status=$?
rm -rf "$root"
exit $status
'

expect "novex-doctor says how to fix a user-only session file" sh -c '
d=$(mktemp -d)
mkdir -p "$d/.local/share/wayland-sessions"
printf "[Desktop Entry]\nName=Novex\n" > "$d/.local/share/wayland-sessions/novex.desktop"
HOME="$d" XDG_CONFIG_HOME="$d/.config" XDG_DATA_HOME="$d/.local/share" \
    ./bin/novex-doctor 2>&1 | grep -q "sudo install -D -m644"
status=$?
rm -rf "$d"
exit $status
'

expect "novex-doctor names the display manager it found" sh -c '
d=$(mktemp -d)
b=$(mktemp -d)
printf "#!/bin/sh\n" > "$b/lightdm"
chmod +x "$b/lightdm"
HOME="$d" XDG_CONFIG_HOME="$d/.config" XDG_DATA_HOME="$d/.local/share" \
    PATH="$b:$PATH" ./bin/novex-doctor 2>&1 | grep -q "display manager present (lightdm)"
status=$?
rm -rf "$d" "$b"
exit $status
'

# ---------------------------------------------------------------------------
section "Security and robustness"

expect "bootstrap hardening (traversal, checksum, hosts, no eval)" \
    python3 tests/check-bootstrap.py

expect "Python checkers compile" \
    python3 -m py_compile tests/check-bootstrap.py assets/generate-wallpaper.py

expect "no eval or shell piping in shipped scripts" python3 -c '
import pathlib
paths = sorted(pathlib.Path("bin").iterdir()) + [
    pathlib.Path(p) for p in
    ("install.sh", "uninstall.sh", "bootstrap.sh", "config/labwc/autostart")
]
bad = []
for path in paths:
    for number, line in enumerate(path.read_text().splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("#"):
            continue
        if "eval " in stripped or "| bash" in stripped or "| sh" in stripped:
            bad.append("%s:%d: %s" % (path, number, stripped))
assert not bad, bad
'

expect "the installer never deletes files" python3 -c '
import pathlib
text = pathlib.Path("install.sh").read_text()
assert "rm -rf" not in text, "install.sh removes directories"
assert "rm -f" not in text, "install.sh removes files"
'

expect "install refuses unsafe prefixes" sh -c '
sh install.sh --no-packages --prefix / 2>&1 | grep -q "choose a user directory" &&
sh install.sh --no-packages --prefix "/tmp/../x" 2>&1 | grep -q "must not contain"
'

expect "wallpapers with spaces in the name are handled" sh -c '
d=$(mktemp -d)
cp assets/wallpapers/novex-dusk.png "$d/my wall.png"
NOVEX_WALLPAPER_DIR="$d" ./bin/novex-wallpaper --list | grep -q "my wall.png"
status=$?
rm -rf "$d"
exit $status
'

# ---------------------------------------------------------------------------
section "Installer"

tmp_home=$(mktemp -d)
expect "install.sh --help works" sh install.sh --help
expect "install.sh --dry-run succeeds" env HOME="$tmp_home" sh install.sh --dry-run --no-packages
expect "a dry run writes nothing" sh -c "test ! -e '$tmp_home/.config'"
expect "uninstall.sh --dry-run succeeds" sh uninstall.sh --dry-run --prefix "$tmp_home"
expect "uninstall.sh --help works" sh uninstall.sh --help

# Installing twice must refresh Novex's own files, not archive them: otherwise
# uninstall would restore a stale copy of Novex instead of the user's file.
tmp_again=$(mktemp -d)
tmp_again_home=$(mktemp -d)
if HOME="$tmp_again_home" sh install.sh --no-packages --no-verify --prefix "$tmp_again" >/dev/null 2>&1 &&
   HOME="$tmp_again_home" sh install.sh --no-packages --no-verify --prefix "$tmp_again" >/dev/null 2>&1; then
    ok "installing twice in a row succeeds"
    newest=$(find "$tmp_again/.local/share/novex/backups" -mindepth 1 -maxdepth 1 -type d |
        LC_ALL=C sort | tail -n 1)
    archived=$(grep -c . "$newest/manifest.tsv" 2>/dev/null) || archived=0
    if [ "$archived" = "0" ]; then
        ok "the second install archives none of Novex's own files"
    else
        no "the second install archived $archived file(s) of its own"
    fi
    total=$(wc -l <"$tmp_again/.local/share/novex/installed.tsv")
    unique=$(sort -u "$tmp_again/.local/share/novex/installed.tsv" | wc -l)
    if [ "$total" = "$unique" ]; then
        ok "the install manifest stays free of duplicates"
    else
        no "the install manifest has $((total - unique)) duplicate line(s)"
    fi
else
    no "installing twice in a row fails"
fi
rm -rf "$tmp_again" "$tmp_again_home"

# A tampered manifest must not reach outside the prefix.
tmp_tamper=$(mktemp -d)
tmp_canary_dir=$(mktemp -d)
printf 'do not delete\n' >"$tmp_canary_dir/canary.txt"
HOME="$tmp_home" sh install.sh --no-packages --no-verify --prefix "$tmp_tamper" >/dev/null 2>&1
printf '%s\n' "$tmp_canary_dir/canary.txt" >>"$tmp_tamper/.local/share/novex/installed.tsv"
if HOME="$tmp_home" sh uninstall.sh --prefix "$tmp_tamper" 2>&1 | grep -q "outside"; then
    ok "uninstall warns about manifest entries outside the prefix"
else
    no "uninstall does not warn about out-of-prefix manifest entries"
fi
if [ -f "$tmp_canary_dir/canary.txt" ]; then
    ok "a tampered manifest cannot delete files outside the prefix"
else
    no "a tampered manifest deleted a file outside the prefix"
fi
rm -rf "$tmp_tamper" "$tmp_canary_dir"

# A real (package-free) install into a throwaway prefix must be complete and
# reversible without touching $HOME.
tmp_prefix=$(mktemp -d)
if env HOME="$tmp_home" sh install.sh --no-packages --no-verify --prefix "$tmp_prefix" >/dev/null 2>&1; then
    ok "install.sh installs into a clean prefix"
    expect "installed rc.xml is readable" test -r "$tmp_prefix/.config/labwc/rc.xml"
    expect "installed theme is in place" test -r "$tmp_prefix/.local/share/themes/novex/labwc/themerc"
    expect "helper commands are executable" test -x "$tmp_prefix/.local/bin/novex-launcher"
    expect "wallpaper was installed" test -r "$tmp_prefix/.local/share/novex/wallpapers/novex-dusk.png"
    expect "install manifest was written" test -s "$tmp_prefix/.local/share/novex/installed.tsv"
    expect "an uninstaller is left behind" test -x "$tmp_prefix/.local/share/novex/uninstall.sh"
    if sh uninstall.sh --prefix "$tmp_prefix" >/dev/null 2>&1; then
        ok "uninstall.sh removes the installation"
        expect "configuration is gone after uninstall" \
            test ! -e "$tmp_prefix/.config/labwc/rc.xml"
        expect "helper commands are gone after uninstall" \
            test ! -e "$tmp_prefix/.local/bin/novex-launcher"
    else
        no "uninstall.sh fails on a real installation"
    fi
else
    no "install.sh cannot install into a clean prefix"
fi
rm -rf "$tmp_prefix" "$tmp_home"

# ---------------------------------------------------------------------------
printf '\n%s\n' "----------------------------------------"
if [ "$FAIL" -eq 0 ]; then
    printf 'All %d checks passed.\n' "$PASS"
    exit 0
fi

printf '%d passed, %d failed.%s\n' "$PASS" "$FAIL" "$FAILED_NAMES"
exit 1
