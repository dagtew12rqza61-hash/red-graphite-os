# Profile selection and installation backend

The selection backend separates six stock desktop environments from five window managers. Desktop environments remain untouched by RED GRAPHITE OS: no project themes, panels, menus, extensions, wallpapers, or configuration overrides are applied.

## Supported selections

- Desktop environments: `kde-plasma`, `gnome`, `xfce`, `lxqt`, `cinnamon`, `mate`.
- Window managers: `hyprland-vanilla`, `mangowm-vanilla`, `sway-vanilla`, `i3-vanilla`, `openbox-vanilla`.
- Third-party WM presets are listed for reference, but are rejected by the installer backend unless their catalog status is `vanilla`. No third-party preset is currently approved for installation.

## Commands

```bash
bash scripts/profile-select.sh list
bash scripts/profile-select.sh resolve de kde-plasma
bash scripts/profile-select.sh resolve wm sway-vanilla
sudo bash scripts/profile-select.sh install /mnt de kde-plasma
sudo bash scripts/profile-select.sh check /mnt de kde-plasma
sudo bash scripts/profile-select.sh apply /mnt testuser sway
```

`install` expects an existing target root with its base system already installed. It validates package availability against the configured official pacman repositories and passes only the selected manifest packages to `pacstrap`. It does not partition disks, install a bootloader, create users, enable a display manager, or install packages from the AUR.

`check` verifies that the selected manifest packages are installed in the target root and that a matching X11/Wayland session desktop entry exists. This is an offline metadata check, not proof that the session can log in or run correctly.

## Configuration and backup

For WM selections, `apply` resolves the target user's home directory from the target system's `/etc/passwd`. If any supported WM config already exists, it first creates a managed backup, then calls `wm-config.sh seed`. Seeding never overwrites existing user configuration. Hyprland generates its initial upstream config on first launch. Stock DE selections never call the WM config manager.

Third-party dotfiles are not imported. A future verified-preset deployment must provide a pinned source revision, audited package manifest, license/asset inventory and a dedicated safe deployment routine.

## Session verification gate

A successful `check` is only the first gate. Every supported DE/WM combination must also pass a clean QEMU/VirtualBox boot, display-manager selection, login, compositor/session startup, input, network, audio, suspend/resume, logout and reboot tests before a release can be marked verified. The session desktop entry alone is not sufficient evidence.
