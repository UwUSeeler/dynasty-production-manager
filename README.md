# Dynasty Production Manager

**Stock-based production and sales management for Medieval Dynasty.**

[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Downloads](https://img.shields.io/github/downloads/UwUSeeler/dynasty-production-manager/total)](https://github.com/UwUSeeler/dynasty-production-manager/releases)

Spend less time adjusting production intensities and more time building your dynasty.

Instead of calculating how many items your villagers should produce per day, simply specify how many items you want to keep in storage. Dynasty Production Manager automatically adjusts production based on your village's stock and priorities.

## Features

- **Stock-based production:** Set a target stock for each assignment. Production starts when more items are needed and pauses when the target is reached.
- **Automatic surplus sales:** Set a stock reserve for each market stall assignment to sell surplus goods while keeping supplies for your village.
- **Production and sales priorities:** Use four priority levels (P1–P4) to determine which eligible assignments are handled first.
- **Seasonal management:** Configure individual targets, reserves and priorities for each season when seasonal management is enabled.
- **Copy & paste settings:** Transfer assignments and their settings between compatible buildings without configuring everything again.
- **Improved assignment statuses:** See why an assignment is running, waiting or unable to continue.
- **Native UI integration:** Manage everything directly through the existing in-game management menus.
- **Automatic saving:** Your settings are saved automatically and restored when loading the corresponding game save.

The mod uses the game's native production and trading systems. It does not generate free resources, bypass crafting requirements or increase the game's maximum production intensity.

## How it works

For example, set a target of **20 stone axes** in a smithy. Your villagers produce axes when the village has fewer than 20 and pause that assignment once the target is reached.

At a market stall, set a sales reserve of **10 stone axes**. The stall sells surplus axes when the stock exceeds 10 and stops selling them when the reserve is reached. A reserve of zero allows all available stock to be sold.

Priorities allow essential supplies to take precedence over less important goods. Eligible assignments in the highest available priority tier share the building's production or sales intensity.

## Clearer production and sales statuses

The vanilla management interface does not always make it obvious why an assignment is paused. Dynasty Production Manager makes these reasons easier to understand, so you can distinguish between a completed stock target, a higher-priority assignment and an actual production problem.

| Status | Meaning |
| --- | --- |
| **Producing** | The assignment is actively producing goods. |
| **Selling** | The market stall is actively selling goods. |
| **Target reached** | The desired stock level has been reached. No additional production is currently needed. |
| **Reserve reached** | The available stock is at or below the sales reserve. There is no surplus to sell. |
| **Waiting for P1 / P2 / P3** | Eligible assignments with a higher priority are being handled first. |
| **Missing resources** | The required resources are unavailable. |
| **Missing tools** | The required tools are unavailable. |
| **No workers** | No workers are available for production. |
| **No animals** | The animals required for the assignment are unavailable. |
| **Paused** | The assignment is paused for another reason. |

Native error messages and status colors are preserved. The mod uses the actual game state to display whether an assignment is running, rather than assuming that a demand for items means production has started.

## Installation

1. Download the latest available **UE4SS 4.x** build from the [official UE4SS releases page](https://github.com/UE4SS-RE/RE-UE4SS/releases) and install it according to the UE4SS instructions. If a newer build causes issues, refer to the tested configuration in the installation guide.
2. Download the newest available `DynastyProductionManager-v*.zip` mod archive from the [Dynasty Production Manager releases page](https://github.com/UwUSeeler/dynasty-production-manager/releases). Do not download the automatically generated source-code archives.
3. With the game closed, extract the `DynastyProductionManager` folder into your UE4SS `Mods` directory.
4. Make sure the folder structure looks like this:

   ```text
   Mods/
   └── DynastyProductionManager/
       ├── enabled.txt
       ├── Scripts/
       │   └── main.lua
       └── Saves/
   ```

5. Start Medieval Dynasty, load your save and open the management menu after the mod has initialized.

Back up your game saves before installing. When updating the mod, close the game and preserve the `Saves` folder to keep your existing production settings.

For detailed instructions, tested versions and upgrading from previous development builds, see the [installation guide](docs/INSTALLATION.md).

## Compatibility and limitations

- Single-player on Windows (Steam) has been tested. Multiplayer is not currently supported; other storefronts have not been validated.
- Stock targets and sales reserves are not absolute limits. In-progress crafting, native batched sales and other inventory changes may cause stock to cross the configured thresholds.
- Other mods that modify production, trading or the same management interface may conflict. Game and UE4SS updates may also affect compatibility.
- Restart the game when switching saves or worlds.
- Removing the mod leaves the last native production settings saved by the game in place. These can be adjusted manually after removal.

## Documentation and feedback

- [Installation and updates](docs/INSTALLATION.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Changelog](CHANGELOG.md)
- [Contributing](CONTRIBUTING.md)

Found a bug or have a suggestion? Please use the [GitHub Issues](https://github.com/UwUSeeler/dynasty-production-manager/issues) page. Include the relevant game, UE4SS and mod versions when reporting a problem.

## License

[MIT](LICENSE). Dynasty Production Manager is an unofficial fan-made mod and is not affiliated with the developers or publishers of Medieval Dynasty. UE4SS and game files are not included.
