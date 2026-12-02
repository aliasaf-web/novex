# Installing Novex

Target: **Debian 13 "trixie"**, any architecture Debian ships Wayland for.
Novex installs per user; a machine can keep GNOME/KDE and offer Novex as an
extra session in the login screen.

## 1. Before you start

```sh
cat /etc/os-release          # expect ID=debian, VERSION_ID="13"
echo "$XDG_SESSION_TYPE"     # whatever you run now; Novex does not need it
lspci | grep -Ei 'vga|3d'    # note your GPU
```

You need:

- a user account that can `sudo` for the package step;
- a display manager that lists Wayland sessions (LightDM, greetd, GDM, SDDM);
- free disk space: the package set is roughly 600 MB installed.

If you have no display manager at all, see
[Starting without a display manager](#starting-without-a-display-manager).

## 2. Install

### The one command

```sh
curl -fsSL https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh | bash
```

`bootstrap.sh` is short and readable; it does exactly this:

1. refuses to run as root, and refuses any Debian release other than 13;
2. asks `sudo` for the password once (needed for packages and the session entry);
3. downloads the current release from GitHub (`codeload.github.com`) and
   unpacks it into a temporary directory;
4. runs `install.sh` from that directory with `DEBIAN_FRONTEND=noninteractive`,
   so nothing can stop to ask a question;
5. inherits the installer's own self check, which runs `novex-doctor` and
   either reports "verified" or exits non-zero with the specific `[fail]` lines.

Nothing needs to be typed after it finishes: reboot, choose Novex at the login
screen, log in.

Without `curl` (wget is usually present):

```sh
bash -c "$(wget -qO- https://raw.githubusercontent.com/aliasaf-web/novex/main/bootstrap.sh)"
```

### The git route

Same result in one line, no `cd` needed:

```sh
git clone https://github.com/aliasaf-web/novex.git && ./novex/install.sh
```

Add `--dry-run` to the end of that line to see the plan without changing
anything. From inside a checkout, `./install.sh --no-packages` skips apt when
the packages are already installed.

Either way the installer finishes by running `novex-doctor` itself and exits
non-zero if a required component is missing, so there is no separate
verification step.

The installer:

1. checks the distribution (`/etc/os-release`) and warns if it is not Debian 13;
2. filters the package lists against the local apt index, then installs what
   the archive actually has (`apt-get install --no-install-recommends`);
3. archives any file it is about to replace into
   `~/.local/share/novex/backups/<timestamp>/`;
4. writes configuration to `~/.config/{labwc,yambar,foot,dunst,gtklock,gtk-3.0,gtk-4.0}`,
   commands to `~/.local/bin`, wallpaper to `~/.local/share/novex/wallpapers`,
   the window theme to `~/.local/share/themes/novex/labwc`;
5. registers `/usr/share/wayland-sessions/novex.desktop` (with `sudo` if
   needed; if that fails it falls back to `~/.local/share/wayland-sessions`
   and tells you what to run).

Flags:

| Flag | Use it when |
| --- | --- |
| `--no-packages` | the packages are already installed, or the machine has no network |
| `--prefix DIR` | you want a scratch install (used by the test suite) |
| `--dry-run` | you want the plan without side effects |
| `--force` | you have your own configs and no longer care about a backup |
| `--no-verify` | skip the self check (used by the test suite) |

## 3. First login

Reboot (or log out), select **Novex** in the greeter's session menu, log in.

The installer already ran `novex-doctor` and verified the pieces on disk, so
there is nothing to check by hand. If you ever want the report again, open a
terminal with `Super+Return` and run `novex-doctor`: `[fail]` lines name the
missing package, `[warn]` lines are optional.

## 4. Verify the pieces

| Thing to try | Expected |
| --- | --- |
| `Super+D`, type `foot`, Enter | a terminal opens |
| Right-click the desktop | the Novex menu appears |
| `Super+X` | session menu with five entries |
| `Super+L` | lock screen; unlock with your password |
| `Print`, drag a rectangle | notification with the saved path, image on the clipboard |
| `Super+v` | clipboard history list |
| volume keys | bar and notification show the new level |

## 5. Display manager notes

**LightDM** reads `/usr/share/wayland-sessions`; if the session does not
appear, check that the file is there and that LightDM is running Wayland
sessions (Debian's LightDM does by default).

Installing LightDM after Novex is fine — Novex does not need to run again — but
an install made while no display manager existed may have registered the
session in `~/.local/share/wayland-sessions/`, which greeters ignore. Copy it
into place:

```sh
sudo install -D -m644 ~/.local/share/wayland-sessions/novex.desktop \
    /usr/share/wayland-sessions/novex.desktop
```

`novex-doctor` says which of the two locations your session entry is in.

**greetd** needs the session in its config, for example:

```toml
[session Novex]
command = "/usr/local/bin/novex-session"
user = "youruser"
```

**GDM/SDDM** list any `.desktop` file in `/usr/share/wayland-sessions`; no extra
configuration is needed.

## Starting without a display manager

From a TTY after logging in:

```sh
novex-session
```

To start it automatically at login, add to `~/.profile`:

```sh
if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec novex-session
fi
```

Portals (`xdg-desktop-portal-wlr`) are started by D-Bus on demand, so the
session entry point is the only thing you need to run.

## Updating

```sh
cd novex
git pull
./install.sh --no-packages     # keeps your packages, refreshes config+commands
./tests/run-tests.sh
kill -HUP $(pidof labwc)       # if you are already logged in
```

If you changed a config by hand, the installer archives it before replacing —
recover it from `~/.local/share/novex/backups/<timestamp>/`.

## Uninstalling

The installer leaves a copy of the uninstaller with its own state, so the
original download is not needed:

```sh
~/.local/share/novex/uninstall.sh            # restores what install replaced
~/.local/share/novex/uninstall.sh --purge    # also deletes the backup archive
```

From a checkout you can also run `./uninstall.sh`. A TTY is always available
with `Ctrl+Alt+F3` if the session will not start. Packages are never removed
automatically; if you want them gone:

```sh
sudo apt-get remove labwc yambar tofi foot dunst swaybg gtklock swayidle \
    cliphist wl-clipboard grim slurp lxpolkit xdg-desktop-portal-wlr
```

`--keep-config` removes only the helper commands, which is handy when you want
to keep the configuration but stop using the `novex-*` scripts.
