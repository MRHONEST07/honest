# Abyss Steal: Neon Black Market (Cartoon Edition) - Roblox Experience

A Roblox **Steal-an-Egg / Relic Heist & Black Market Tycoon** experience built with Luau and synced via Rojo.

- **Published Roblox Place ID:** `117241834947833`
- **Universe ID:** `10789207424`
- **Play / Creator Hub:** `https://www.roblox.com/games/117241834947833`

## Core Gameplay Loop
1. **Daytime Heist (`240s`)**: Sprint past the safety line down a **3,400-stud, 6-zone** cartoon-neon corridor (**Zone 1 Sunny Starter Park → Zone 2 Pillar Canyon → Zone 3 Sky Twin Bridges → Zone 4 Concentric Meteor Crater → Zone 5 Void Rift → Zone 6 Singularity Vault**) to steal **50+ unique cartoon eggs & treasures**. Starter pads restock every `10s`; deep zone items can only be stolen **once per day**.
2. **Escape 18 Patrol Guards, 3 Bosses & 6 Signature Zone Obstacles**: Outrun cartoon-outlined hover guards (with instant grab dispatch & multi-guard thief pursuit) and **3 Bosses** (`Valkyrie Sentinel`, `Abyss Colossus`, and `Singularity Overlord`) while dodging Zone 1 striped warning gates, Zone 2 canyon spinner totems & rail sweepers, Zone 3 rainbow-neon pulse arch gates, Zone 4 crystal eruption geysers & crater rotors, Zone 5 floating void phase gates & sweepers, and Zone 6 cosmic starlight plinths & sweepers. PvE drops pay **25% Cash Insurance** automatically.
3. **3-Second Base Scanner & Pedestal Income**: Carry up to 4+ relics overhead (`CarryCapacity` 3-level upgrade ladder) back through your personal Laser Shield doorway, run the 3-second scanner to reveal stackable mutations (`Neon`, `Giant`, `Dark Matter`, `Glitch`, `Cosmic`), and display loot on your 3-floor expandable showroom pedestals (`4 -> 24` slots) for `--!native` per-second cash generation.
4. **Fair PvP Base Raiding & 3 Gadgets**: Use `[1] Stun Baton`, `[2] Optical Cloak`, and `[3] Quantum Grapple`. Carrying stolen rival loot locks gadgets, slows movement, and alerts the owner with a tracker beam - one Stun Baton hit returns stolen loot straight back to its original pedestal!
5. **Nighttime Lockdown & Restock (`10s`)**: At Nightfall, a lockdown barrier seals `Z = 0`, returning players to Safe Avenue while all 6 zones restock fresh eggs & treasures for Dawn (preserving active dropped relics). Use Safe Avenue to jog on **Speed Treadmills** (free unlimited speed level-ups!), buy upgrades, instant-sell on the **Deterministic 15-Min Black Market Hot Demand Board**, fuse 3-to-1 in the **Abyss Fusion Forge**, or ascend via **Rebirth**.
6. **Meteor Secret Drop Event**: Strikes **Zone 6 Singularity Vault (`Z = -3120`)** with 2 high-tier Mythic/Secret relics while boosting server-wide `Cosmic` & `Dark Matter` mutation odds across all scanner hatches for 120s.

## Repository Layout
- `default.project.json` - Rojo project mapping for `src/`.
- `src/ReplicatedStorage/Config/` - Single-source configs (`RelicConfig`, `MutationConfig`, `UpgradeConfig`, `GameConfig`, `AudioConfig`).
- `src/ReplicatedStorage/Shared/` - Shared formatting and economy math (`FormatUtil`).
- `src/ServerScriptService/GameBootstrap.server.luau` - Authoritative server bootstrap, self-bootstrapping `Remotes`, & instant character spawn.
- `src/ServerScriptService/Analytics.luau` - Consolidated server `AnalyticsService` module (Economy, Onboarding Funnel, Custom Events).
- `src/ServerScriptService/Services/` - 16 cohesive server services (`DataProfileService`, `MovementAuthorityService`, `BaseService`, `RelicSpawnerService`, `CarryAndHatchService`, `BaseIncomeService`, `UpgradeShopService`, `TreadmillService`, `PvEGuardService`, `ShieldAndRaidService`, `GadgetService`, `BlackMarketService`, `ProgressionService`, `GlobalEventService`, `DayNightService`, `MonetizationAndRewardsService`).
- `src/StarterPlayer/StarterPlayerScripts/` - Cross-platform client (`InputController`, `VFXAndGuideController`, `HUDController`, `AudioController`, and `HUD/*` modules).
- `docs/AUDIT_AND_GAMEPLAY_DESIGN.md` - Full audit, competitor design notes, and PR-17..PR-24 roadmap.
- `docs/PARKED_FEATURES.md` - Archive of features parked during slim-down (Auction House, Abyss Scrap, Fusion Pity, AutoTurret, 3 extra gadgets, 2 extra events).
- `docs/handoff.md` - Concise PR workflow handoff state.

## Recent PR History
| PR | Scope | Category |
| :--- | :--- | :--- |
| PR-01..09 | Initial repo hygiene, service modularity, client input/VFX & HUD split | Architecture |
| PR-10..13 | Input Action System, Audio API SFX, local server UserId & OrderedDataStore fixes | Platform APIs |
| PR-14..16 | Bridge guards & chasm ramps, unlimited treadmill speed, 10s night restock | Gameplay Tuning |
| PR-17 | DataStore retry/SessionLock/BindToClose, Reset drop, shield rearm, receipt idempotency, hatch `pcall`, remote guards | P0 Stability |
| PR-18 | Remove Auction/Scrap/Pity/AutoTurret, 3 gadgets + raid lock & one-hit return, Meteor mutation boost, merge `Analytics.luau`, clean docs | Slim-Down & Polish |
| PR-19 | Slim PvE guards to pure time-function 20Hz overlap hazards & preserve dropped relics on night restock | PvE Performance |
| PR-20 | 6-zone config, 240s Day/10s Night, `CarryCapacity` ladder, 10s starter restock, Zone 1–2 rebuild & instant multi-guard chase | 6-Zone Infra |
| PR-21..22 | Full 6-zone 3,400-stud Cartoon-Neon rebuild (Zones 1–6 upgraded + 6 signature zone obstacles), 5 cartoon-outlined NPCs/Bosses (`Boss_SingularityOverlord`), 18 guards + 3 bosses, Zone 6 Meteor (`Z = -3120`), Studio v30 | 6-Zone World & Visuals |

## Opening & Syncing in Roblox Studio
1. Open the published place (`placeId: 117241834947833`) in Roblox Studio, **or** build/sync with Rojo:
   ```
   rojo serve default.project.json
   ```
2. Before public launch, configure in **Roblox Creator Hub**:
   - Enable **Studio Access to API Services** (`DataStoreService` / `OrderedDataStore` / `AnalyticsService`).
   - Register RTBF template `User_{UserId}` (scope `global`) in Data Stores Manager.
   - Create the 6 Game Passes & 5 Dev Products, enable **Regional Pricing**, and paste their numeric IDs into `src/ReplicatedStorage/Config/GameConfig.luau`.
