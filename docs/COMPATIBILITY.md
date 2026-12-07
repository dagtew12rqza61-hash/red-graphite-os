# Hardware compatibility

Compatibility is a test target, not a universal-support claim.

## Target classes
- CPU: x86_64; project-built packages target x86-64-v1.
- Firmware: legacy BIOS and UEFI x86_64.
- Graphics: Intel and AMD Mesa; NVIDIA open kernel modules where supported, with a documented proprietary-driver path as an option.
- Audio: ALSA, PipeWire/WirePlumber, USB Audio, Bluetooth, HDMI/DisplayPort, common HDA codecs, USB DACs.
- Network: Ethernet, common Wi-Fi chipsets, Bluetooth.
- Peripherals: USB input devices, webcams, printers/scanners, gamepads, touchscreens, touchpads.

## Required test matrix

| Class | Minimum validation |
|---|---|
| Older Intel/AMD x86_64 | Boot, networking, basic graphics, suspend/resume |
| Modern Intel | iGPU acceleration, audio, Wi-Fi |
| AMD Radeon | Mesa/Vulkan, HDMI audio |
| NVIDIA | Nouveau boot and documented proprietary-driver path |
| UEFI and legacy BIOS | USB boot and installation to a disposable test disk |
| Virtual machines | QEMU/OVMF and SeaBIOS boot tests |

Record hardware IDs, kernel version, driver, test date, and result. Package presence alone does not prove device support.
