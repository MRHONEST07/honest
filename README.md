# Abyss Steal: Neon Black Market (Cartoon Edition) — Roblox Experience

A complete, global English Roblox **Steal-an-Egg / Relic Heist & Black Market Tycoon** experience built from scratch in Roblox Studio.

- **Published Roblox Place ID:** `117241834947833`
- **Universe ID:** `10789207424`
- **Play / Creator Hub:** `https://www.roblox.com/games/117241834947833`

## Core Gameplay Loop
1. **Daytime Heist (`120s`)**: Sprint past the yellow safety line into 4 progressively harder cartoon biomes to steal **50 unique cartoon eggs & treasures** (14 sculpted 3D models). Every item on the map can only be stolen **once per day**.
2. **Escape Fast NPCs & Escalating Obstacles**: Outrun **32 zone-wide patrolling/chasing guards + 2 bosses** (instant elimination on contact!) and dodge rotating spinners, sweeping lasers, sliding bridge bars, and erupting crystal geysers.
3. **3-Second Base Scanner & Pedestal Income**: Carry loot overhead back through your personal Laser Shield doorway, run the 3-second scanner to reveal stackable mutations (`Neon`, `Giant`, `Dark Matter`, `Glitch`, `Cosmic`), and display it on your 3-floor expandable showroom pedestals (`4 → 24` slots) for `--!native` per-second cash generation.
4. **Nighttime Lockdown & Restock (`30s`)**: At Nightfall, a lockdown barrier seals `Z = 0`, escorting everyone safely back to Safe Avenue while all 4 zones restock fresh eggs & treasures for Dawn. Use Nighttime to jog on **Speed Treadmills** (free speed level-ups!), buy upgrades, trade on the **15-min Black Market Hot List / 60s Anonymous AI-Backed Auction House**, fuse 3-to-1 in the **Abyss Fusion Forge**, or ascend via **Rebirth**.

## Repository Layout
- `DEVELOPMENT_SUMMARY.md` — Full engineering & design summary of everything built and verified today.
- `default.project.json` — Rojo project mapping for `src/`.
- `src/ReplicatedStorage/Config/` — Single-source configs (`RelicConfig`, `MutationConfig`, `UpgradeConfig`, `GameConfig`).
- `src/ReplicatedStorage/Shared/` — Shared formatting and economy math (`FormatUtil`).
- `src/ServerScriptService/GameBootstrap.server.luau` — Authoritative server bootstrap & zero-CDN instant character spawn.
- `src/ServerScriptService/Services/` — 15 cohesive server services (`DataProfileService`, `MovementAuthorityService`, `BaseService`, `RelicSpawnerService`, `CarryAndHatchService`, `BaseIncomeService`, `UpgradeShopService`, `TreadmillService`, `PvEGuardService`, `ShieldAndRaidService`, `GadgetService`, `BlackMarketService`, `ProgressionService`, `GlobalEventService`, `DayNightService`, `MonetizationAndRewardsService`).
- `src/ServerScriptService/Analytics/` — Modular `AnalyticsService` scaffold (`Currency`, `Onboarding`, `Funnels`, `Custom`).
- `src/StarterPlayer/StarterPlayerScripts/` — Cross-platform client (`InputController`, `VFXAndGuideController`, `HUDController`).
- `AbyssSteal.rbxl` *(save from Roblox Studio via **File → Download a Copy...** into this folder before pushing if you want the full 3D binary place file versioned in Git)*.

## Opening & Syncing in Roblox Studio
1. Open the published place (`placeId: 117241834947833`) in Roblox Studio, **or** open `AbyssSteal.rbxl`.
2. To sync `src/` with Rojo:
   ```bash
   rojo serve default.project.json
   ```
3. Before public launch, configure in **Roblox Creator Hub**:
   - Enable **Studio Access to API Services** (DataStore / OrderedDataStore / MemoryStore / MessagingService).
   - Register RTBF template `User_{UserId}` (scope `global`) in Data Stores Manager.
   - Create the 6 Game Passes & 5 Dev Products, enable **Regional Pricing**, and paste their numeric IDs into `src/ReplicatedStorage/Config/GameConfig.luau`.
