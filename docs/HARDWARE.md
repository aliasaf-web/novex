# Hardware and portability

Novex is designed to be installed on more than one machine from the same
repository. Nothing in the shared configuration hardcodes a username, monitor,
keyboard layout, or GPU.

## Graphics

- **Intel and AMD:** use the kernel driver and Mesa already provided by Debian.
  No extra configuration is required.
- **NVIDIA:** the session detects the proprietary `nvidia` kernel module and
  starts Sway with `--unsupported-gpu`, plus a software cursor. Install the
  driver using Debian's documented `nvidia-driver` instructions. With Secure
  Boot, complete Debian's module-signing/MOK steps as well. Nouveau may work for
  basic use but is not the recommended path for demanding graphics.
- **Virtual machines:** if the desktop is unusable, try
  `NOVEX_SOFTWARE_RENDERING=1 novex-session`. This uses the pixman renderer and
  is intended for testing, not daily use.

## Monitors

There is no fixed monitor layout. By default Sway places outputs automatically.
For a specific layout, create `hosts/<hostname>/sway.conf` or edit
`~/.config/sway/local.conf`:

```ini
output eDP-1 mode 1920x1080@60Hz position 0,0 scale 1
output HDMI-A-1 mode 2560x1440@60Hz position 1920,0 scale 1
```

Output names come from:

```sh
swaymsg -t get_outputs
```

For HiDPI, set `scale 2` on the relevant output. GTK and the cursor theme are
already configured for a 24px cursor; adjust `~/.config/sway/local.conf` if a
different size is needed.

## Keyboard and touchpad

The installer reads `XKBLAYOUT`, `XKBVARIANT`, and `XKBOPTIONS` from
`/etc/default/keyboard`. Change them system-wide with:

```sh
sudo dpkg-reconfigure keyboard-configuration
```

Then edit `~/.config/sway/local.conf` or regenerate it by moving it aside and
rerunning the installer.

The default touchpad settings enable tap-to-click, disable-while-typing, and
middle-click emulation, with traditional (non-natural) scrolling. These are
plain Sway input settings and can be changed per machine.

## Laptop and desktop differences

The taskbar uses Waybar's automatic battery and backlight detection. A laptop
shows battery and brightness controls; a desktop without those devices does not
need separate configuration.

Power-key and lid handling are left to `logind`. The idle manager locks after
five minutes, turns displays off after ten minutes, and locks before sleep.