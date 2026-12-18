# Abyss Steal: Neon Black Market (Cartoon Edition) - Roblox Experience

A Roblox **Steal-an-Egg / Relic Heist & Black Market Tycoon** experience built with Luau and synced via Rojo.

- **Published Roblox Place ID:** `117241834947833`
- **Universe ID:** `10789207424`
- **Play / Creator Hub:** `https://www.roblox.com/games/117241834947833`

## Core Gameplay Loop
1. **Daytime Heist (`120s`)**: Sprint past the safety line into 4 progressively harder cartoon biomes to steal **50 unique cartoon eggs & treasures** (14 sculpted 3D models). Every map item can only be stolen **once per day**.
2. **Escape NPCs & Escalating Obstacles**: Outrun zone patrolling guards and 2 bosses (`Valkyrie Sentinel` and `Abyss Colossus`) and dodge rotating spinners, sweeping lasers, bridge pulse lasers, and crystal geysers. PvE drops pay **25% Cash Insurance** automatically.
3. **3-Second Base Scanner & Pedestal Income**: Carry loot overhead back through your personal Laser Shield doorway, run the 3-second scanner to reveal stackable mutations (`Neon`, `Giant`, `Dark Matter`, `Glitch`, `Cosmic`), and display it on your 3-floor expandable showroom pedestals (`4 -> 24` slots) for `--!native` per-second cash generation.
4. **Fair PvP Base Raiding & 3 Gadgets**: Use `[1] Stun Baton`, `[2] Optical Cloak`, and `[3] Quantum Grapple`. Carrying stolen rival loot locks gadgets, slows movement, and alerts the owner with a tracker beam - one Stun Baton hit returns stolen loot straight back to its original pedestal!
5. **Nighttime Lockdown & Restock (`10s`)**: At Nightfall, a lockdown barrier seals `Z = 0`, returning players to Safe Avenue while all 4 zones restock fresh eggs & treasures for Dawn. Use Safe Avenue to jog on **Speed Treadmills** (free speed level-ups!), buy upgrades, instant-sell on the **Deterministic 15-Min Black Market Hot Demand Board**, fuse 3-to-1 in the **Abyss Fusion Forge**, or ascend via **Rebirth**.
6. **Meteor Secret Drop Event**: Spawns 2 high-tier Mythic/Secret relics in Zone 4 while boosting server-wide `Cosmic` & `Dark Matter` mutation odds across all scanner hatches for 120s.

## Repository Layout
- `default.project.json` - Rojo project mapping for `src/`.
- `src/ReplicatedStorage/Config/` - Single-source configs (`RelicConfig`, `MutationConfig`, `UpgradeConfig`, `GameConfig`, `AudioConfig`).
- `src/ReplicatedStorage/Shared/` - Shared formatting and economy math (`FormatUtil`).
- `src/ServerScriptService/GameBootstrap.server.luau` - Authoritative server bootstrap, self-bootstrapping `Remotes`, & instant character spawn.
- `src/ServerScriptService/Analytics.luau` - Consolidated server `AnalyticsService` module (Economy, Onboarding Funnel, Custom Events).
- `src/ServerScriptService/Services/` - 16 cohesive server services (`DataProfileService`, `MovementAuthorityService`, `BaseService`, `RelicSpawnerService`, `CarryAndHatchService`, `BaseIncomeService`, `UpgradeShopService`, `TreadmillService`, `PvEGuardService`, `ShieldAndRaidService`, `GadgetService`, `BlackMarketService`, `ProgressionService`, `GlobalEventService`, `DayNightService`, `MonetizationAndRewardsService`).
- `src/StarterPlayer/StarterPlayerScripts/` - Cross-platform client (`InputController`, `VFXAndGuideController`, `HUDController`, `AudioController`, and `HUD/*` modules).
- `docs/AUDIT_AND_GAMEPLAY_DESIGN.md` - Full audit, competitor design notes, and PR-17..PR-23 roadmap.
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

## Opening & Syncing in Roblox Studio
1. Open the published place (`placeId: 117241834947833`) in Roblox Studio, **or** build/sync with Rojo:
   ```bash
   rojo serve default.project.json
   ```
2. Before public launch, configure in **Roblox Creator Hub**:
   - Enable **Studio Access to API Services** (`DataStoreService` / `OrderedDataStore` / `AnalyticsService`).
   - Register RTBF template `User_{UserId}` (scope `global`) in Data Stores Manager.
   - Create the 6 Game Passes & 5 Dev Products, enable **Regional Pricing**, and paste their numeric IDs into `src/ReplicatedStorage/Config/GameConfig.luau`.
