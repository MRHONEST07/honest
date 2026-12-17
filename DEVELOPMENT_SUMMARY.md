# Development Summary — Abyss Steal: Neon Black Market (Cartoon Edition)

**Date:** 2026-12-17  
**Target Platform:** Roblox (Global English Audience — PC, Mobile, Gamepad)  
**Published Place:** `Abyss Steal: Neon` (`placeId: 117241834947833`, `universeId: 10789207424`)  
**Design Reference:** *游戏项目企划书：遗迹打捞与黑市拍卖（Roblox Stolen Egg 融合版）* (6-tab GDD)

---

## 1. World & Visual Architecture (`Workspace.World`)
Built from scratch as an open, 1,200-stud linear frontier (`648 studs` wide, `X = -324..+324`, `Z = +105..-1200`), later overhauled from dark cyber-neon into a **bright, comfortable, texture-free Cartoon `SmoothPlastic` (*Steal an Egg* style)** with sunny daytime lighting (`ClockTime = 14.0`, soft bloom `0.08`, zero neon glare):

- **12 Private 3-Floor Expandable Bases (`Base_1..Base_12`, `Z = 55..95`)**:
  - Distinct pastel themes, transparent showcase windows, owner-pass-through Laser Shield doorways with live lintel countdowns and true ON/OFF toggle (`[L]` or door button).
  - **288 Total Pedestals** (`24/base`: 4 starting slots → 8 on Ground Floor, Floor 2 Sky Terrace at Rebirth 1 → 16, Floor 3 Holo Dome at Rebirth 2 → 24) with green touch-to-collect pads.
  - Private in-base **3-Second Scanner Station**, **Speed Treadmill**, **Upgrade Terminal**, **Mini Fusion Pad**, and roof-mounted **Auto Pulse Turret**.
  - Strict per-player ownership enforced on both server and client (players only interact with their own base assets; non-owner base prompts are hidden except unlocked, occupied rival pedestals).
- **Safe Avenue & Central Plaza (`Z = 0..55`)**:
  - Glowing yellow safety line at `Z = 0` with rising `NightLockdownWall` during Nighttime.
  - **4 Black Market Terminals** with live holographic Hot Demand & Auction displays.
  - **Central Plaza**: Shared **3-Treadmill Speed Gym**, **Abyss Fusion Forge**, **Rebirth Ascension Portal**, and **Live Top Tycoons Leaderboard**.
- **4 Progressive Biomes & Escalating Obstacles**:
  1. **Zone 1 — Starter Meadow (`Z = 0..-240`)**: Sunny green lawn, 3 open lanes, colorful toy crates, 3 low jumpable warning lasers, 12 starter egg pads.
  2. **Zone 2 — Desert Canyon (`Z = -240..-600`)**: Warm sand & terracotta starship arches, 4 fast sweeping lasers, **4 rotating `CanyonSpinner` hazard bars** (knockback + drop loot), and central **Valkyrie Sentinel Boss** arena.
  3. **Zone 3 — Sky River & Dual Elevated Bridges (`Z = -600..-940`, `Y = +14`)**: Dual elevated sandstone bridges with **48-stud jump gaps**, teal jump-boost pads, mid-gap floating loot islands, chasm safety updraft pads, **4 lethal `BridgePulseLasers`**, and **4 sliding lethal `BridgeSweeper` bars**.
  4. **Zone 4 — Sunken Crystal Crater (`Z = -940..-1200`, `400×210` at `Y = -10`)**: Lavender crater stone, pastel crystal spires, floating monument visible from spawn, **2 giant spinning lethal `CraterRotator` sweep arms**, **6 erupting lethal `CraterGeyser` crystal columns**, central Meteor Impact site, and **Abyss Colossus Boss**.

---

## 2. Content: 50 Cartoon Eggs & Items + 14 Sculpted 3D Models
- **14 Unique `SmoothPlastic` 3D Models** (`ReplicatedStorage.AssetModels.Relics`):
  - Original 6: `CyberEgg`, `PlasmaCrown`, `VoidIdol`, `StarReactor`, `QuantumCube`, `AbyssDragonCore`
  - Added 8 Cartoon Eggs & Treasures: `SpottedDinoEgg`, `BunnyEgg`, `GoldenDuckEgg`, `DiamondTrophy`, `TreasureChest`, `CrystalSword`, `UFOEgg`, `RainbowStarEgg`
- **50 Named Collectibles** across 6 rarities (`10 Common`, `10 Rare`, `10 Epic`, `8 Legendary`, `7 Mythic`, `5 Secret`) and 5 series (`Cyber`, `Plasma`, `Mecha`, `Void`, `Astral`). Every item displays its real 3D cartoon shape right on the map (`88` active items per Day batch).
- **Strict Monotonic Rarity Spawn Curve** (better tier = strictly lower spawn rate in every zone):
  - Zone 1: `70% / 24% / 5.5% / 0.5% / 0% / 0%`
  - Zone 2: `44% / 34% / 16% / 5% / 1% / 0%`
  - Zone 3: `0% / 48% / 32% / 15% / 4.5% / 0.5%`
  - Zone 4: `0% / 34% / 32% / 20% / 11% / 3%`
  - Meteor Drop Event: `75% Mythic / 25% Secret`
- **5 Stackable Mutations**: `Neon (1.5×)`, `Giant (2.0× & 1.8× scale)`, `Dark Matter (2.5×)`, `Glitch (3.0×)`, `Cosmic (5.0×)` with PolicyService-compliant displayed % odds.

---

## 3. Core Gameplay Systems (29 Luau Scripts)
- **Day/Night Heist & Restock Cycle (`DayNightService`, `RelicSpawnerService`)**:
  - `120s` Daytime (steal open, **one-time steal per item per day** — stolen items do not respawn mid-day).
  - `30s` Nighttime (`NightLockdownWall` blocks `Z < 0`, escorts players safely back to Safe Avenue, transitions smoothly to calm cartoon night, and restocks all 4 zones with 88 fresh items before Dawn).
- **Interactive Speed Treadmills (`TreadmillService`)**:
  - 15 cartoon treadmills (12 private base + 3 shared plaza) with animated scrolling chevron belts.
  - Jogging on the belt grants free Speed XP (`+1` / `+2` for VIP) and automatically levels up `Speed` when full, or players can tap `[E]` to instant-buy Speed with cash.
- **34 Zone-Wide Lethal NPCs & Bosses (`PvEGuardService`, `--!native`)**:
  - **Zone 1**: 8 Cartoon Rookie Guards (`16.5` patrol / `19.5` chase, `88`-stud sight, full Zone 1 chase stopping at `Z = -12`).
  - **Zone 2**: 11 Canyon Mech Guards (`20.5` / `24.0` chase) + Valkyrie Sentinel Boss (`4.0s` red-ring shockwave).
  - **Zone 3**: 6 Bridge Mech Guards (`22.0` / `26.5` chase, full bridge span coverage).
  - **Zone 4**: 7 Crater Mech Guards (`24.0` / `28.5` chase) + Abyss Colossus Boss (`3.4s` shockwave).
  - **Instant Direct Elimination**: Any NPC or Boss hit directly eliminates the player (`Humanoid.Health = 0`), drops carried relics with **25% Abyss Scrap Insurance** + **3.5s Save My Loot** prompt, and auto-respawns them cleanly at their base in `2.0s`.
- **Overhead Carry, 3s Scanner & Native Economy (`CarryAndHatchService`, `BaseIncomeService`)**:
  - Guaranteed Rare + Neon (`+$15/s`) first scan for instant 30-second onboarding loop.
  - `--!native` 1 Hz income calculation across up to 288 pedestals, green collect pads, Auto-Collect pass support, and `+10%` Friend Aura.
- **PvP Base Raiding & 6 Gadgets (`ShieldAndRaidService`, `GadgetService`)**:
  - 60s–120s shield locks (+5s per Rebirth), 5-min Newbie Shield, 25% Scrap Insurance on raid steals.
  - 6 active gadgets: `[1] Stun Baton`, `[2] Laser Tripwire Trap`, `[3] Holo Decoy` (2.5s stealth), `[4] Emergency Recall Beacon` (2.5s interruptible channel), `[5] Optical Stealth Cloak`, `[6] Quantum Grapple`.
- **Black Market, Auction & Anti-Inflation Endgame (`BlackMarketService`, `ProgressionService`)**:
  - 15-min MemoryStore-synced Hot Demand List (`1.2×–2.5×`), instant zero-risk selling, and **60s Anonymous AI-Backed Auction House** (AI floor bids `85%–115%`, `80%–200%` bounds, `5%–12%` tiered tax, `10-min` anti-flip cooldown).
  - **Abyss Fusion Forge**: 3-to-1 rarity upgrade + visual **10-Fusion Pity Bar** + 250 Scrap Synthesis.
  - **Rebirth Ascension**: Multipliers `1.5× → 10.0×`, unlocks 2F/3F base expansions, keeps Index/Passes/Scrap/Gadgets and up to 4 Vault-Locked relics.
- **Persistence, Events, Monetization & Analytics (`DataProfileService`, `GlobalEventService`, `MonetizationAndRewardsService`, `Analytics/*`)**:
  - RTBF-compliant `"User_" .. UserId` DataStore with Session Locking + `OrderedDataStore` leaderboard.
  - 10-min Global Events (`MeteorSecret`, `MarketFrenzy`, `NeonBlackout`) + MessagingService hooks.
  - PolicyService random-item compliance, 6 Game Passes & 5 Dev Products (with Studio Sandbox testing), 7-Day Login Streak, and 10/20/30-min Free Online Spin Wheel with exact % odds.
  - Server-side `AnalyticsService` Economy, Onboarding Funnel, and Custom Event tracking.
- **Client Architecture (`StarterPlayerScripts`)**:
  - Roblox **Input Action System** (`ExploreContext`, `CarryContext`, `BaseContext`) + `UserInputService.PreferredInput` adaptive prompts.
  - Zero-text 3D Onboarding Guide Beam, camera safety self-healing, owner door pass-through, and bright cartoon HUD with 7 responsive modals.

---

## 4. Key Playtest Issues Caught & Resolved Today
1. **Ambiguous Luau syntax & ClientBus startup race** in `InputController`/`HUDController` → fixed with explicit local variables & lazy `ClientBus` creation.
2. **Slow Studio startup when unpublished** (`MemoryStoreService`/`DataStoreService` blocking) → made async & guarded cleanly.
3. **HUD overlap & thick text strokes** → added `ApplyStrokeMode.Border`, `UITextSizeConstraint`, sequential `LayoutOrder`, and repositioned Shield Pill below Cash Pill so Top-Right PlayerList stays unobstructed.
4. **Blue sky screen / 50–60s Avatar CDN hang** → converted `TerrainDeck`, `SafeAvenue`, and `Zone1` to `Persistent` Models, set `LoadCharacterAppearance = false` + `CharacterAutoLoads = false`, implemented `<1s` zero-CDN spawn with async background real-avatar loading on live servers, and added self-healing `RenderStepped` camera attachment.
5. **Owner blocked by own Laser Shield & cross-base asset interaction** → connected `Character.DescendantAdded` for owner collision groups + client-side owner `ShieldWall.CanCollide = false`, converted Shield into a true ON/OFF toggle, and enforced strict owner-only permissions on all private base prompts & treadmills.
6. **Respawn timing after NPC instant death** → moved `Humanoid.Died` listener to top of `onCharacterAdded` before teleportation so respawn back to base completes reliably in `2.0s`.

---

## 5. Next Steps Before Public Launch
- [ ] In Roblox Studio: **Game Settings → Security → Enable Studio Access to API Services**.
- [ ] Save a binary backup copy (`File → Download a Copy...` → `AbyssSteal.rbxl`) into this repository if desired.
- [ ] In Creator Hub: create the 6 Game Passes & 5 Dev Products, enable **Regional Pricing**, and replace placeholder `0` IDs in `src/ReplicatedStorage/Config/GameConfig.luau`.
- [ ] Run a 2+ client test (**Test → Clients and Servers**) to verify live multi-player raiding, Stun Baton drops, and player-vs-player auction bidding.

---

## 6. Studio Audit & Known Launch Blockers
Audited live in Roblox Studio (`placeId: 117241834947833`, `Edit` + `Playtest`) against `main`:
- **API Access Disabled in Studio:** `DataStoreService` returns `502: StudioAccessToApisNotAllowed`; profiles fall back to ephemeral in-memory defaults in Studio until **Studio Access to API Services** is enabled.
- **Placeholder Monetization IDs:** All 6 `GamePasses` and 5 `DevProducts` in `GameConfig.luau` use `Id = 0`, so purchases only simulate in Studio Sandbox and will not prompt on live servers.
- **Zero Audio Assets:** `Audio/Sound` instances in the DataModel = `0` (game is completely silent).
- **Unbound `[5]` / `[6]` Gadget Keys:** `ReplicatedStorage.InputContexts.ExploreContext` only defines `Gadget1..Gadget4` (`1..4`); `[5] OpticalCloak` and `[6] QuantumGrapple` only work via mouse click until bound.
- **Unhandled Client VFX & Solo Progression:** 7 `VFXEvent` kinds (`BossTelegraph`, `FusionComplete`, `HazardHit`, `RecallComplete`, `RecallInterrupted`, `SpinResult`, `UpgradeBought`) have no client handlers; solo players cannot advance `OnboardingStep` `6 -> 7` (requires PvP raid).
- **PvP / Multiplayer Features Untested in 1-Player Studio:** Base raiding, `[1] Stun Baton`, `[2] Tripwire Trap`, `AutoSlowTurret`, Friend Aura, and player-vs-player auction bidding require 2+ clients.
