# Dynasty Production Manager

**Stock-based production and sales management for Medieval Dynasty.**

[![Version](https://img.shields.io/badge/version-0.9.0%20beta-orange)](#release-status)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

Spend less time adjusting production intensities. Tell your villagers how many items you want to keep in storage, rather than calculating how many they should produce per day.

For example, set a target of 20 stone axes. Production runs when the village has fewer than 20 and pauses when the target is reached. For market stalls, set a reserve of 10 axes to sell surplus stock instead.

## Features

- **Stock targets:** Automatically manage native production intensity based on village stock.
- **Sales reserves:** Sell surplus goods through native market stalls.
- **Four priority levels:** P1 is highest; eligible assignments in the highest available tier share the building's intensity.
- **Seasonal management:** Separate settings for all four seasons when seasonal management is enabled.
- **Copy & paste:** Transfer assignments, targets/reserves, priorities and seasonal settings between compatible buildings.
- **Native management UI:** Work directly in the game's existing menus, with status messages explaining why an assignment is waiting.
- **Automatic persistence:** Settings are stored alongside the mod, linked to the native save identity.
- **Mostly event-driven:** Inventory events drive updates, with bounded timed checks for reconciliation and retries.

The mod uses the game's own production and trade systems. It does not generate free resources, bypass crafting requirements or increase the game's maximum production intensity.

## Release status

**0.9.0 — public beta.** The underlying features have been tested in single-player during development. This renamed distribution needs a final in-game check. Back up your game saves before installing. Multiplayer is not supported or validated yet.

| Component | Tested development environment |
| --- | --- |
| Medieval Dynasty | 2.7.0.5 |
| Unreal Engine | 4.27 |
| UE4SS | 4.0.0, Git SHA `30afe5ff` |
| Platform | Steam / Windows |
| Single-player | Tested in development |
| Multiplayer, other storefronts | Not validated |

## Installation

1. Install a compatible [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) build. The tested build is listed above.
2. Download `DynastyProductionManager-v0.9.0.zip` from this repository's **Releases** section (not the automatic source-code ZIP).
3. Extract `DynastyProductionManager` into the UE4SS `Mods` directory, keeping `Scripts`, `Saves` and `enabled.txt` intact.
4. Start the game, load a save and allow initial building discovery to finish.

See [installation and migration](docs/INSTALLATION.md) for directory examples and upgrading from development builds.

## Controls

| Control | Action |
| --- | --- |
| Native Edit Assignments | Add or remove recipes using the game's controls |
| F | Enter/leave target or reserve editing as indicated by the UI |
| A / D | Decrease / increase by 1 |
| Shift + A / D | Decrease / increase by 10 |
| Ctrl + A / D | Decrease / increase by 100 |
| P | Cycle priority P1–P4 |
| Copy Settings / Paste Settings | Click to copy or replace compatible building settings |

A reserve of zero permits selling all available stock. Copy/paste uses an in-memory clipboard and skips unavailable recipes; it does not transfer workers, inventory or production progress. Save the game normally to preserve native assignments and seasonal mode.

## Limitations

- Stock targets and reserves are not absolute caps: in-flight crafting, native batched sales and other inventory changes can cross them.
- Multiplayer and other storefronts have not been validated. Mods changing the same production/UI functions may conflict.
- Native UE4SS crashes cannot be caught reliably by Lua. Game updates may break reflected functions.
- Restart the game when switching saves or worlds. Back up both native saves and the mod's `Saves` folder.
- Removing the mod leaves the last native settings saved by the game; it does not restore old intensities.

See [troubleshooting](docs/TROUBLESHOOTING.md), [architecture](docs/ARCHITECTURE.md), [changelog](CHANGELOG.md) and [contributing](CONTRIBUTING.md).

## License

[MIT](LICENSE). Unofficial fan-made mod; not affiliated with the developers or publishers of Medieval Dynasty. UE4SS and game files are not included.
