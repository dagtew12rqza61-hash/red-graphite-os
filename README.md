# RED GRAPHITE OS

Universal Arch Linux-based distribution for x86_64.

> **Status: experimental.** A Zenity-based DE/WM selection wizard and package-install backend are now staged in the live image. Disk partitioning, bootloader installation and clean-VM acceptance are still separate unfinished stages; no release ISO is claimed as validated.

## Goals
- One installation image with a guided choice of system profile.
- Project-built base packages target x86-64-v1; no global -march=native.
- Stock desktop environments: KDE Plasma, GNOME, XFCE, LXQt, Cinnamon, and MATE.
- Window managers: Hyprland, MangoWM, Sway, i3, and Openbox; Vanilla or audited/verified presets.
- Hardware-aware graphics, network, audio, and peripheral setup.
- PipeWire/WirePlumber by default, with mutually exclusive alternatives.
- Russian, Ukrainian, and English documentation.
- Reproducible builds, automated checks, signed packages, backups, and recovery.

## Layout
- `profile/` — Archiso profile and live installer overlay.
- `profiles/` — DE/WM package manifests and preset catalog.
- `scripts/` — build, profile selection, installation, validation and QEMU helpers.
- `docs/` — architecture, installer and VM acceptance policy.
- `.github/workflows/` — CI checks.

## Build
On an up-to-date Arch Linux host:

    sudo pacman -S --needed archiso git shellcheck
    git clone https://github.com/dagtew12rqza61-hash/red-graphite-os.git
    cd red-graphite-os
    ./scripts/validate.sh
    ./scripts/build-iso.sh

The ISO is written to out/. The build script refuses to run as root.

## Installer prototype

Launch **RED GRAPHITE OS Installer** from the live desktop menu or run `rg-installer`. It offers six stock DEs or five WMs, previews the selected direct package set, installs only that profile, creates a user when needed, enables the display manager and checks session metadata. Existing WM configs are backed up before applying a preset.

Only Vanilla presets are currently installable. Third-party configs remain disabled until audited and VM-tested. See [`docs/INSTALLER-WIZARD.md`](docs/INSTALLER-WIZARD.md). This is not yet a full disk/bootloader installer, and no VM acceptance result is claimed.

## Compatibility note
Official Arch binary repositories target the current Arch x86_64 baseline. Avoiding newer CPU flags in project-built packages does not guarantee support for every Core 2 Duo-era machine. Older hardware must be tested against the actual upstream packages, kernel, firmware, and graphics stack.

## Safety
Disk changes must require explicit confirmation and a clear target-device preview. Preserve user data by default. Do not ship default passwords or enable remote access by default. Do not publish an unsigned custom package repository.

## License
A project-wide license has not yet been selected. Upstream components retain their own licenses.
