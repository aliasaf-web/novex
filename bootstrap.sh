#!/bin/sh
# Novex - one-command install.
#
#   curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh | bash
#
# Downloads the Novex sources as an archive, checks them, and runs install.sh.
# Nothing is left behind: the download lives in a temporary directory.
#
# Environment:
#   NOVEX_REF      branch or tag to install (default: main)
#   NOVEX_REPO     owner/repository (default: aliasaf-web/novex)
#   NOVEX_SHA256   expected checksum of the archive; install refuses if it
#                  does not match (strongly recommended for a pinned ref)
#   NOVEX_OS_RELEASE  file used for the distribution check (testing hook)

set -eu

REPO=${NOVEX_REPO:-aliasaf-web/novex}
REF=${NOVEX_REF:-main}
EXPECTED_SHA=${NOVEX_SHA256:-}

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

info() {
    printf '==> %s\n' "$*"
}

if [ "$(id -u)" -eq 0 ]; then
    die "run this as your normal user, not as root. It installs into your home
       directory and asks for your password once when it needs it."
fi

os_release=${NOVEX_OS_RELEASE:-/etc/os-release}
if [ -r "$os_release" ]; then
    # shellcheck disable=SC1090,SC1091
    . "$os_release"
    if [ "${ID:-unknown}" != debian ]; then
        die "Novex is for Debian 13; this looks like '${ID:-unknown}'.
       Use install.sh directly if you know what you are doing."
    fi
    if [ "${VERSION_ID:-unknown}" != 13 ]; then
        die "Novex is for Debian 13 (trixie); this is Debian ${VERSION_ID:-unknown}.
       Use install.sh directly if you know what you are doing."
    fi
else
    die "cannot read $os_release; run install.sh from a checkout instead"
fi

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    die "need curl or wget to download the sources"
fi
command -v tar >/dev/null 2>&1 || die "tar is required"

work=$(mktemp -d "${TMPDIR:-/tmp}/novex.XXXXXX")
archive=$work/novex.tar.gz

cleanup() {
    rm -rf "$work"
}
trap cleanup EXIT INT TERM

url="https://codeload.github.com/$REPO/tar.gz/refs/heads/$REF"
info "downloading $REPO ($REF)"

if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$archive" || die "download failed: $url"
else
    wget -qO "$archive" "$url" || die "download failed: $url"
fi

[ -s "$archive" ] || die "the downloaded archive is empty"

if [ -n "$EXPECTED_SHA" ]; then
    actual=$(sha256sum "$archive" | cut -d' ' -f1)
    if [ "$actual" != "$EXPECTED_SHA" ]; then
        die "checksum mismatch
       expected: $EXPECTED_SHA
       actual:   $actual
       Nothing was installed."
    fi
    info "checksum verified"
fi

# Refuse an archive that would write outside the extraction directory. This is
# checked before anything is unpacked, not after.
if tar -tzf "$archive" 2>/dev/null | grep -Eq '(^/)|(^\.\./)|(/\.\./)'; then
    die "the archive contains absolute or parent-relative paths; refusing to extract"
fi

info "extracting"
tar -xzf "$archive" -C "$work" || die "could not extract the archive"

source_dir=$(find "$work" -mindepth 1 -maxdepth 1 -type d | head -n 1)
[ -n "$source_dir" ] || die "the archive did not contain a source directory"
[ -x "$source_dir/install.sh" ] || [ -f "$source_dir/install.sh" ] ||
    die "the archive does not contain install.sh"

info "running the installer"
cd "$source_dir" || die "could not enter the source directory"
sh ./install.sh "$@"
