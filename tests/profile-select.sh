#!/usr/bin/env bash
set -Eeuo pipefail

TMP="$(mktemp -d)"
trap 'if (( EUID == 0 )); then rm -rf "$TMP"; else sudo rm -rf "$TMP"; fi' EXIT
REPO="$TMP/repo"
mkdir -p "$REPO/scripts" "$REPO/tests" "$REPO/profiles/desktops" "$REPO/profiles/window-managers/vanilla" "$TMP/bin" "$TMP/target/usr/share/wayland-sessions" "$TMP/target/etc/mango" "$TMP/target/home/testuser/.config/sway"
SOURCE_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cp "$SOURCE_ROOT/scripts/profile-select.sh" "$REPO/scripts/profile-select.sh"
printf 'plasma\nplasma-wayland-session\nsddm\n' > "$REPO/profiles/desktops/kde-plasma.packages"
printf 'sway\n' > "$REPO/profiles/window-managers/vanilla/sway.packages"
cat > "$REPO/profiles/window-managers/catalog.json" <<'JSON'
{"presets":[
 {"id":"sway-vanilla","wm":"sway","status":"vanilla","package_manifest":"profiles/window-managers/vanilla/sway.packages"},
 {"id":"hyprland-ml4w","wm":"hyprland","status":"review-required","package_manifest":"profiles/window-managers/vanilla/sway.packages"}
]}
JSON
cat > "$REPO/scripts/wm-config.sh" <<'WMCONFIG'
#!/usr/bin/env bash
set -euo pipefail
case "$1" in
  backup)
    mkdir -p "$HOME/.local/state/red-graphite-os/backups/window-managers"
    : > "$HOME/.local/state/red-graphite-os/backups/window-managers/test.tar.gz"
    printf 'Backup created: %s\n' "$HOME/.local/state/red-graphite-os/backups/window-managers/test.tar.gz"
    ;;
  seed) printf 'Seed invoked: %s\n' "$2" ;;
esac
WMCONFIG
SCRIPT="$REPO/scripts/profile-select.sh"

[[ "$(bash "$SCRIPT" resolve de kde-plasma | tr '\n' ' ')" == "plasma plasma-wayland-session sddm " ]]
[[ "$(bash "$SCRIPT" resolve wm sway-vanilla)" == "sway" ]]
if bash "$SCRIPT" resolve wm hyprland-ml4w >/dev/null 2>&1; then
  printf 'Unreviewed third-party preset was unexpectedly accepted.\n' >&2
  exit 1
fi
if bash "$SCRIPT" resolve wm not-a-profile >/dev/null 2>&1; then
  printf 'Unknown WM preset was unexpectedly accepted.\n' >&2
  exit 1
fi

cat > "$TMP/bin/pacman" <<'PACMAN'
#!/usr/bin/env bash
exit 0
PACMAN
chmod +x "$TMP/bin/pacman"
printf '[Desktop Entry]\nExec=sway\n' > "$TMP/target/usr/share/wayland-sessions/sway.desktop"
printf 'testuser:x:1000:1000::/home/testuser:/bin/bash\neviluser:x:1001:1001::/home/evil:/bin/bash\n' > "$TMP/target/etc/passwd"
printf 'mango-default\n' > "$TMP/target/etc/mango/config.conf"
printf 'existing-user-config\n' > "$TMP/target/home/testuser/.config/sway/config"
CHECK_OUTPUT="$(PATH="$TMP/bin:$PATH" bash "$SCRIPT" check "$TMP/target" wm sway-vanilla)"
grep -q 'Session metadata check passed' <<< "$CHECK_OUTPUT"
if (( EUID == 0 )); then
  APPLY_OUTPUT="$(PATH="$TMP/bin:$PATH" bash "$SCRIPT" apply "$TMP/target" testuser sway)"
else
  APPLY_OUTPUT="$(PATH="$TMP/bin:$PATH" sudo bash "$SCRIPT" apply "$TMP/target" testuser sway)"
fi
grep -q 'Backup created:' <<< "$APPLY_OUTPUT"
[[ "$(cat "$TMP/target/home/testuser/.config/sway/config")" == existing-user-config ]]
compgen -G "$TMP/target/home/testuser/.local/state/red-graphite-os/backups/window-managers/*.tar.gz" >/dev/null
mkdir -p "$TMP/outside-home"
ln -s "$TMP/outside-home" "$TMP/target/home/evil"
if (( EUID == 0 )); then
  if bash "$SCRIPT" apply "$TMP/target" eviluser sway >/dev/null 2>&1; then
    printf 'Target-home symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
else
  if sudo bash "$SCRIPT" apply "$TMP/target" eviluser sway >/dev/null 2>&1; then
    printf 'Target-home symlink escape was unexpectedly accepted.\n' >&2
    exit 1
  fi
fi

printf 'Profile selection tests passed.\n'
