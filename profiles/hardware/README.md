# Hardware package bundles

Hardware bundles are deliberately separate. The installer must detect PCI/USB IDs, kernel support, CPU features, and the selected kernel before choosing packages. Never install multiple competing graphics stacks or audio servers blindly.

NVIDIA support is generation-dependent. Nouveau is the safe initial boot path; proprietary/open-kernel-module packages must be selected only after checking GPU generation and kernel compatibility.

Every manifest requires repository and dependency validation before the installer is allowed to apply it.
