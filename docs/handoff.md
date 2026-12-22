## Current State
- Pushed on GitHub: `origin/feat/pr-21-zone3-4-rebuild` (PR open against `main`; NOT merged yet, **Studio Cloud PlaceVersion `v68` / TeamCreate Saved**, PlaceId `117241834947833`)
- **Active Architecture Spec**: [`docs/v2-tsunami-redesign.md`](v2-tsunami-redesign.md) — **v2.0「海啸发牌」重构定稿 (Steps 0, 1, 2 COMPLETED)**.
- **Completed in Step 2 (this session, synced Disk ↔ Studio Edit DataModel & Cloud `v68`)**:
  - **Pure Day/Night Lighting Ambiance**: removed `Workspace.World.SafeAvenue.NightLockdownWall` (+ `NightBanner`), legacy `GameConfig.GlobalEvents`, lockdown enforcement/kick-out loops, and `GrabRelicPrompt` lockdown check. Updated `DayDuration=180` / `NightDuration=90`. Rewrote `WorldCycleService.luau` to pure Tsunami Wave Director + smooth lighting ambiance (preserving `GlobalEventSync` payload for `ServerLuck2x` + `GoldBoostEndsAt` via new `RelicSpawnerService.GetMeteorBoostEndsAt()`). Added Studio-only `ProtoToggleNight` in `GameBootstrap.server.luau`.
  - **Mobile HUD Text Polish & Legacy Banner Cleanup**: removed dead hidden `centerPill`/`meteorPill`/`refreshTopCenterBanner` from `HUDController.client.luau`; updated `UIKit.MakeButton` (`MinTextSize=6`, left/right pad `5px`); widened `audioMuteBtn` (`58px`) & `leftRail` (`138px`); shortened tuner button to `BOUNTY +$ / DRONES`; surfaced `2x LUCK` / `GOLD BOOST!` tags directly on `TsunamiWavePill` idle subtext.
- **Completed in Step 1 (commits `84404bf` + `838d943`, Cloud `v67`)**:
  - **1600-stud 6-Zone Ascending Neon Staircase**: symmetric `TerrainDeck`, 6 colorful zones (`ZonePartsTotal=403`), `ZoneThresholds` (`floorY+30`), `6` `100+` stud landmarks (`Persistent`), **Zone 6 `Zone6GiantHoloEgg` (`Y=205`, hollow hoops + gold beam, live rotation)**, `10` forgiving shelters (`+3.5` XZ / `+4.0` Y-up), `68–70` live eggs, `7` NPC hazards; retired whitebox, portal gate, and **Zone 6 `ReturnChute`**; applied **Option 2 Stun Baton balance** (`Z >= -180` safe line, shelter stun immunity, max 1 dropped relic on wild hit).
  - **Low-End Mobile**: reverted `SLIM` → `Automatic`, added responsive `HudRoot` + `UIScale`.
- **Previous Baseline (Step 0, commit `eee47d3`, Cloud `v53`)**: 600-stud whitebox prototype + original `NEON BOUNTY`.
- **Verified by**:
  - `rojo build default.project.json -o _verify.rbxl` (`ROJO_EXIT=0`), `worldNightHits=0`, `StudioLockOrConfigHits=0`, `DISK_CHUTE_HITS=0`, `StudioChuteHits=0`, `FORWARD_REFS=0`, `--!native` intact on `BaseIncomeService`, `PvEGuardService`, `BlackMarketService`, `GetSummary()` intact, `GP=6, DP=4` (`SummonMeteor` removed).
  - Step 2 Playtest regression (`0` Lua errors, `0` warnings):
    - Pure Day/Night: `wallExists=false`, `beforeZ=-1465.0 -> nightZ=-1465.0` (no kick-out!), `dayClock=14.00 -> nightClock=19.18 -> dawnClock=15.07`.
    - Void Wave (clear of boss at `(45,45,-1398)`): `gotHit=true(Void/HeavySlam)`, `washDelta=+226.4` stud, `hp=100`.
    - Gold Meteor Wave (at `(45,45,-1398)`): `gotHit=true(Gold/DrownKO)`, `sawBoost=true` (`GOLD BOOST!` shown on `TsunamiWavePill`), safe respawn at Base `(-27.0, 3.0, 42.0)`, `relics=70`.
    - `SingularityOverlordBoss` live `BossShockwave`/`HazardHit` verified in Zone 6.
    - Economy/Shield/Bounty: `base=6 shield=false->true`; `bounty=0->6000(card=true, launder=true)->0(card=false)`; `LogEconomyEvent` fired.
    - Low-end `Samsung Galaxy A06` (`800×360`, `Step2_LowEnd_GalaxyA06_HUD_Fixed`): `SFX`, all 7 left nav labels (`UPGRADES..ROBUX SHOP`), all 6 `STUDIO WAVE TUNER` labels (`AQUA 48, VOID 74, GOLD 102, SPD: REAL, Z6 SUMMIT, BOUNTY +$ / DRONES`), top wave pill, and bottom hotbar ALL crisp & untruncated; unobstructed Zone 1–6 sightline. (Step 1 benchmark: `avgMs=16.76, medianMs=16.56, p95Ms=22.54, fps=59.7`.)
  - Cloud save: `save_place` → **TeamCreate `v68`**.
- **Key files**: `GameConfig.luau`, `TsunamiConfig.luau`, `AudioConfig.luau`, `RelicSpawnerService.luau`, `PvEGuardService.luau`, `WorldCycleService.luau`, `BountyService.luau`, `CarryAndHatchService.luau`, `MovementAuthorityService.luau`, `RaidAndGadgetService.luau`, `GameBootstrap.server.luau`, `VFXAndGuideController.client.luau`, `HUD/UIKit.luau`, `HUDController.client.luau`.

## Next Step
- **v2.0 Tsunami-Dealer Redesign (Steps 0, 1, 2) is COMPLETE & saved to Cloud `v68`!**
- Ready for:
  1. User manual multiplayer / end-to-end playtest in Roblox Studio (or publish test build).
  2. Push `feat/pr-21-zone3-4-rebuild` to GitHub & open PR into `main` when approved by user.
  3. Optional follow-ups: visual polish/art pass on landmarks, shelters, audio SFX tuning, or live player retention balancing.
- **Must NOT touch**: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`), `PvEGuardService.GetSummary()`, `GameConfig.GamePasses` (6) / `GameConfig.DevProducts` (4: `SaveMyLoot`, `ShieldExtend`, `ServerLuck2x`, `ShieldBreaker`; keep `SummonMeteor` removed).
