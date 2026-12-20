## Current State
- In Progress (NOT merged / NOT pushed): PR-21 + PR-22 (`feat/pr-21-zone3-4-rebuild`, local commits `3048954`/`f3e9cbf`, Studio v34, PlaceId `117241834947833`)
- Done so far: 6-zone parity (`PvEGuardService` 18 guards + 3 bosses, `CraterGuard` `HoverY=0.8`/`MinX=±215`, X-lane grab filter; `RelicSpawnerService` Zone 3 relay & Zone 4 3-tier spawns; `GlobalEventService` `-3120`/`-3132`; `GameConfig` Meteor text), split `TerrainDeck` walls (`+108..-3406`), 4 Zone 3 `ChasmEscapeRamps`, visual subtraction (`-1,788` clutter parts, `World` `4969->3206`, removed 5 `ZoneArch_*` + `ParkArch`/`CanyonArch` + neon micro-rings, added `ZoneThresholds`, fixed Forge sign)
- Verified by: `rojo build` (0 errors), LF parity + `--!native` intact, Edit Raycast (`TOTAL_FAILS=0`, 18/18 guard tracks clear), Playtest (`0` errors, `18` guards / `3` bosses / `23` pulse / `8` sweeper / `8` rotator, `39/39` `LaunchVelocity` pads)
- Key files: `PvEGuardService.luau`, `RelicSpawnerService.luau`, `GlobalEventService.luau`, `GameConfig.luau`

## Next Step
- Target: Continue iterating/polishing `feat/pr-21-zone3-4-rebuild` (Studio v34) per user's new feedback before pushing/merging; DO NOT start PR-23 or `git push` until user explicitly approves this PR
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
