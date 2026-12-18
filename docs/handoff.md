## Current State
- Completed: PR-18 (`refactor/pr-18-gameplay-code-slimdown`, Studio v19) - removed Black Market auction/MemoryStore (deterministic 15m HotList + instant sell), removed Scrap/FusionPity/AutoTurret (25% Cash Insurance), kept 3 gadgets (Stun/Cloak/Grapple) + stolen-carry gadget ban & one-hit return + raid tracker, Meteor server-wide Cosmic/DarkMatter scan boost + event-driven sync, merged `Analytics.luau`, cleaned docs & ASCII-only `src/`
- Verified by: `rojo build default.project.json` (0 errors), Studio Edit parity check (31 scripts, `--!native` intact), live Studio Playtest (0 console errors, Server & Client invariants, all 7 panels + `SummonMeteor` 2 Zone 4 drops)
- Key contracts / files: `Analytics.luau`, `GameConfig.luau`, `UpgradeConfig.luau`, `MutationConfig.luau`, `BlackMarketService.luau`, `CarryAndHatchService.luau`, `GadgetService.luau`, `GlobalEventService.luau`, `HUDController.client.luau`

## Next Step
- Target: Execute PR-19 (`PvEGuardService` slim-down: 12 pure-time-function `Lerp + pingpong` guards + 2 Bosses, 20Hz throttle, overlap checks for static pulse lasers/geysers, merge 8 hazard types into 3, skip `Dropped` relics on night restock) per `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
