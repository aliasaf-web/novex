# Troubleshooting

## Login loop (login → back to login)

**Cause:** Sway starts but exits immediately — usually missing or broken `~/.config/sway/config`.

**Fix:**

1. Press `Ctrl+Alt+F2` — black text screen.
2. Log in as your user.
3. Check config:

   ```bash
   sway -C
   ```

4. Fix with:

   ```bash
   nano ~/.config/sway/config
   ```

5. Test manually:

   ```bash
   sway
   ```

6. Press `Ctrl+Alt+F1` (or `F7`) to return to graphical login.

## Bottom bar missing

- Press `Super+Enter`, type `waybar`, press Enter. Read the error.
- Check config: `cat ~/.config/waybar/config.jsonc`
- Reload: `killall -SIGUSR2 waybar`

## Terminal won't open

- Check `$term` in `~/.config/sway/config` — should be `alacritty`.
- Check installed: `which alacritty`

## No Wi-Fi

- Run: `sudo systemctl enable --now NetworkManager`
- Click network icon in bottom bar, or run `nm-connection-editor`.

## File picker / upload broken

- Ensure portals installed: `xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk`
- Ensure portals running: `ps aux | grep portal`

## Reset config

```bash
cp /etc/sway/config ~/.config/sway/config
# then re-apply Novex keybindings from config/sway/config in this repo
```
