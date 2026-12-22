# Abyss Steal: Neon Black Market

Roblox **Relic Heist & Black Market Tycoon** experience built in Luau and synced via Rojo.

- **Place ID:** `117241834947833` | **Universe ID:** `10789207424`
- **Play:** https://www.roblox.com/games/117241834947833

## Core Gameplay Loop (v2.0 Tsunami-Dealer)
1. **1,600-Stud Ascending Neon Staircase**: Vibrant 6-zone staircase (`~1,600 × 220` studs) with `100+` stud landmarks, income billboards, a spinning Zone 6 holographic god egg (`Y = 205`), and `10` forgiving shelters (`+3.5` XZ / `+4.0` Y-up AABB margin).
2. **Tsunami-Dealer Wave Director (`Aqua 48 / Void 74 / Gold 102` stud/s)**: Single server-math / client-60FPS wave cadence (`FirstWaveDelay = 18s`, `60–75s` rest, `5s` telegraph) that sweeps unused eggs and deals fresh waves per segment (`68–70` live eggs; Newbie Safe Line at `Z >= -180`). **Gold Meteor Waves** trigger every `5–6` waves and activate a `60s` server-wide Cosmic/Dark Matter scan boost. All wave drops pay **25% Cash Insurance** + `SaveMyLoot`.
3. **Original `NEON BOUNTY` (Black Market Electronic Bounty)**: Rolling `$0–$100K` cash pool (no stars/pips, no luck buffs) fueling Black Market Street Cut (`+5% / +12% / +22% / +35%`), `15%` De-Rust Delivery Dividend, `+25%` Tsunami Survival compound, Safe Zone `LAUNDER 40%` cashout, `100%` PvP bounty takedown, and 10Hz AI `EnforcerDrone`s + telegraphed Sky-Lock Lasers.
4. **PvE Guards, Boss & Pure Day/Night Ambiance**: `6` zone patrol guards + `Singularity Overlord` boss in Zone 6. Pure `180s` Day / `90s` Night lighting and audio ambiance (no lockdown wall or kick-outs).
5. **3s Scanner, Base Economy & Anti-Camping PvP**: Expandable 3-floor pedestals (`4 -> 24` slots), Speed Treadmills, Upgrades, deterministic 15-min Black Market Hot Demand Board, 3-to-1 Fusion Forge, Rebirth, and 3 Gadgets (`[1] Stun Baton`, `[2] Optical Cloak`, `[3] Quantum Grapple`). Stun Baton honors the `Z >= -180` Safe Zone and Safe Shelters, drops at most `1` wild relic (`4s` stun immunity), while keeping 1-hit instant return for base thieves.

## Repository Layout
- `default.project.json` — Rojo tree mapping for `src/`.
- `src/ReplicatedStorage/Config/` — `GameConfig`, `RelicConfig`, `MutationConfig`, `UpgradeConfig`, `AudioConfig`, `TsunamiConfig`, `BountyConfig`.
- `src/ReplicatedStorage/Shared/` — `FormatUtil`.
- `src/ServerScriptService/` — `GameBootstrap.server.luau` (self-bootstraps `Remotes` + unified `ActionRequest`/`ShopAction` routing) and `Analytics.luau`.
- `src/ServerScriptService/Services/` — **13 services**: `DataProfileService`, `MovementAuthorityService`, `BaseService`, `BountyService`, `RelicSpawnerService`, `CarryAndHatchService`, `BaseIncomeService`, `PvEGuardService`, `RaidAndGadgetService`, `BlackMarketService`, `ProgressionService`, `WorldCycleService`, `MonetizationAndRewardsService`.
- `src/StarterPlayer/StarterPlayerScripts/` — `AudioController`, `InputController`, `HUDController`, `VFXAndGuideController`, plus `HUD/UIKit.luau` and `HUD/Panels.luau`.

## Sync & Launch Checklist
```bash
rojo serve default.project.json
```
- Before public launch in Creator Hub: enable **Studio Access to API Services**, register RTBF key `User_{UserId}` (scope `global`), and fill numeric IDs for the 6 Game Passes & 4 Dev Products in `src/ReplicatedStorage/Config/GameConfig.luau`.
