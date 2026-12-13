# Dynasty Production Manager

**Stock-based production and sales management for Medieval Dynasty.**

[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Downloads](https://img.shields.io/github/downloads/UwUSeeler/dynasty-production-manager/total)](https://github.com/UwUSeeler/dynasty-production-manager/releases)
[![Download latest version](https://img.shields.io/github/v/release/UwUSeeler/dynasty-production-manager?label=Download&color=brightgreen&style=flat)](https://github.com/UwUSeeler/dynasty-production-manager/releases/latest/download/DynastyProductionManager.zip)

Spend less time adjusting production intensities and more time building your dynasty. Instead of calculating how many items your villagers should produce per day, simply set how many items you want to keep in storage. The mod automatically adjusts production and sales using the game's native mechanics.

![Stock-based production management](docs/images/production.gif)

## Features

- **Stock targets:** Keep a desired amount of each item in storage. Production resumes when stock falls below the target and pauses when it is reached.
- **Sales reserves:** Automatically sell surplus goods at market stalls while keeping supplies for your village. A reserve of zero allows all available stock to be sold.
- **Priorities:** Use four priority levels (P1–P4) to produce or sell the most important items first.
- **Seasonal settings:** Set individual targets, reserves and priorities for each season.
- **Copy & paste:** Transfer settings between compatible buildings.
- **Native UI and automatic saving:** Manage everything through the existing in-game menus. Settings are saved and restored automatically.

The mod does not create free items, bypass crafting requirements or increase production speed beyond the game's normal limits.

## Clearer production and sales statuses

The vanilla management menu does not always make it obvious why production has stopped. The mod makes it easier to distinguish between a reached stock target, a lower-priority assignment and missing supplies.

| Status | Meaning |
| --- | --- |
| **Producing / Selling** | The assignment is actively running. |
| **Target reached** | Enough items are in stock. |
| **Reserve reached** | No surplus is available to sell. |
| **Waiting for P1 / P2 / P3** | Higher-priority assignments are being handled first. |
| **Missing resources / tools** | Required materials or tools are unavailable. |
| **No workers / animals** | Required workers or animals are unavailable. |

Native error messages and status colors are preserved.

![Production priorities and assignment statuses](docs/images/priorities.png)

## Installation

1. Download and install the latest **UE4SS 4.x** build from the [official UE4SS releases page](https://github.com/UE4SS-RE/RE-UE4SS/releases).
2. Download the newest available `DynastyProductionManager.zip` from the [mod releases page](https://github.com/UwUSeeler/dynasty-production-manager/releases), not the source-code archive.
3. With the game closed, extract the `DynastyProductionManager` folder into your UE4SS `Mods` directory:

   ```text
   Mods/
   └── DynastyProductionManager/
       ├── enabled.txt
       ├── Scripts/
       │   └── main.lua
       └── Saves/
   ```

4. Start the game, load your save and open the management menu.

If your UE4SS installation uses `mods.txt` to enable mods, set `DynastyProductionManager : 1`.

Back up your game saves before installing. When updating, close the game and replace the mod files, keeping the `Saves` folder.

## Compatibility

- Tested in single-player on Windows (Steam), with Medieval Dynasty 2.7.0.5 and UE4SS 4.0.0 (`30afe5ff`). Multiplayer is not currently supported.
- Stock targets and sales reserves are not hard limits: ongoing production, batched sales and other inventory changes may cross them.
- Other mods affecting production, trading or the management UI may conflict. Game and UE4SS updates may affect compatibility.
- Restart the game when switching saves or worlds.
- Uninstalling the mod leaves the last saved native production settings in place.

## License

[MIT](LICENSE). Unofficial fan-made mod, not affiliated with the developers or publishers of Medieval Dynasty.
