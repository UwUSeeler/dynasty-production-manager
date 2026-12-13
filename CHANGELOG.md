# Changelog

## 0.9.0 — Public beta

First public release, based on the private Production Scheduler 0.16.0 development build.

- Stock targets, sales reserves, four priority tiers, seasonal settings and compatible-building copy/paste.
- Native management UI, improved status text and modifier-key step sizes.
- Modular Lua runtime, pure planner, event-based inventory updates with timed safety checks, automatic JSON persistence and recovery backups.
- Renamed mod folder, log prefix and internal identifiers to Dynasty Production Manager; public version numbering starts at 0.9.0.
- Reserve-crossing notifications are DEBUG instead of WARN, without misleading source-attribution wording.
- Removed development-only function-key controls in the underlying refactor; no restoration of historic production values on uninstall.
- Added public documentation, offline tests and release packaging.

Multiplayer is deferred. This is a beta, not a claim of full game-version compatibility.
