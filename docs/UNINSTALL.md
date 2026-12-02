# Uninstalling Novex

From the repository:

```sh
./uninstall.sh
```

The uninstaller:

- Removes the Novex session, helper commands, and configuration links.
- Removes the TTY1 autostart block from `~/.profile`.
- Restores files that existed before installation from the Novex backup.
- Restores `/etc/network/interfaces` if `--migrate-network` was used.
- Leaves installed Debian packages in place.

Options:

| Option | Effect |
| --- | --- |
| `--dry-run` | Show what would be removed |
| `--yes` | Skip the confirmation prompt |
| `--purge` | Also delete Novex logs, manifests, and backups |

Backups are kept by default in `~/.local/state/novex/backups` and
`/var/backups/novex`. Use `--purge` only when you are sure you no longer need
them.

After uninstalling, log out. If network configuration was restored, reboot to
apply it.