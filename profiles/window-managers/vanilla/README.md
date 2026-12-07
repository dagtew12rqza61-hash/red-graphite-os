# Vanilla window-manager profiles

These five manifests install only the selected upstream window manager package. They do not add a panel, launcher, theme, wallpaper, notification daemon, terminal, shell, or third-party dotfiles.

| Profile | Package manifest | Configuration policy |
|---|---|---|
| Hyprland | hyprland.packages | Use the upstream-generated/example configuration |
| MangoWM | mangowm.packages | Use the upstream package's `/etc/mango/config.conf` as the starting point |
| Sway | sway.packages | Use the upstream-generated/example configuration |
| i3 | i3.packages | Use the upstream default configuration or first-run wizard |
| Openbox | openbox.packages | Use upstream defaults from the installed package |

The installer must not replace an existing user configuration. A separate opt-in action may seed a missing configuration after checking the installed package's actual default paths. Existing files must be backed up before any explicit replacement.

These are package manifests, not a claim that every session is already installable from the current ISO. Package availability and session startup must be checked on a clean Arch VM before enabling the installer choices.
