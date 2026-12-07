# Hyprland preset audit

Audit date: 2026-12-07

Scope: pinned upstream revisions already listed in `profiles/window-managers/catalog.json`. This is a source and deployment-risk review, not a clean-VM installation test. No upstream installer was executed and no third-party configuration has been imported into the ISO.

## Summary

| Preset | Revision | License file | Result |
|---|---|---|---|
| ML4W | `543bafd3971c34bbca5d90df9de2237ffe843c7a` | GPL-3.0 present | Reference only; full desktop product, not a small standalone dotfile preset |
| HyDE | `cc824554ac63417d58253ea6764dc0045d963dce` | GPL-3.0 present | Reference only; installer has system-wide side effects |
| end-4 | `cbd6bd02f80547431d0e68b095f1d3ae4aeab201` | GPL-3.0 present | Reference only; custom Quickshell stack and nontrivial dependency/build chain |

A repository-level GPL-3.0 file does not establish the license of every bundled wallpaper, font, icon, theme, submodule or downloaded payload. Those need separate attribution and license checks before redistribution.

## ML4W

Source: https://github.com/mylinuxforwork/dotfiles/tree/543bafd3971c34bbca5d90df9de2237ffe843c7a

The pinned README describes ML4W OS as a full-featured desktop environment based on Hyprland, with an extensive application selection and adaptive theming. Its quick-install path downloads a remote stable or rolling installer. A root-level `install.sh` was not present at the pinned revision checked.

Decision:
- Do not label this as a simple configuration-only preset.
- Do not execute its remote installer from the RED GRAPHITE OS installer.
- Keep it as an upstream reference until its deployment source, package manifests, downloaded payloads, and asset licenses are reviewed individually.
- If later offered, install into a dedicated user account or disposable VM first.

## HyDE

Source: https://github.com/HyDE-Project/HyDE/tree/cc824554ac63417d58253ea6764dc0045d963dce

The pinned README explicitly warns that HyDE is heavily customized and can conflict with existing GTK/Qt theming, shells, SDDM and GRUB. It documents changes to GRUB or systemd-boot for NVIDIA DRM. The inspected `Scripts/install.sh` performs dependency installation, Python environment setup, dotfile deployment, theme/wallpaper generation, migration and service steps. The README also documents changes to `/etc/pacman.conf` and SDDM/bootloader configuration.

Decision:
- Do not run `Scripts/install.sh` during OS installation.
- Do not install alongside the stock desktop environments.
- Keep as a reference candidate only until the actual user-level config payload can be separated from privileged setup and tested with backups/rollback.

## end-4 / dots-hyprland

Source: https://github.com/end-4/dots-hyprland/tree/cbd6bd02f80547431d0e68b095f1d3ae4aeab201

The pinned dependency documentation describes a large set of package groups, including a custom `illogical-impulse-quickshell-git` package built from a pinned Quickshell revision, plus Qt/KDE modules and additional tools. The inspected `setup` entry point routes `install` through dependency installation, system setup and file deployment. It explicitly prevents running as root and initializes sudo keepalive.

The upstream README/search-indexed project documentation describes the project as primarily a custom graphical shell built with Quickshell, not merely a Hyprland config. It warns that Hyprland 0.55 compatibility requires the matching Luaification release; the selected pinned revision must be verified against the actual Hyprland version in the ISO.

Decision:
- Do not run `./setup install` from the ISO installer.
- Treat Quickshell and the custom package as a separate build/maintenance surface.
- Before any inclusion, audit every local PKGBUILD, submodule, downloaded source and license, then build/test packages in a clean Arch build environment and test the user-level deployment in a disposable VM.

## Release gate for all three

A preset may change from `review-required` only after:
1. All distributed files and assets have a verified license and required notices.
2. Runtime and build dependencies are declared and available for the supported Arch snapshot.
3. No remote script is executed at install time.
4. Only user-owned configuration paths are changed; existing files are backed up and restore is tested.
5. The preset is tested in a clean VM with a supported Hyprland version.
6. Install, uninstall and rollback tests pass.
7. The exact upstream commit and package source hashes are pinned.

Until then these are catalogued upstream choices, not installable presets and not included in the ISO.
