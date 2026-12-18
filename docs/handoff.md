## Current State
- Completed: PR-20 (`feat/pr-20-six-zone-infra-zone1-2-rebuild`, Studio v25) - 6-Zone `GameConfig.Zones`/`RelicConfig`/`MutationConfig`, 240s Day/10s Night, `Z=-3380` clamp, 10s single-pad starter restock, 3-level `CarryCapacity` (`$500/$3.5K/$18K`), Studio Zone 1-2 rebuild (`0..-960`), plus instant nearest-guard dispatch on grab (3.0s burst, no distance cap) & multi-guard stacking pursuit (`! CHASING THIEF !` + flank offset)
- Verified by: `rojo build default.project.json` (0 errors), Studio Edit parity + `--!native` intact, Edit Raycast (`FloorGrid=75/75`, `GuardTrackHits=0`, `JumpLandFails=0`), live Playtest (`0` errors, Test A empty=0 -> `StarterPad_6` instant `StarterRookie_1` at `279.0` studs -> `DropRelic`=0; Test B Zone2 instant `CanyonGuard_2` -> multi-chase `CanyonGuard_2 + CanyonGuard_1` `Tag=ON`)
- Key contracts / files: `GameConfig.luau`, `RelicConfig.luau`, `UpgradeConfig.luau`, `CarryAndHatchService.luau`, `RelicSpawnerService.luau`, `MovementAuthorityService.luau`, `PvEGuardService.luau`

## Next Step
- Target: Execute PR-21 (Zone 3 Sky Twin Bridges & Zone 4 Concentric Meteor Crater Studio rebuild `-960..-2160` + `PvEGuardService` Zone 1-4 routes/hazards + raycast & Playtest verification)
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
