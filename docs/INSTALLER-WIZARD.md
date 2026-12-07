# Graphical installer wizard and VM acceptance tests

## Installer UI

The live ISO autologs into a temporary root XFCE session on tty1 and starts Xorg. This is limited to the disposable live environment; it does not change the installed DE. The ISO includes a Zenity-based graphical wizard. Launch **RED GRAPHITE OS Installer** from the live desktop application menu, or run `rg-installer` from a terminal.

Run it from the live desktop. The wizard requests administrator access through sudo and keeps its GUI in the logged-in user's session.

## Before installation

This stage installs the selected environment into a mounted target system. It does not partition or format disks and does not install a bootloader.

1. Boot the RED GRAPHITE OS live ISO.
2. Connect to the network.
3. Partition and format the target disk using the chosen filesystem.
4. Mount the root filesystem at `/mnt`.
5. Mount the EFI System Partition at `/mnt/boot` (or the mount point chosen for the target system).
6. Launch `rg-installer`.

The selected package set includes the common Arch base and exactly one selected DE or WM profile. Package groups are expanded using the live system's synchronized pacman database. The preview reports direct package selections; transitive dependencies are resolved by pacman and are not included in that count.

## Wizard stages

1. Select one of six stock desktop environments or one of five window managers.
2. For a WM, select Vanilla or a preset whose catalog status is `verified` and whose configuration deployment paths pass validation. At present, only Vanilla presets are enabled.
3. Refresh the live ISO's pacman repository databases, then review the expanded direct package list and display manager before confirming.
4. Install packages, generate `/etc/fstab`, create a user if one does not already exist, enable NetworkManager and the selected display manager, and apply the WM configuration.
5. Check that the selected packages and a matching session desktop entry exist.

Existing target users are preserved. When a new user is created, it is added to the `wheel`, `audio`, `video` and `storage` groups, and a validated sudoers drop-in enables wheel sudo access.

Stock DEs are not themed or modified. For WM profiles, existing supported WM configuration is archived before a verified preset is deployed. Vanilla seeding does not overwrite existing user files.

## Backend commands

```bash
bash scripts/profile-select.sh list
bash scripts/profile-select.sh plan de kde-plasma
bash scripts/profile-select.sh plan wm sway-vanilla
sudo bash scripts/profile-select.sh install /mnt wm sway-vanilla
sudo bash scripts/profile-select.sh create-user /mnt username
sudo bash scripts/profile-select.sh configure /mnt wm sway-vanilla username
sudo bash scripts/profile-select.sh check /mnt wm sway-vanilla
```

The `create-user` command reads the password from standard input; do not put passwords in command arguments or shell history.

## QEMU test

The QEMU launcher provides virtio graphics/network, USB keyboard and USB tablet mouse. It uses KVM when available and falls back to TCG.

```bash
bash scripts/vm-test.sh live out/red-graphite-os.iso
bash scripts/vm-test.sh live out/red-graphite-os.iso --uefi
bash scripts/vm-test.sh create-disk /tmp/red-graphite-test.qcow2 32G
bash scripts/vm-test.sh live out/red-graphite-os.iso --disk /tmp/red-graphite-test.qcow2
bash scripts/vm-test.sh installed /tmp/red-graphite-test.qcow2
bash scripts/vm-test.sh installed /tmp/red-graphite-test.qcow2 --uefi
```

The final command starts the Live ISO with the persistent qcow2 target disk attached. Partition and mount that disk, install the system, shut down the VM, and then boot the installed disk with the `installed` command. The launcher does not automate disk partitioning or the OS installation.

VirtualBox equivalent: 2 CPUs, at least 4 GiB RAM, VMSVGA graphics, USB Tablet pointing device, and a network adapter. Enable EFI when testing the UEFI boot path.

## Manual acceptance checklist

Complete this checklist separately for each DE and WM preset before marking it verified:

- [ ] ISO boots in BIOS mode.
- [ ] ISO boots in UEFI mode.
- [ ] Graphical installer opens and all selection screens work with mouse and keyboard.
- [ ] Package preview matches the selected profile and contains no other DE/WM.
- [ ] Installation completes and `/etc/fstab` contains root and boot mount entries.
- [ ] Display manager starts after reboot.
- [ ] User can log in and the selected session starts without errors.
- [ ] Desktop renders at the expected resolution without a black screen or crash.
- [ ] Keyboard input, shortcuts and layout switching work.
- [ ] Mouse pointer, buttons, scrolling and focus work.
- [ ] Network and audio work.
- [ ] Logout and reboot work.
- [ ] No pre-existing WM config was overwritten; backup can be restored.

A passing package/session metadata check is not a VM acceptance result. Do not mark a preset verified until the full manual checklist has passed on a clean virtual machine. See [VERIFICATION-GATE.md](VERIFICATION-GATE.md) for the mandatory evidence format and automated catalog gate. A `verified` catalog entry without complete BIOS, UEFI, installation, login, desktop, keyboard, mouse, audio, network and reboot evidence is rejected by `scripts/validate.sh`.
