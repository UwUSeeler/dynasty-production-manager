# Installation and upgrades

## Requirements

Windows Steam build of Medieval Dynasty 2.7.0.5; UE4SS 4.0.0 (`30afe5ff`) is the tested development environment. Other versions may work but have not been verified. Obtain UE4SS from its [official repository](https://github.com/UE4SS-RE/RE-UE4SS) and follow its installation instructions. The mod is not a standalone executable.

With the game closed, locate the actual UE4SS Mods directory in your installation. Typical layouts include `Medieval_Dynasty/Binaries/Win64/ue4ss/Mods/` or `Medieval_Dynasty/Binaries/Win64/Mods/`. The directory containing your other UE4SS mods is the relevant one.

Extract the release archive so that the layout is:

```text
Mods/
└── DynastyProductionManager/
    ├── enabled.txt
    ├── Scripts/main.lua
    └── Saves/README.txt
```

Do not create a second nested `DynastyProductionManager` directory. If `mods.txt` explicitly controls enabled mods in your installation, use `DynastyProductionManager : 1`. Back up your native game saves before the first launch.

## Upgrading from a development version (including 0.16.0)

1. Close management, save normally and quit the game fully. Use F12 only if the old build has that shortcut.
2. Back up the native save and the entire old mod folder outside UE4SS/Mods.
3. Remove or disable `ProductionScheduler` or `ProductionLimitsDiagnostic` and its `mods.txt` entry. Never run two versions simultaneously.
4. Install the new folder as described above.
5. Copy existing `.json`, `.json.bak` and `.json.tmp` files from the old `Saves` directory into `DynastyProductionManager/Saves`. Keep the new `README.txt` marker. Do not copy old scripts.
6. Restart and load the matching save. Verify targets, reserves, priorities and seasonal settings before saving again.

The public version number starts at 0.9.0; this is a newer build than the private 0.16.0, not a downgrade. The sidecar schema remains version 2. Version 1 sidecars from earlier development builds can be read and migrated, dropping only obsolete uninstall baselines. No automatic cross-folder migration is attempted. Keep old backups if downgrading.

## Future updates and removal

When updating, preserve `Saves` and replace the scripts with the release contents while the game is closed. Quit before removing or disabling the mod. The last native production settings in the game save remain in effect. You can manually change them in the original UI. The mod does not edit native save files directly.
