#!/usr/bin/env bash
set -Eeuo pipefail

TMP="$(mktemp -d)"
cleanup() {
  if (( EUID == 0 )); then rm -rf "$TMP"; else sudo rm -rf "$TMP"; fi
}
trap cleanup EXIT

REPO="$TMP/repo"
mkdir -p "$REPO/scripts" "$REPO/profiles/common" "$REPO/profiles/desktops" \
  "$REPO/profiles/window-managers/vanilla" "$REPO/profiles/window-managers/presets/test" \
  "$TMP/bin" "$TMP/target/usr/share/wayland-sessions" "$TMP/target/etc" \
  "$TMP/target/home/testuser/.config/sway"
SOURCE_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cp "$SOURCE_ROOT/scripts/profile-select.sh" "$REPO/scripts/profile-select.sh"
cp "$SOURCE_ROOT/scripts/wm-config.sh" "$REPO/scripts/wm-config.sh"
printf 'base\nnetworkmanager\n' > "$REPO/profiles/common/base.packages"
printf 'plasma\nsddm\n' > "$REPO/profiles/desktops/kde-plasma.packages"
printf 'sway\nsddm\nfoot\n' > "$REPO/profiles/window-managers/vanilla/sway.packages"
printf 'verified-config\n' > "$REPO/profiles/window-managers/presets/test/config"
cat > "$REPO/profiles/window-managers/catalog.json" <<'JSON'
{"presets":[
 {"id":"sway-vanilla","wm":"sway","status":"vanilla","package_manifest":"profiles/window-managers/vanilla/sway.packages"},
 {"id":"sway-test-verified","wm":"sway","status":"verified","package_manifest":"profiles/window-managers/vanilla/sway.packages","config_source":"profiles/window-managers/presets/test","config_target":".config/sway"},
 {"id":"hyprland-ml4w","wm":"hyprland","status":"review-required","package_manifest":"profiles/window-managers/vanilla/sway.packages"}
]}
JSON
cat > "$REPO/scripts/wm-config.sh" <<'WMCONFIG'
#!/usr/bin/env bash
set -euo pipefail
case "$1" in
  backup)
    mkdir -p "$HOME/.local/state/red-graphite-os/backups/window-managers"
    : > "$HOME/.local/state/red-graphite-os/backups/window-managers/wm-config-test.tar.gz"
    printf 'Backup created: %s\n' "$HOME/.local/state/red-graphite-os/backups/window-managers/wm-config-test.tar.gz"
    ;;
  seed)
    mkdir -p "$HOME/.config/sway"
    [[ -e "$HOME/.config/sway/config" ]] || printf 'vanilla-seed\n' > "$HOME/.config/sway/config"
    printf 'Seed invoked: %s\n' "$2"
    ;;
esac
WMCONFIG

cat > "$TMP/bin/pacman" <<'PACMAN'
#!/usr/bin/env bash
case "$1" in
  -Sgq) exit 0 ;;
  -Si) exit 0 ;;
  --root) exit 0 ;;
  *) exit 2 ;;
esac
PACMAN
cat > "$TMP/bin/pacstrap" <<'PACSTRAP'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$RG_PACSTRAP_LOG"
PACSTRAP
cat > "$TMP/bin/systemctl" <<'SYSTEMCTL'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$RG_SYSTEMCTL_LOG"
SYSTEMCTL
cat > "$TMP/bin/genfstab" <<'GENFSTAB'
#!/usr/bin/env bash
printf 'UUID=test / ext4 defaults 0 1\n'
GENFSTAB
cat > "$TMP/bin/chroot" <<'CHROOT'
#!/usr/bin/env bash
shift
case "$1" in
  id) exit 1 ;;
  useradd) printf '%s\n' "$*" >> "$RG_CHROOT_LOG" ;;
  chpasswd) cat >> "$RG_PASSWORD_LOG" ;;
  visudo) exit 0 ;;
  *) exit 2 ;;
esac
CHROOT
chmod +x "$TMP/bin/"*
SCRIPT="$REPO/scripts/profile-select.sh"
export RG_PACSTRAP_LOG="$TMP/pacstrap.log"
export RG_SYSTEMCTL_LOG="$TMP/systemctl.log"
export RG_CHROOT_LOG="$TMP/chroot.log"
export RG_PASSWORD_LOG="$TMP/password.log"

[[ "$(bash "$SCRIPT" resolve de kde-plasma | tr '\n' ' ')" == "plasma sddm " ]]
[[ "$(bash "$SCRIPT" resolve wm sway-vanilla | tr '\n' ' ')" == "sway sddm foot " ]]
if bash "$SCRIPT" resolve wm hyprland-ml4w >/dev/null 2>&1; then
  printf 'Unreviewed third-party preset was unexpectedly accepted.\n' >&2
  exit 1
fi
PLAN="$(PATH="$TMP/bin:$PATH" bash "$SCRIPT" plan wm sway-vanilla)"
grep -q 'PACKAGE_COUNT: 5' <<< "$PLAN"
grep -q 'DISPLAY_MANAGER: sddm.service' <<< "$PLAN"

if (( EUID == 0 )); then
  PATH="$TMP/bin:$PATH" bash "$SCRIPT" install "$TMP/target" wm sway-vanilla
else
  sudo env PATH="$TMP/bin:$PATH" RG_PACSTRAP_LOG="$RG_PACSTRAP_LOG" bash "$SCRIPT" install "$TMP/target" wm sway-vanilla
fi
grep -qx "$TMP/target" "$RG_PACSTRAP_LOG"
grep -qx 'foot' "$RG_PACSTRAP_LOG"
grep -qx 'networkmanager' "$RG_PACSTRAP_LOG"
grep -q 'UUID=test / ext4' "$TMP/target/etc/fstab"

printf 'testuser:x:1000:1000::/home/testuser:/bin/bash\neviluser:x:1001:1001::/home/eviluser:/bin/bash\n' > "$TMP/target/etc/passwd"
printf 'existing-user-config\n' > "$TMP/target/home/testuser/.config/sway/config"
printf '[Desktop Entry]\nExec=sway\n' > "$TMP/target/usr/share/wayland-sessions/sway.desktop"

if (( EUID == 0 )); then
  PATH="$TMP/bin:$PATH" RG_SYSTEMCTL_LOG="$RG_SYSTEMCTL_LOG" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla testuser
else
  sudo env PATH="$TMP/bin:$PATH" RG_SYSTEMCTL_LOG="$RG_SYSTEMCTL_LOG" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla testuser
fi
grep -q 'enable sddm.service' "$RG_SYSTEMCTL_LOG"
[[ "$(cat "$TMP/target/home/testuser/.config/sway/config")" == existing-user-config ]]
compgen -G "$TMP/target/home/testuser/.local/state/red-graphite-os/backups/window-managers/*.tar.gz" >/dev/null

CHECK="$(PATH="$TMP/bin:$PATH" bash "$SCRIPT" check "$TMP/target" wm sway-vanilla)"
grep -q 'Session metadata check passed' <<< "$CHECK"

if (( EUID == 0 )); then rm -rf "$TMP/target/home/testuser/.config/sway"; else sudo rm -rf "$TMP/target/home/testuser/.config/sway"; fi
if (( EUID == 0 )); then
  PATH="$TMP/bin:$PATH" bash "$SCRIPT" configure "$TMP/target" wm sway-test-verified testuser
else
  sudo env PATH="$TMP/bin:$PATH" RG_SYSTEMCTL_LOG="$RG_SYSTEMCTL_LOG" bash "$SCRIPT" configure "$TMP/target" wm sway-test-verified testuser
fi
grep -q 'verified-config' "$TMP/target/home/testuser/.config/sway/config"



mkdir -p "$TMP/target/usr/bin"
: > "$TMP/target/usr/bin/useradd"
: > "$TMP/target/usr/bin/chpasswd"
chmod +x "$TMP/target/usr/bin/useradd" "$TMP/target/usr/bin/chpasswd"
if (( EUID == 0 )); then
  printf 'StrongPass123\n' | PATH="$TMP/bin:$PATH" bash "$SCRIPT" create-user "$TMP/target" newuser
else
  printf 'StrongPass123\n' | sudo env PATH="$TMP/bin:$PATH" RG_CHROOT_LOG="$RG_CHROOT_LOG" RG_PASSWORD_LOG="$RG_PASSWORD_LOG" bash "$SCRIPT" create-user "$TMP/target" newuser
fi
grep -q 'useradd -m -G wheel,audio,video,storage' "$RG_CHROOT_LOG"
grep -q 'newuser:StrongPass123' "$RG_PASSWORD_LOG"
if (( EUID == 0 )); then
  grep -q '^%wheel ALL=(ALL:ALL) ALL
mkdir -p "$TMP/target/home/eviluser/.local/state" "$TMP/outside-state"
ln -s "$TMP/outside-state" "$TMP/target/home/eviluser/.local/state/red-graphite-os"
if (( EUID == 0 )); then
  if PATH="$TMP/bin:$PATH" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla eviluser >/dev/null 2>&1; then
    printf 'Backup path symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
else
  if sudo env PATH="$TMP/bin:$PATH" RG_SYSTEMCTL_LOG="$RG_SYSTEMCTL_LOG" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla eviluser >/dev/null 2>&1; then
    printf 'Backup path symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
fi

printf 'Profile selection tests passed.\n'
 "$TMP/target/etc/sudoers.d/10-wheel"
else
  sudo grep -q '^%wheel ALL=(ALL:ALL) ALL
mkdir -p "$TMP/target/home/eviluser/.local/state" "$TMP/outside-state"
ln -s "$TMP/outside-state" "$TMP/target/home/eviluser/.local/state/red-graphite-os"
if (( EUID == 0 )); then
  if PATH="$TMP/bin:$PATH" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla eviluser >/dev/null 2>&1; then
    printf 'Backup path symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
else
  if sudo env PATH="$TMP/bin:$PATH" RG_SYSTEMCTL_LOG="$RG_SYSTEMCTL_LOG" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla eviluser >/dev/null 2>&1; then
    printf 'Backup path symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
fi

printf 'Profile selection tests passed.\n'
 "$TMP/target/etc/sudoers.d/10-wheel"
fi
[[ "$(stat -c '%a' "$TMP/target/etc/sudoers.d/10-wheel")" == 440 ]]

mkdir -p "$TMP/target/home/eviluser/.local/state" "$TMP/outside-state"
ln -s "$TMP/outside-state" "$TMP/target/home/eviluser/.local/state/red-graphite-os"
if (( EUID == 0 )); then
  if PATH="$TMP/bin:$PATH" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla eviluser >/dev/null 2>&1; then
    printf 'Backup path symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
else
  if sudo env PATH="$TMP/bin:$PATH" RG_SYSTEMCTL_LOG="$RG_SYSTEMCTL_LOG" bash "$SCRIPT" configure "$TMP/target" wm sway-vanilla eviluser >/dev/null 2>&1; then
    printf 'Backup path symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
fi

printf 'Profile selection tests passed.\n'
