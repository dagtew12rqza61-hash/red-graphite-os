# Build and test

Build only on a current Arch Linux installation. Archiso image creation is supported on Arch Linux; other hosts are not a supported build target.

Install dependencies:

    sudo pacman -S --needed archiso git shellcheck

Validate scripts and profile:

    ./scripts/validate.sh

Check the build host and free space:

    ./scripts/check-build-host.sh

Build the ISO as a regular user:

    ./scripts/build-iso.sh

The build output is placed in out/. The default work directory is /tmp/red-graphite-archiso and can be overridden with WORK_DIR. OUT_DIR can override the output directory.

To create a basic hardware inventory report:

    ./scripts/hardware-report.sh

Before publishing an image:
- Boot-test legacy BIOS and UEFI in QEMU.
- Verify live networking, graphics, audio, and shutdown.
- Test the installer only against disposable virtual disks.
- Generate SHA-256 checksums and detached signatures.
- Record the exact source commit and package database snapshot.

A successful mkarchiso exit is not by itself a release qualification.
