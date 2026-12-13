# Contributing

Report bugs through Issues with reproducible steps and the exact game, UE4SS and mod versions. For changes, keep the native production rules and UI behavior intact unless intentionally changing a documented feature. Use English identifiers and explain non-obvious engine interactions in comments. Never add native game assets, personal save data, UE4SS binaries or dumps.

Run from the repository root with Python 3 and Lua 5.4 installed:

```sh
python tests/run_tests.py
find DynastyProductionManager/Scripts tests -name '*.lua' -print0 | xargs -0 -n1 luac5.4 -p
```

Offline tests mock UE4SS; native behavior needs in-game validation. See [architecture](docs/ARCHITECTURE.md). Contributions are under the repository MIT license; only submit material you have the right to license.

## Maintainer release procedure

Update `VERSION` in `DynastyProductionManager/Scripts/ps_config.lua`, README and changelog, run tests and test a clean install plus upgrade in game. Push a matching `vX.Y.Z` tag. The release workflow tests the tag, builds a clean install ZIP and creates a GitHub release. Versions below 1.0.0 and tags with pre-release suffixes are marked as pre-releases. No personal access token is required when the repository permits the workflow's `contents: write` permission.

To build locally: `python tools/build_release.py --tag v0.9.0`. Output goes to `dist/`.
