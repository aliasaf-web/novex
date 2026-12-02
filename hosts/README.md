# Per-machine overrides

Novex keeps hardware-specific settings out of the shared configuration.

On the first install, the installer creates `~/.config/sway/local.conf`:

- If `hosts/<hostname>/sway.conf` exists in this repository, that file is used.
- Otherwise a generic file is generated from `/etc/default/keyboard`, with a
  touchpad configuration and commented monitor examples.

The generated file is never overwritten. Edit it directly, or copy it into the
repository as `hosts/<hostname>/sway.conf` if you want the same machine settings
reproduced on a future install.

Find your hostname with:

```sh
hostname -s
```

Find output names while Novex is running with:

```sh
swaymsg -t get_outputs
```

Use `./install.sh --host NAME` to select a different directory under `hosts/`.

See `hosts/example/sway.conf` for the supported settings.