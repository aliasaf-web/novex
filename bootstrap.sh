#!/bin/sh
# Novex desktop - one-command installer.
#
#   curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh | bash
#
# Or with wget:
#
#   bash -c "$(wget -qO- https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh)"
#
# What it does, in order: checks the distribution, asks sudo for the password
# it will need (once), downloads the current Novex release, installs it for
# the user who ran it, verifies the result and prints the single next step
# (reboot and pick "Novex" at the login screen).  There is nothing to run
# afterwards.
#
# Trust: this script only ever downloads over HTTPS from codeload.github.com
# (the repository named by NOVEX_REPO). It executes exactly one file from that
# archive, install.sh, which in turn only runs Debian packages. If you want to
# pin the download, set NOVEX_SHA256 to the archive's sha256 - the script then
# refuses anything else. See docs/SECURITY.md.
#
# Environment overrides:
#   NOVEX_REPO         default aliasaf-web/novex
#   NOVEX_REF          default main (a branch or tag name; prefer a tag + sha256)
#   NOVEX_SHA256       expected sha256 of the downloaded archive (optional)
#   NOVEX_DIR          keep the download here instead of a temporary directory
#   NOVEX_ARCHIVE      use this tarball instead of downloading (used by tests)
#   NOVEX_OS_RELEASE   default /etc/os-release (used by the test suite)

set -eu

REPO=${NOVEX_REPO:-aliasaf-web/novex}
REF=${NOVEX_REF:-main}

log() {
    printf '\n==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

die() {
    printf '\nerror: %s\n' "$*" >&2
    exit 1
}

# --- who and what ----------------------------------------------------------

if [ "$(id -u)" -eq 0 ]; then
    die "run this as your normal user, not as root.

Novex installs into the user's home directory; root would install it into
/root.  The script calls sudo itself when it needs to."
fi

os_release=${NOVEX_OS_RELEASE:-/etc/os-release}
if ! [ -r "$os_release" ]; then
    die "this does not look like a Debian system ($os_release is missing)"
fi

# shellcheck disable=SC1090,SC1091 # path is configurable at runtime
. "$os_release"

log "Novex installer for ${PRETTY_NAME:-your system}"

if [ "${ID:-unknown}" != "debian" ]; then
    warn "Novex targets Debian 13; ${PRETTY_NAME:-this system} is untested"
elif [ "${VERSION_ID:-}" != "13" ]; then
    die "Novex needs Debian 13 \"trixie\"; this is Debian ${VERSION_ID:-unknown}.

labwc, yambar and gtklock are not packaged in older releases, so the session
could not start.  Upgrade to Debian 13 first."
fi

# --- privileges ------------------------------------------------------------

if ! command -v sudo >/dev/null 2>&1; then
    die "sudo is required: the installer adds packages and registers the session"
fi

log "Asking for your password (used for packages and the session entry)"
if ! sudo -v; then
    die "sudo failed; without it the packages and the login-screen entry cannot be added"
fi

# --- downloader ------------------------------------------------------------

DOWNLOADER=""
if command -v curl >/dev/null 2>&1; then
    DOWNLOADER=curl
elif command -v wget >/dev/null 2>&1; then
    DOWNLOADER=wget
else
    die "neither curl nor wget is installed; install one (sudo apt install curl) and re-run"
fi

fetch() {
    # fetch <url> <destination>
    if [ "$DOWNLOADER" = "curl" ]; then
        curl -fsSL "$1" -o "$2"
    else
        wget -qO "$2" "$1"
    fi
}

# --- download the release --------------------------------------------------

WORKDIR=${NOVEX_DIR:-}
if [ -z "$WORKDIR" ]; then
    WORKDIR=$(mktemp -d)
    trap 'rm -rf "$WORKDIR"' EXIT HUP INT TERM
else
    mkdir -p "$WORKDIR"
fi

archive=${NOVEX_ARCHIVE:-$WORKDIR/novex.tar.gz}
if [ -z "${NOVEX_ARCHIVE:-}" ]; then
    url="https://codeload.github.com/$REPO/tar.gz/refs/heads/$REF"
    log "Downloading Novex ($REF)"
    fetch "$url" "$archive" || die "could not download $url

Check your network connection, or clone the repository manually and run
./install.sh from it."
fi

if [ -n "${NOVEX_SHA256:-}" ]; then
    if ! command -v sha256sum >/dev/null 2>&1; then
        die "NOVEX_SHA256 was set but sha256sum is not available"
    fi
    actual=$(sha256sum "$archive" | cut -d' ' -f1)
    if [ "$actual" != "$NOVEX_SHA256" ]; then
        die "checksum mismatch: refusing to run an unexpected archive.

expected $NOVEX_SHA256
actual   $actual"
    fi
    log "Checksum matches NOVEX_SHA256"
fi

# Refuse archives that would write outside the working directory. GitHub does
# not produce such archives, so seeing one means something intervened.
if tar -tzf "$archive" 2>/dev/null | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
    die "the archive contains absolute or parent-relative paths; refusing to extract"
fi

tar -xzf "$archive" -C "$WORKDIR" || die "the download is not a valid archive"

src=$(find "$WORKDIR" -mindepth 1 -maxdepth 1 -type d -name 'novex-*' | head -n 1)
[ -n "$src" ] || die "the downloaded archive has an unexpected layout"
[ -x "$src/install.sh" ] || die "the archive has no executable install.sh"

# --- install ---------------------------------------------------------------

# apt must never stop to ask a question: stdin belongs to this script.
DEBIAN_FRONTEND=noninteractive
export DEBIAN_FRONTEND

log "Installing (this takes a few minutes on a fresh machine)"
status=0
(cd "$src" && ./install.sh </dev/null) || status=$?

# install.sh runs novex-doctor itself and exits non-zero when a required piece
# is missing, so its status is the verification result.

# --- done ------------------------------------------------------------------

if [ "$status" -ne 0 ]; then
    cat <<EOF

The installation stopped or the self check failed - see the messages above.

The most common cause is a missing package (the [fail] line names it).  Run
the installer again once your network works, or install the package it names
and then run: $HOME/.local/bin/novex-doctor
EOF
    exit "$status"
fi

cat <<EOF

Novex is installed and verified. Nothing else to type.

  1. Reboot.
  2. At the login screen, open the session menu and pick "Novex".
     (GDM: the gear icon next to "Sign In". LightDM: the session menu
     above/below the password field.)
  3. Log in. You are on the new desktop.

Keyboard: Super+D launcher, Super+Return terminal, Super+X session menu,
Super+L lock. Alt+Tab switches windows; there is no taskbar.

To undo everything later, run the copy the installer leaves behind:
  ~/.local/share/novex/uninstall.sh

Your other desktop sessions stay available at the login screen the whole time.
EOF
