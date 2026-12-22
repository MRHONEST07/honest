## Current State
- Branch: `feat/pr-23-pickup-mobile-polish` (branched from `origin/main` `2e3c08b` after PR #21 `666dcec` and PR #22 `2e3c08b` both merged into `main`; PR #23 targets `main`). **Studio Cloud PlaceVersion `v75` / TeamCreate Saved**, PlaceId `117241834947833`.
- **Active Architecture Spec**: [`docs/v2-tsunami-redesign.md`](v2-tsunami-redesign.md) — **v2.0「海啸发牌」重构定稿 (Steps 0, 1, 2 + PR #22 + PR #23 COMPLETED)**.
- **Completed in PR #23 (synced Disk ↔ Studio Edit DataModel & Cloud `v75`)**:
  - **Dedicated `RelicPickup` Audio Cue & Rarity-Tinted VFX**:
    - `AudioConfig.luau`: added `AudioConfig.Cues.RelicPickup` (reusing verified `rbxassetid://87663626769514`, `Volume=0.48`, `PlaybackSpeed=1.18`, `PitchJitter=0.07`, `Cooldown=0.10`) + `VFXToCue.RelicPickup = "RelicPickup"` (exact `11` unique asset IDs preserved, zero invented IDs).
    - `CarryAndHatchService.luau`: switched zero-arg `"GrappleZip"` → `FireVFX(player, "RelicPickup", grabPos, rarity)` (non-`Secret`/`Mythic` grabs; `GrappleZip` is now exclusively used by `RaidAndGadgetService.luau:423`).
    - `VFXAndGuideController.client.luau`: nil-safe `RelicPickup` handler using precomputed `RELIC_PICKUP_STYLES` + capped `spawnBurstRing` / `spawnParticlePop` (`Common` mint, `Rare` cyan, `Epic` violet, `Legendary` gold); deduped `OnboardingSync` `step==2` double-pop (`0.45s`); smoothly lerped `currentGuideRingY` across elevation changes.
  - **`SafeAvenue` / `FallbackSpawn` Framing Polish (`Workspace.World.SafeAvenue.PR23_Polish`, v75)**:
    - Widened center gateway by moving `FrontierPylon_0` + `PylonRing` `(0,*,0) → (-42,*,0)` with non-colliding shadowless symmetric twins at `(+42,*,0)` (`MaterialVariant` matched: `BrushedSciFiArmorMetal`); anchored overhead `WorldSign` (`EGG & RELIC HUNT ZONE`) at `X=0, Y=18.5`.
    - Relocated `CentralAbyssPlaza.GlobalLeaderboardBoard` → `(-11.8, 6.5, 5.0)` yaw `+22°` (`ALL_10_RAYS=CLEAR`, `PR22_POLISH_PARTS_INTACT=160`).
- **Previous Baselines — PR #22 (`2e3c08b`, Cloud `v73`) / Step 2 (`7eb88ae`, Cloud `v68`) / Step 1 (`84404bf` + `838d943`, Cloud `v67`) / Step 0 (`eee47d3`, Cloud `v53`)**:
  - 6 zone landmarks + 10 lime-emerald safe shelters (`PR22_Polish` 160 parts + 4 non-shadow `SurfaceLight`s), `BountyPriceTag` HUD clearance, audio mix & cooldowns, pure Day/Night ambiance (`NightLockdownWall`/`ReturnChute`/`StealBGM` removed), 1600-stud 6-zone staircase, `Zone6GiantHoloEgg`, responsive mobile HUD, `Neon Bounty`.
- **Verified by**:
  - `rojo build default.project.json -o _verify.rbxl` (`ROJO_EXIT=0`, `VERIFY_SIZE=166938`, deleted); byte-exact DJB2 LF-normalized sync verified across all 5 scripts (`AudioConfig`, `AudioController`, `VFXAndGuideController`, `BountyService`, `CarryAndHatchService`).
  - Redlines intact: `--!native` line 1 on `BaseIncomeService`, `PvEGuardService`, `BlackMarketService`; `PvEGuardService.GetSummary()=1`; `GameConfig` `GP=6, DP=4` (`SummonMeteor` removed); `TsunamiConfig.Shelters` untouched; `PR22_Polish=160`.
  - Playtest regression (`v75`, **`0` Lua errors / `0` warnings**, **`60.0 FPS`**, `avgMs=16.66, medianMs=16.73, p95Ms=19.59`, `ViewportSize=1332.8×548`): `GameAudio=19` (`RelicPickup` `1.18x/0.48`, `StealBGM` gone, `DayBGM` playing), live `RelicPickup` E2E (`sawPlay=true, maxTimePos=0.104, hadBurstRing=true, hadPopAnchor=true, leaksAfterDecay=0`), multi-wave (`Aqua` + `Void`), pure Day/Night (`ClockTime 14→20.5`, `NightLockdownWall=false`).
  - Galaxy A06 `800×360` HUD math audit: `UIScale=0.50`, `clipping_800x360=[]`, `overlaps_800x360=[]`, `inset302_check=[]`.
  - Visual captures: `PR23_FallbackSpawn_View`, `PR23_Base6_Doorway`, `PR23_Base7_Doorway`, `PR23_Client_Spawn` verified clean (note: Studio 3D capture hit a transient `#17171C` GPU blank glitch after `PR23_Client_Spawn`, so `RelicPickup` pop was verified functionally via `ChildAdded` + `Debris` decay rather than screenshot pixels).
  - Cloud save: `save_place` → **TeamCreate `v75`**.
- **Key files**: `GameConfig.luau`, `TsunamiConfig.luau`, `AudioConfig.luau`, `AudioController.client.luau`, `VFXAndGuideController.client.luau`, `BountyService.luau`, `CarryAndHatchService.luau`, `RelicSpawnerService.luau`, `PvEGuardService.luau`, `WorldCycleService.luau`, `MovementAuthorityService.luau`, `RaidAndGadgetService.luau`, `GameBootstrap.server.luau`, `HUD/UIKit.luau`, `HUDController.client.luau`.

## Next Step
- **PR #23 (`feat/pr-23-pickup-mobile-polish`) is COMPLETE & saved to Cloud `v75` — ready for review/merge!**
- Open items:
  1. Review & merge PR #23 (`feat/pr-23-pickup-mobile-polish` → `main`) once approved by user (PR #21 `666dcec` & PR #22 `2e3c08b` are already merged into `main`).
  2. Manual Galaxy A06 physical-device & multiplayer end-to-end playtest (and optional `RelicPickup` live visual check after refreshing Studio GPU viewport) before publishing live build.
  3. Optional follow-ups: low-angle (`y=10`) `ShelterSign` offset tweak if needed; live player retention / wave cadence balancing.
- **Must NOT touch**: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`), `PvEGuardService.GetSummary()`, `GameConfig.GamePasses` (6) / `GameConfig.DevProducts` (4: `SaveMyLoot`, `ShieldExtend`, `ServerLuck2x`, `ShieldBreaker`; keep `SummonMeteor` removed).
