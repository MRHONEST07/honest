## Current State
- Completed: PR-17 (`fix/pr-17-core-p0-stability`, Studio v16) — DataStore retry/Unsaved/SessionLock/parallel BindToClose, `hum.Died` drop relics, shield toggle/rearm cooldown, `ProcessReceipt` idempotency + `SaveMyLoot` guard, hatch `pcall` + leave flush, online spin reset, remote debounce/`NaN` guard, `ensureRemotes`
- Verified by: `rojo build default.project.json` (0 errors), Studio Playtest #1 & #2 (0 errors, `SessionLock` clean release, Reset drop, Shield non-reset, 3s De-Rust hatch, remote fuzz, `ProcessReceipt`/`SaveMyLoot`/`Unsaved`/200-ring invariants)
- Key contracts / files: `DataProfileService.luau`, `CarryAndHatchService.luau`, `ShieldAndRaidService.luau`, `MonetizationAndRewardsService.luau`, `GameBootstrap.server.luau`, `GameConfig.luau`

## Next Step
- Target: Execute PR-18 (gameplay & code slim-down: remove auction/Scrap/pity/AutoTurret, keep 3 gadgets Stun/Cloak/Grapple + steal gadget-ban & one-hit return, Meteor server-wide mutation boost, merge Analytics, clean docs) per `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
