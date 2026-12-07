# Desktop package bundles

These manifests are reserved for the six stock desktop environments. They are installer inputs and are not part of the minimal live package list yet.

| Desktop environment | Manifest |
|---|---|
| KDE Plasma | kde-plasma.packages |
| GNOME | gnome.packages |
| XFCE | xfce.packages |
| LXQt | lxqt.packages |
| Cinnamon | cinnamon.packages |
| MATE | mate.packages |

All six desktop environments must remain upstream/stock. RED GRAPHITE OS must not apply project themes, panels, menus, extensions, wallpapers, or configuration overrides to them.

Window managers are maintained separately under `profiles/window-managers/`. Their Vanilla package manifests install only the selected WM package; optional integrations and third-party presets are handled separately.

Before enabling any desktop bundle in the installer, verify packages against the current official repositories and run dependency-resolution tests on a clean Arch system.
