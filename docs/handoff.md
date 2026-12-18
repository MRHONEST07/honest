## Current State
- Completed: PR-19 (`refactor/pr-19-pve-guards-hazards-slimdown`, Studio v21) - slimmed `PvEGuardService` (673 -> 419 lines) to 12 pure-time-function `Lerp + pingpong` guards (0.5s turnaround red/amber flash) + 2 Bosses, 20Hz Heartbeat throttle, merged 8 hazard types into 3 unified classes (Pulse/Sweeper/Rotator) with local-space overlap checks, removed deprecated Zone 3 `BridgeSweepers`, and preserved `Dropped=true` relics across `RelicSpawnerService.RestockAllZonesForNewDay()`
- Verified by: `rojo build default.project.json` (0 errors, ASCII-only, `--!native` intact), Studio Edit parity check (`PvELen=23000`, `BridgeSweepers=nil`), live Studio Playtest (0 console errors, `RuntimeHazards=14`, `Pulse=13`, `Sweeper=4`, `Rotator=6`, turnaround flash, stationary `PulseLaser_1`/`CraterGeyser_3` kills, `StarterRookie_1` kill, `RestockTotal=89` preserving dropped relic)
- Key contracts / files: `PvEGuardService.luau`, `RelicSpawnerService.luau`

## Next Step
- Target: Execute PR-20 (Zone 1 & Zone 2 map rebuild in Studio + raycast/screenshot verification + 10s starter pad restock + multi-level `CarryCapacity` upgrade ladder) per `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
