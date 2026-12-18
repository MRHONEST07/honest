## Current State
- Completed: PR-19 (`refactor/pr-19-pve-guards-hazards-slimdown`, Studio v21) - slimmed `PvEGuardService` (673 -> 419 lines) to 12 pure-time-function `Lerp + pingpong` guards + 2 Bosses, 20Hz Heartbeat, 3 unified overlap hazard classes, `BridgeSweepers` removed, `Dropped=true` preserved on restock; locked 6-Zone 3,400-stud & 240s Day blueprint in `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`
- Verified by: `rojo build default.project.json` (0 errors), Studio Edit parity (`PvELen=23000`, `BridgeSweepers=nil`, `--!native` intact), live Playtest (0 errors, `RuntimeHazards=14`, `Pulse=13`, `Sweeper=4`, `Rotator=6`, `RestockTotal=89`)
- Key contracts / files: `PvEGuardService.luau`, `RelicSpawnerService.luau`, `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`

## Next Step
- Target: Execute PR-20 (6-Zone config & `Z=-3380` clamp + 240s Day/10s Night + Zone 1-2 Studio rebuild `0..-960` + 10s starter pad restock + multi-level `CarryCapacity` ladder) per `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
