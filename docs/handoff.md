## Current State
- In Progress (NOT merged / NOT pushed): `feat/pr-21-zone3-4-rebuild` (Studio v34, PlaceId `117241834947833`) — completed repo slim-down on top of PR-21/22 (`3048954`/`f3e9cbf`/`ed6d405`)
- Slim-down summary: pruned 10 merged local branches, removed obsolete `docs/AUDIT_AND_GAMEPLAY_DESIGN.md`, `docs/PARKED_FEATURES.md`, & `docs/concepts/*.jpg` (~1.3 MB), rewrote `README.md`, merged 16->12 server services (`WorldCycleService`, `ProgressionService`, `RaidAndGadgetService`) + 2->1 HUD panel module (`HUD/Panels.luau`), unified `ActionRequest` & shared helpers (`FireVFX`, `FireFloatingCash`, `AdvanceOnboarding`, `EnsureOwnBase`, `UIKit.GetClientBus`)
- Verified by: `rojo build` (0 errors), 0 dangling refs, 0 legacy strings, `--!native` intact on `BaseIncomeService`/`PvEGuardService`/`BlackMarketService`, `PvEGuardService.GetSummary` intact
- Key files: `GameBootstrap.server.luau`, `WorldCycleService.luau`, `ProgressionService.luau`, `RaidAndGadgetService.luau`, `HUD/Panels.luau`

## Next Step
- Target: Sync via Rojo into Studio (manually delete old removed ModuleScripts if not using full Rojo delete-sync: `DayNightService`, `GlobalEventService`, `UpgradeShopService`, `TreadmillService`, `ShieldAndRaidService`, `GadgetService`, `MarketForgePanels`, `ProgressionShopPanels`), then continue PR-21/22 polish before pushing/merging
- Must NOT touch: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`) or `GameConfig.GamePasses`/`DevProducts` keys
