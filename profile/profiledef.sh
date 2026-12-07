#!/usr/bin/env bash
# RED GRAPHITE OS Archiso profile
# shellcheck disable=SC2034

iso_name="red-graphite-os"
iso_label="REDGRAPH_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="RED GRAPHITE OS"
iso_application="RED GRAPHITE OS Live Environment"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="redgraph"
arch="x86_64"
bootmodes=('bios.syslinux' 'uefi.grub')
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-b' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/.bash_profile"]="0:0:644"
  ["/root/.xinitrc"]="0:0:755"
  ["/etc/systemd/system/getty@tty1.service.d/override.conf"]="0:0:644"
  ["/usr/local/bin/rg-installer"]="0:0:755"
  ["/usr/share/red-graphite-os/scripts/profile-select.sh"]="0:0:755"
  ["/usr/share/red-graphite-os/scripts/wm-config.sh"]="0:0:755"
  ["/usr/share/red-graphite-os/scripts/installer-wizard.sh"]="0:0:755"
)
