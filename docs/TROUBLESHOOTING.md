# Troubleshooting

Start with the self check:

```sh
novex-doctor
```

It reports every component, every configuration path, the login-screen entry
and the hardware it can see. From a broken session, `Ctrl+Alt+F3` gives you a
text console; log in there and run it.

A `[fail]` from the doctor is not the same as a failed install: the installer
finishes, then checks itself, and exits non-zero if that check complains. The
summary above the complaint still tells you where the uninstaller is.

## I logged in and got an empty screen with a terminal

That is LightDM's "Default Xsession", not Novex: an X session with no window
manager, showing the terminal fallback on the greeter's wallpaper. It happens
when LightDM preselects its own session instead of ours.

Log out, click the session chooser at the top right of the login screen, and
choose **Novex**. To make that permanent, re-run `./install.sh` — it writes
`/etc/lightdm/lightdm.conf.d/50-novex.conf` with `user-session=novex`.

Check which session you are in at any time with:

```sh
echo "$XDG_SESSION_DESKTOP"     # novex, or lightdm-xsession
```

`novex-doctor` also reports it: "the login screen starts Novex by default".

## The session is not in the login screen

1. Check the session file exists:

   ```sh
   ls -l /usr/share/wayland-sessions/novex.desktop
   ```

   If it is missing, the installer could not write there. Copy it into place:

   ```sh
   sudo install -D -m644 ~/.local/share/wayland-sessions/novex.desktop \
       /usr/share/wayland-sessions/novex.desktop
   ```

2. Check the session command exists and runs:

   ```sh
   ls -l /usr/local/bin/novex-session
   ```

3. Log out and back in — greeters cache their session list.

## Logging in returns to the login screen

Usually a missing graphics driver. Check `novex-doctor` reports
"graphics drivers present"; if not:

```sh
sudo apt install libgl1-mesa-dri
```

For NVIDIA, install the vendor driver (`nvidia-driver`) and make sure kernel
modesetting is enabled.

## The desktop starts but there is no bar

```sh
yambar >/tmp/yambar.log 2>&1 &
```

Read `/tmp/yambar.log`. The usual causes are a missing font or a battery name
that does not exist on this machine — the installer fills that in, but it can
be changed by hand in `~/.config/yambar/config.yml` (look for `name:`).

## No sound

```sh
wpctl status
```

If nothing answers, start the audio services and log in again:

```sh
systemctl --user enable --now pipewire.socket wireplumber
```

If the internal speakers are silent but headphones work, the machine needs its
audio profile in `alsa-ucm-conf` — check it is installed.

## No Wi-Fi

1. Is the radio blocked?

   ```sh
   rfkill list
   sudo rfkill unblock all
   ```

2. Is there an adapter at all?

   ```sh
   nmcli device status
   ```

   If there is no wireless device, the card needs firmware. Intel:

   ```sh
   sudo apt install firmware-iwlwifi
   ```

   Other vendors use `firmware-<vendor>` from the `non-free-firmware` component.

3. Connect from the console:

   ```sh
   nmcli device wifi list
   nmcli device wifi connect "<name>" password "<password>"
   ```

## Bluetooth

```sh
sudo systemctl enable --now bluetooth
bluetoothctl
```

In `bluetoothctl`: `power on`, `scan on`, `pair <address>`, `connect <address>`.

## The touchpad does not tap to click

The settings are in the `<libinput>` block of `~/.config/labwc/rc.xml`.
`tap` must be `yes`. Apply changes with `Super+Shift+R`.

## The keyboard is US, not my layout

Edit `~/.config/labwc/environment` and set `XKB_DEFAULT_LAYOUT` to your layout,
then log out and back in. For the login screen:

```sh
sudo dpkg-reconfigure keyboard-configuration
```

## The screen locks or blanks too quickly

The timings are in `~/.config/labwc/autostart`: `timeout 300` blanks the
screen after five minutes, `timeout 600` locks it after ten. Edit both, then
log out and back in, or restart the idler:

```sh
pkill swayidle
```

## The screen will not wake

Press a key, then move the pointer. If the display stays dark, switch to a text
console (`Ctrl+Alt+F3`) and back (`Ctrl+Alt+F1`), which forces the compositor to
re-enable the output.

## Lock screen: the password is not accepted

`gtklock` authenticates against PAM with the configuration Debian ships in
`/etc/pam.d/gtklock`. If that file was removed, restore the package:

```sh
sudo apt install --reinstall gtklock
```

## Undoing the install

```sh
~/.local/share/novex/uninstall.sh
```

Removes only what the installer recorded, restores what it replaced, and
leaves your own files alone.
