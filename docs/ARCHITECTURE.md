# Architecture

## Staged roadmap

1. Profile foundation: Archiso profile, package manifest, build helper, validation, CI.
2. Live environment: branded session, hardware inventory, network/audio setup, diagnostics.
3. Installer: graphical guided flow, explicit disk selection, destructive-action confirmation, partition preview, bootloader choice, user creation, logs.
4. Desktop bundles: KDE Plasma, GNOME, Hyprland, MangoWM, Sway, XFCE, LXQt, Cinnamon, MATE, and i3. Support one or more compatible sessions.
5. Hardware profiles: Intel/AMD/NVIDIA graphics, firmware, Wi-Fi, Bluetooth, audio, printers, scanners, gamepads, touch devices.
6. Signed project repository: package signing, key rotation/revocation, mirror metadata, update/rollback policy.
7. Release engineering: QEMU boot tests, hardware matrix, checksums, signatures, reproducible build metadata.

## CPU policy

The intended baseline for project-built packages is x86-64-v1. Do not globally set -march=native. Do not distribute binaries requiring AVX, SSE4.2, x86-64-v2, x86-64-v3, or newer unless isolated in optional packages with runtime feature checks.

This does not change the CPU baseline used by official Arch repositories. Older CPU support must be validated against actual upstream packages and the kernel.

## Audio policy

PipeWire with WirePlumber is the default target. PulseAudio compatibility uses the PipeWire PulseAudio replacement. JACK clients use the PipeWire JACK implementation. Do not enable a standalone PulseAudio or JACK server alongside PipeWire unless a documented profile replaces the default stack.

## Package repository policy

Do not publish an unsigned custom pacman repository. Implement package signing, distribute a project key through an independently verifiable channel, document key rotation, and test clean installation and upgrades first.
