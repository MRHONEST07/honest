## Current State
- Completed: PR-20 (`feat/pr-20-six-zone-infra-zone1-2-rebuild`, Studio v22) - 6-Zone `GameConfig.Zones`/`RelicConfig`/`MutationConfig`, 240s Day/10s Night, `Z=-3380` clamp, 10s single-pad starter restock, 3-level `CarryCapacity` (`$500/$3.5K/$18K` + `DualCarry` migration), Studio Zone 1 (`0..-380`) & Zone 2 (`-380..-960`) rebuild with `-360` Zone 3-4 shift & generalized `JumpBoostPads` wiring
- Verified by: `rojo build default.project.json` (0 errors), 14-script Studio Edit parity + `--!native` intact, Edit Raycast (`FloorGrid=75/75`, `GuardTrackHits=0`, `JumpLandFails=0`), Edit/Client screenshots, live Playtest (`0` errors, HUD `3:30/3:12`, `Hazards=12G+2B`, `Relics=100`, 10s starter restock & `Z=-3380` clamp passed)
- Key contracts / files: `GameConfig.luau`, `RelicConfig.luau`, `UpgradeConfig.luau`, `RelicSpawnerService.luau`, `MovementAuthorityService.luau`, `PvEGuardService.luau`

## Next Step
- Target: Execute PR-21 (Zone 3 Sky Twin Bridges & Zone 4 Concentric Meteor Crater Studio rebuild `-960..-2160` + `PvEGuardService` Zone 1-4 routes/hazards + raycast & Playtest verification)
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
