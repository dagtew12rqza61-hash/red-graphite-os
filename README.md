# RED GRAPHITE OS

Universal Arch Linux-based distribution for x86_64.

> **Status: experimental.** This repository contains the initial Archiso profile and engineering scaffolding. It is not yet a production-ready installer or validated release ISO.

## Goals
- One installation image with a guided choice of system profile.
- Project-built base packages target x86-64-v1; no global -march=native.
- Planned desktops: KDE Plasma, GNOME, Hyprland, MangoWM, Sway, XFCE, LXQt, Cinnamon, MATE, and i3.
- Hardware-aware graphics, network, audio, and peripheral setup.
- PipeWire/WirePlumber by default, with mutually exclusive alternatives.
- Russian, Ukrainian, and English documentation.
- Reproducible builds, automated checks, signed packages, backups, and recovery.

## Layout
- profile/ — Archiso live image profile.
- scripts/ — build and validation helpers.
- docs/ — architecture and compatibility policy.
- .github/workflows/ — CI checks.

## Build
On an up-to-date Arch Linux host:

    sudo pacman -S --needed archiso git shellcheck
    git clone https://github.com/dagtew12rqza61-hash/red-graphite-os.git
    cd red-graphite-os
    ./scripts/validate.sh
    ./scripts/build-iso.sh

The ISO is written to out/. The build script refuses to run as root.

## Compatibility note
Official Arch binary repositories target the current Arch x86_64 baseline. Avoiding newer CPU flags in project-built packages does not guarantee support for every Core 2 Duo-era machine. Older hardware must be tested against the actual upstream packages, kernel, firmware, and graphics stack.

## Safety
Disk changes must require explicit confirmation and a clear target-device preview. Preserve user data by default. Do not ship default passwords or enable remote access by default. Do not publish an unsigned custom package repository.

## License
A project-wide license has not yet been selected. Upstream components retain their own licenses.
