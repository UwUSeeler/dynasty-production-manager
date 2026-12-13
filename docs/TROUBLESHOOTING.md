# Troubleshooting

- **No modified UI:** Check the directory layout, `enabled.txt`, `mods.txt`, the UE4SS log and the tested version. Ensure old builds and other conflicting production mods are disabled.
- **No settings after upgrade:** Verify that the matching sidecar files were copied from the old `Saves` directory; do not rename individual sidecars. Keep backups. Corrupted settings can prevent initialization as a safety measure.
- **Production does not change immediately:** Check stock, priority, seasonal assignment, workers, tools and resources. Acquired-input protection and native production intervals can delay changes.
- **Sales reserve crossed:** Native batch sales and other inventory users can cross a reserve. The scheduler requests an urgent stop; the DEBUG message is informational and does not identify which actor removed stock.
- **After changing worlds:** Restart the game fully. A world unload can stop the scheduler to prevent cross-save writes.
- **Crash or repeated native failures:** Restart, reproduce with a separate save, and report the game build, UE4SS version/SHA, mod version, steps, and relevant UE4SS.log excerpts. Native UE4SS crashes are not handled by Lua `pcall`.

For diagnostics, change `LOG_LEVEL` to `DEBUG` in `Scripts/ps_config.lua` with the game closed. Restore `INFO` for normal play. Repeated warnings and errors are rate-limited. Never publicly upload full dumps, game binaries or unredacted logs/save data. Review paths, player identifiers and other private information before sharing.
