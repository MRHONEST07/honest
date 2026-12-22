## Current State
- Local branch: `feat/pr-22-polish` (based on `origin/feat/pr-21-zone3-4-rebuild` `75c8202`; **NOT pushed yet**; PR #21 remains `OPEN`/`CONFLICTING` against `origin/main` — do not touch `main` until resolved). **Studio Cloud PlaceVersion `v73` / TeamCreate Saved**, PlaceId `117241834947833`.
- **Active Architecture Spec**: [`docs/v2-tsunami-redesign.md`](v2-tsunami-redesign.md) — **v2.0「海啸发牌」重构定稿 (Steps 0, 1, 2 + PR #22 Visual/0–30s Polish COMPLETED)**.
- **Completed in PR #22 (commits `9c1c5d0` + final pre-PR commit, synced Disk ↔ Studio Edit DataModel & Cloud `v72`→`v73`)**:
  - **6 Zone Landmarks & 10 Safe Shelters Polish (`Workspace.World` `PR22_Polish`, v72→v73)**:
    - Added **160/160** decorative parts (`Anchored=true, CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false`), **4/4** `Shadows=false` `SurfaceLight`s (`Shelter_Z1_A, Z1_B, Z3_A, Z6_A`), `castShadow=-11` net (`SafeAvenue` flat strips + Zone 6 decor cleanup).
    - Seated Z1 `SunVane_1..4`, Z4 `PrismShard_1..4` + 8-point lotus collar, and Z5 `AnchorFinN/S` buttresses with zero floating gaps; upgraded Z6 Singularity Crown Portal framing around `Zone6GiantHoloEgg`.
    - Unified lime-emerald `SAFE_NEON` (`RGB(82,255,76)`) across all 10 shelters (high contrast vs cyan floors/pillars & Aqua/Void/Gold waves); trimmed fascia `<= canopyTop - 0.14`; lifted all 10 `ShelterSign.StudsOffset` `4.50→5.60`.
    - Relocated `CentralAbyssPlaza.GlobalLeaderboardBoard` `(0,6.5,15) → (16.8,6.5,15)` yaw `-50°` (all 6 `LB_RAY` checks `CLEAR`, `DataProfileService.luau:617` lookup intact); removed dead `SoundService.GameAudio.StealBGM` (`0` refs in `src/`, `18` AudioPlayers remain).
  - **0–30s Onboarding, Guide Beam, Wave VFX & Bounty Tag Clearance**:
    - `VFXAndGuideController.client.luau`: refined `Onboarding3DBeam` + reused `OnboardingGuideRing` (smooth lerp, proximity fade, `Active`-wave shelter priority using `workspace:GetServerTimeNow()`), `TsunamiEdgeGlow` border pulse/shelter green, `ImpactBanner` `UIScale` punch, harmonic shake + `FOV` tweens, `DrownKO` 4.0s failsafe, precomputed tables & capped pools (zero per-frame allocs).
    - `BountyService.luau`: `BountyPriceTag` `Size` `9.6×2.5→6.6×1.7`, `StudsOffset` `7.8→4.55`, `MaxDistance` `360→260` (clears `TsunamiWavePill` cleanly with zero overlap).
  - **Audio Mix, Cooldowns & First-Grab SFX**:
    - `AudioConfig.luau`: rebalanced all 18 cues (peak `0.68`, exact `18` `rbxassetid://` preserved, zero invented IDs), added optional `Cooldown` + `PitchJitter` tuning, mapped `OverdriveBoost → UpgradeBought`.
    - `AudioController.client.luau`: enforced per-cue `spec.Cooldown` (non-looping cues; `DayBGM` & existing throttles preserved).
    - `CarryAndHatchService.luau`: emits zero-arg `FireVFX(player, "GrappleZip")` on Common/Rare/Epic/Legendary relic grabs (reuses `SwishAction` `vol=0.46`, zero stray VFX parts).
- **Previous Baseline — Step 2 (`7eb88ae`, Cloud `v68`) / Step 1 (`84404bf` + `838d943`, Cloud `v67`) / Step 0 (`eee47d3`, Cloud `v53`)**:
  - Pure Day/Night lighting ambiance (`NightLockdownWall`/`ReturnChute` removed), 1600-stud 6-zone ascending neon staircase, 10 forgiving shelters, `Zone6GiantHoloEgg`, responsive mobile HUD, `Neon Bounty`.
- **Verified by**:
  - `rojo build default.project.json -o _verify.rbxl` (`ROJO_EXIT=0`, `VERIFY_SIZE=166277`, deleted); byte-exact DJB2 LF-normalized sync verified across all 5 modified scripts (`AudioConfig`, `AudioController`, `VFXAndGuideController`, `BountyService`, `CarryAndHatchService`).
  - Redlines intact: `--!native` line 1 on `BaseIncomeService`, `PvEGuardService`, `BlackMarketService`; `PvEGuardService.GetSummary()` intact; `GameConfig` `GP=6, DP=4` (`SummonMeteor` removed); `TsunamiConfig.Shelters` `mismatches=0`; sightline rays `X=-25,0,+25` CLEAR to `CrownBase`.
  - Playtest regression (`v73`, `ViewportSize=1332.8×548`, **`0` Lua errors / `0` warnings**): **`56.5 FPS`** (`avgMs=17.71, medianMs=17.62, p95Ms=21.08`; `v72` measured `59.6 FPS`), `GameAudio=18` (`StealBGM` gone, `DayBGM` playing), zero-arg `GrappleZip` (`sawPlaying=true, maxTimePos=0.086, workspaceDelta=0`), live `BountyPriceTag` (`$2.00K BOUNTY`) + `AQUA` wave (`0` overlap), live `Void` shelter cover & `Onboarding3DBeam` verified.
  - Cloud save: `save_place` → **TeamCreate `v73`**.
- **Key files**: `GameConfig.luau`, `TsunamiConfig.luau`, `AudioConfig.luau`, `AudioController.client.luau`, `VFXAndGuideController.client.luau`, `BountyService.luau`, `CarryAndHatchService.luau`, `RelicSpawnerService.luau`, `PvEGuardService.luau`, `WorldCycleService.luau`, `MovementAuthorityService.luau`, `RaidAndGadgetService.luau`, `GameBootstrap.server.luau`, `HUD/UIKit.luau`, `HUDController.client.luau`.

## Next Step
- **PR #22 (`feat/pr-22-polish`) is COMPLETE & saved to Cloud `v73` — ready for PR submission / PR #23!**
- Open items before/after next PR:
  1. Resolve PR #21 merge conflicts with `origin/main` (or stack PR #22 targeting `feat/pr-21-zone3-4-rebuild`), then push `feat/pr-22-polish` and open PR when approved by user.
  2. Minor optional follow-ups (PR #23): dedicated `RelicPickup` `VFXToCue` key instead of zero-arg `GrappleZip`; optional `FrontierPylon_0` / `RebirthPortal` framing polish for `FallbackSpawn`; optional low-angle (`y=10`) `ShelterSign` offset tweak if needed.
  3. Recommended: user manual Galaxy A06 / multiplayer end-to-end playtest before publishing live build.
- **Must NOT touch**: `--!native` headers (`BaseIncomeService`, `PvEGuardService`, `BlackMarketService`), `PvEGuardService.GetSummary()`, `GameConfig.GamePasses` (6) / `GameConfig.DevProducts` (4: `SaveMyLoot`, `ShieldExtend`, `ServerLuck2x`, `ShieldBreaker`; keep `SummonMeteor` removed).
