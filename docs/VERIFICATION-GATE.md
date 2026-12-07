# Preset verification gate

A WM preset may use catalog status `verified` only after a clean VM acceptance run has passed every required check. A successful CI run, package metadata check, ISO build, or live-boot smoke test alone is insufficient.

## Required acceptance sequence

1. Build the ISO with `scripts/build-iso.sh` on a supported Arch Linux build host.
2. Boot that exact ISO in QEMU using BIOS firmware.
3. Boot the same ISO in QEMU using UEFI firmware.
4. Install the selected profile to a clean virtual disk.
5. Reboot from the virtual disk and verify the selected session.
6. Verify login, desktop rendering, keyboard input, mouse operation, audio output, network connectivity, and a clean reboot.
7. Save the evidence file and attach the relevant QEMU/build logs to the review.

Run the QEMU launcher with:

```bash
bash scripts/vm-test.sh live out/red-graphite-os.iso
bash scripts/vm-test.sh live out/red-graphite-os.iso --uefi
bash scripts/vm-test.sh create-disk /tmp/rg-acceptance.qcow2 32G
bash scripts/vm-test.sh live out/red-graphite-os.iso --disk /tmp/rg-acceptance.qcow2
```

The final command above boots the Live ISO with the persistent target disk attached. Partition and mount that disk, run the installer, shut down the VM, then boot the installed disk:

```bash
bash scripts/vm-test.sh installed /tmp/rg-acceptance.qcow2
bash scripts/vm-test.sh installed /tmp/rg-acceptance.qcow2 --uefi
```

The QEMU launcher is interactive. An operator must perform and record the actual GUI and device checks; launching QEMU is not proof that they passed.

## Evidence format

Store one JSON evidence file per verified preset in the repository, for example `tests/verification/sway-example.json`. The catalog entry must point to it using `verification_evidence`.

Required fields:

- `schema_version`: integer `1`
- `preset_id`: exact catalog preset ID
- `tested_at`: ISO 8601 timestamp
- `tested_by`: operator or reviewer
- `source_commit`: 40-character commit SHA tested
- `iso_sha256`: SHA-256 of the exact ISO tested
- `qemu_version`, `host_arch`
- `results`: every result below must be boolean `true`

Required result keys:

- `bios_live_boot`
- `uefi_live_boot`
- `install_completed`
- `login`
- `desktop`
- `keyboard`
- `mouse`
- `audio`
- `network`
- `reboot`

The validator rejects a `verified` catalog entry if its evidence file is missing, mismatched, incomplete, outside the repository, or contains any result other than `true`. Evidence must describe a real run; do not copy the test fixture from the automated regression test into the production catalog.

## Scope

Verification is per preset and per exact source commit. If the preset, dependencies, session startup, ISO profile, or relevant installer logic changes, rerun the affected acceptance tests and refresh the evidence. Keep untested entries as `review-required`, `candidate`, or `planned`; do not mark them `verified` based on assumption.

The six stock desktop environments remain unmodified. They require their own installation/session acceptance before being described as VM-verified, but they are not third-party WM presets and do not receive a WM catalog status.
