# Desktop package bundles

These manifests are installer inputs, not part of the minimal live package list yet. The future installer will let users select one or more sessions, resolve conflicts, calculate disk space, and install only the selected bundles.

| Session | Manifest |
|---|---|
| KDE Plasma | kde-plasma.packages |
| GNOME | gnome.packages |
| Hyprland | hyprland.packages |
| MangoWM | mangowm.packages |
| Sway | sway.packages |
| XFCE | xfce.packages |
| LXQt | lxqt.packages |
| Cinnamon | cinnamon.packages |
| MATE | mate.packages |
| i3 | i3.packages |

The package manifests are starting points. Before enabling installation, verify every package against the current official repositories and run dependency-resolution tests on a clean Arch system.
