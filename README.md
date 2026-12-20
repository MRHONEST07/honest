# Abyss Steal: Neon Black Market

Roblox **Relic Heist & Black Market Tycoon** experience built in Luau and synced via Rojo.

- **Place ID:** `117241834947833` | **Universe ID:** `10789207424`
- **Play:** https://www.roblox.com/games/117241834947833

## Core Gameplay Loop
1. **Daytime Heist (`240s`)**: Sprint across **6 zones (`3,400` studs)** to steal **50 cartoon eggs & treasures** (14 3D models). Each world relic can be stolen once per day; Zone 1 starter pads restock every `10s`.
2. **PvE Guards & Hazards**: Outrun **18 leashed pursuit guards** + **3 bosses** (`Valkyrie Sentinel`, `Abyss Colossus`, `Singularity Overlord`) and dodge pulse, sweeper, and rotator hazards. PvE drops pay **25% Cash Insurance**.
3. **3s Scanner & Pedestal Income**: Carry loot back through your Laser Shield, run the 3-second scanner for stackable mutations (`Neon`, `Giant`, `Dark Matter`, `Glitch`, `Cosmic`), and display relics on expandable 3-floor pedestals (`4 -> 24` slots).
4. **PvP Raids & 3 Gadgets**: `[1] Stun Baton`, `[2] Optical Cloak`, `[3] Quantum Grapple`. Carrying stolen rival loot locks gadgets, slows movement, and alerts the owner — one Stun Baton hit returns loot straight to its original pedestal.
5. **Night Lockdown (`10s`) & Safe Avenue**: Restock all zones (preserving dropped relics). Use Safe Avenue for **Speed Treadmills**, **Upgrades**, the deterministic **15-min Black Market Hot Demand Board**, **3-to-1 Fusion Forge**, and **Rebirth**.
6. **Permanent Meteor Egg Drop Event (Every `3.5m`)**: No Robux summon — automatically drops **4 special Meteor Eggs** across Zones 2–6 (with sky telegraph beam, shockwaves, and non-collidable temporary impact craters that auto-clean on grab/despawn), shows an always-visible HUD countdown pill, and boosts server-wide `Cosmic`/`Dark Matter` scan odds for `90s`.

## Repository Layout
- `default.project.json` — Rojo tree mapping for `src/`.
- `src/ReplicatedStorage/Config/` — `GameConfig`, `RelicConfig`, `MutationConfig`, `UpgradeConfig`, `AudioConfig`.
- `src/ReplicatedStorage/Shared/` — `FormatUtil`.
- `src/ServerScriptService/` — `GameBootstrap.server.luau` (self-bootstraps `Remotes` + unified `ActionRequest`/`ShopAction` routing) and `Analytics.luau`.
- `src/ServerScriptService/Services/` — **12 services**: `DataProfileService`, `MovementAuthorityService`, `BaseService`, `RelicSpawnerService`, `CarryAndHatchService`, `BaseIncomeService`, `PvEGuardService`, `RaidAndGadgetService`, `BlackMarketService`, `ProgressionService`, `WorldCycleService`, `MonetizationAndRewardsService`.
- `src/StarterPlayer/StarterPlayerScripts/` — `AudioController`, `InputController`, `HUDController`, `VFXAndGuideController`, plus `HUD/UIKit.luau` and `HUD/Panels.luau`.

## Sync & Launch Checklist
```bash
rojo serve default.project.json
```
- Before public launch in Creator Hub: enable **Studio Access to API Services**, register RTBF key `User_{UserId}` (scope `global`), and fill numeric IDs for the 6 Game Passes & 4 Dev Products in `src/ReplicatedStorage/Config/GameConfig.luau`.
