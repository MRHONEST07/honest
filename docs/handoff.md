## Current State
- Completed: PR-21 + PR-22 + 6-Zone Visual Subtraction (`feat/pr-21-zone3-4-rebuild`, Studio v34) - synced 6-zone `PvEGuardService` (18 guards + 3 bosses, `CraterGuard_1..4` `HoverY=0.8`/`MinX=±215`, X-lane grab filter), `RelicSpawnerService` (Zone 3 relay & Zone 4 3-tier spawns), `GlobalEventService` (`-3120`/`-3132`), `GameConfig` Meteor text; split `TerrainDeck` walls (`+108..-3406`), added 4 Zone 3 `ChasmEscapeRamps`; stripped `1,788` visual clutter parts (`World` `4969->3206`, removed all 5 `ZoneArch_*`, `ParkArch`/`CanyonArch`, neon micro-rings/spires/suspension cables), added clean low `ZoneThresholds` (25 parts), fixed stale Forge `"10-PITY"` sign
- Verified by: `rojo build default.project.json` (0 errors), Studio Edit LF parity + `--!native` intact, Edit Raycast (`TOTAL_FAILS=0`, Hazards `23/8/8`, BorderWalls `14/14`, Seams `5/5`, `ChasmEscapeRamps` `20/20`, Zone4 3-tier `12/12`, GuardTracks `18/18` 0 blockers), Playtest (`0` errors, `18` guards / `3` bosses / `23` pulse / `8` sweeper / `8` rotator, `39/39` `LaunchVelocity` pads, `Starter=12, Z1=26, Z2=30, Z3=16, Z4=16, Z5=18, Z6=16`)
- Key contracts / files: `PvEGuardService.luau`, `RelicSpawnerService.luau`, `GlobalEventService.luau`, `GameConfig.luau`

## Next Step
- Target: Execute PR-23 (minimal responsive HUD, offline income popup, zone/next-goal bar, combo audio, Epic+ hatch reveal, remove client per-frame polling)
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
