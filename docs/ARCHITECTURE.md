# Dynasty Production Manager — Architecture

The game remains authoritative for production, trade, assignments and inventory.
The mod owns target stock, sales reserves and priority groups. It calculates
intensities from snapshots, applies them through the existing native methods,
and verifies the resulting slot and seasonal totals.

## Module layout

| Module | Responsibility |
| --- | --- |
| `main.lua` | Entry point only |
| `ps_runtime.lua` | Composition root and per-instance runtime context |
| `ps_config.lua` | Timing policy, target bounds and log level |
| `core/registry.lua` | Building lookup, assignment membership, per-season groups |
| `core/planner.lua` | Pure Lua priority and reserve calculation; explicit inputs |
| `core/production.lua` | Snapshot collection, planning orchestration, bounded discovery |
| `core/events.lua` | Inventory reverse index, native event intake, calendar reconciliation |
| `core/scheduler.lua` | One work queue, deadlines, lifecycle, error isolation |
| `core/persistence.lua` | Save identities, schema, disk backup/recovery, native save hooks |
| `game/adapter.lua` | Unreal reflection fields, inventory counts, slot reads, native writes, verification |
| `ui/management.lua` | Page and selection detection, row layout, input, event dispatch, header refresh |
| `ui/status.lua` | Status and row rendering |
| `ui/footer.lua` | Native priority hint, keycap layout and styling |
| `ui/clipboard.lua` | Data-only clipboard, recipe compatibility, paste transaction and rollback |
| `ui/clipboard_widgets.lua` | Copy/Paste UI and native click routing |
| `utils/json.lua` | Strict sidecar JSON codec |
| `utils/logger.lua` | DEBUG, INFO, WARN, ERROR and bounded duplicate suppression |

## Data and execution flow

1. Discover player-owned, authoritative, completed buildings, one building class
   at a time. Stable game building IDs identify saved settings. Native addresses
   are runtime lookup keys, validated against world, object, class and ID before
   writing. A single selected UI building is no longer a shared scheduler input.
2. Inventory hooks enqueue plain item IDs. The reverse index identifies affected
   buildings; stock queries and planning happen later on the game thread. Native
   assignment and seasonal-mode RPC hooks enqueue the affected building and UI
   verification. Scheduler-originated assignment writes are not re-enqueued.
3. Collect the current native slot snapshots and stock counts. `Planner.calculate`
   consumes plain Lua tables, season, mode, time, and retry policy. It allocates
   all available intensity to the highest eligible priority, divided evenly with
   deterministic rounding. Sales and production use opposite strict thresholds.
   Per-building retry/block-reason state is explicit. No Unreal calls are made
   inside the planner. The planner intentionally mutates that state, not the
   input slot tables or another building's configuration.
4. Apply only changed intensities; decrease before increase, check the 100% limit
   in each season, and read native values back. Acquired-input protection defers
   unsafe transitions. A failed operation is isolated to the affected building
   when possible. Clipboard rollback and emergency market-stop remain.
5. Update item watches and UI snapshots; refresh visible rows on native events.
   UI callbacks and production work are coordinated by guards and the queue.
   Widgets are valid only for the current page; native UI overrides are restored
   when leaving that page. Native control delegates are left intact; mod-owned
   click widgets use their existing verified delegate binding.
6. Persist plain configuration, with native assignments and actual intensities
   still belonging to the game save. Save changes are debounced and native save
   success creates/updates the corresponding sidecar. Older schema v1 records
   are validated for configuration and migrated to v2 without obsolete uninstall
   baselines. Use backups if downgrading. Never load a sidecar as Lua code.

## Scheduling policy

| Work | Trigger / interval |
| --- | --- |
| Queue pump | 250 ms; idle ticks inspect flags, queue and Lua deadlines only |
| Startup readiness | Once per second until three successful readiness checks |
| Inventory changes | Native events; coalesced item IDs, only watched outputs |
| Native assignment or seasonal change | Server RPC hooks + UI assignment events |
| Building discovery | Initial (one class / 500 ms), change events, daily reconciliation (one class / 1 s) |
| UI refresh | Native events and input, coalesced one-shot next-frame refresh |
| UI page fallback | Closed: 2 s; selected: 1 s; additionally before actual queued native work |
| Native assignment verification | On selection/assignment events and 5 s selected-page fallback |
| UI rendering fallback | Dirty page, missing hooks or warning; no unconditional periodic full repaint |
| Keycap layout | Single two-frame deferred measurement for a new hint |
| Calendar/storage safety | Native events + 5 s reconciliation; missing time manager lookup at most every 60 s |
| Normal production cooldown | 2 s per building; urgent market stops bypass cooldown |
| Active slot block probe | 10 s per building, only slots with active power, no inventory scan |
| Blocked recipe retry | 60 s |
| Acquired-input transition retry | 5 s |
| Save debounce / retry | 2 s / 5 s; immediate on successful native save or world unload attempt |

The queue is deliberately retained rather than installing a timer for every
item event. A bounded periodic fallback remains essential because reflected
function names do not establish that every native state change emits an event.
This is not a claim that UE4SS is thread-safe. Native callbacks and delayed Lua
processing remain dependent on UE4SS; a native access violation is not caught by
Lua `pcall`. No new networking or asynchronous worker layer is introduced.

## Design boundaries

Integration modules are explicit factories sharing one private runtime context.
This preserves the proven cross-callback UI wiring without placing mutable
state in `_G`. The planner, JSON codec, and logger are standalone modules; the
native integration modules still intentionally share context for hooks,
widget caches, registry and scheduling. This is a staged architectural cleanup,
not a rewrite into fully independent services. The existing native UI layouts
and reflected RPC/property names are intentionally preserved wherever possible.

`tests/` contains offline regression tests and an optional runner. Mocks test
allocation invariants, configuration migration and backup behavior, input,
status, clipboard rollback and click routing, event thresholds, and scheduler
idle work. They are never imported by the mod entry point. In-game verification
of hook delivery, module loading in UE4SS, widget behavior and actual
performance is still required. Test with a separate game save.

## Local tests and releases

From the repository root, with Python 3 and Lua 5.4 installed:

```sh
python tests/run_tests.py
python tools/build_release.py
```

For a new release, update `VERSION` in `Scripts/ps_config.lua` under the mod
folder and add the changelog entry. Run the tests and verify installation and
upgrades in game. Push a matching `vX.Y.Z` tag to trigger release packaging and
publication. Versions below 1.0.0 and tags with a pre-release suffix are marked
as pre-releases. The version-independent README does not need updating.

Keep the native save and the mod's `Saves` directory when testing upgrades.
For old private development builds, disable the old mod folder and copy its
sidecar JSON files (including backups) into the new mod's `Saves` directory.
Never run two builds at once. For diagnostics, set `LOG_LEVEL` to `DEBUG` in
`ps_config.lua` with the game closed; use `INFO` for normal play.
