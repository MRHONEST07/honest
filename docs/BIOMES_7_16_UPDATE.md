# Biomes 7–16 Expansion, Free-Stock 3D Rendering & Biome 5 Redo

## Summary of Changes

### 1. 10 New Escalating Biomes (`Zones 7–16`, `Z = -1600..-4020`, `Y = 50..124`)
Extended the ascending neon corridor from 6 zones (`1,600` studs) to **16 zones (`4,020` studs)** preserving the exact core game loop (wave-dealt segments, EMP-shielded circular domes with capacity overload & EMP Shove PvP, escalating corridor hazards, and 20 new biome-exclusive Mythic/Secret relics):

| Zone | Biome Name | Z Range | Floor Y | Unique NPC Monster | Signature Combat Ability |
|---|---|---|---|---|---|
| Zone 7 | Molten Magma Foundry | `-1600..-1840` | `50` | **Magma Stalker** | `LungePounce` burst ambush |
| Zone 8 | Cryo Shatter Glacier | `-1840..-2080` | `58` | **Frost Wraith** | `CryoNova` radial freeze knockback |
| Zone 9 | Toxic Bio-Spore Lab | `-2080..-2320` | `66` | **Venom Arachnid** | `AcidSpit` timed corrosive floor pool |
| Zone 10 | Cyberpunk Synth Megacity | `-2320..-2560` | `74` | **Phantom Mantis** | `PhaseBlink` stealth cloak teleport |
| Zone 11 | Solar Dune Citadel | `-2560..-2800` | `82` | **Solar Scarab** | `SolarStrike` telegraphed sunburst |
| Zone 12 | Bioluminescent Deep Trench | `-2800..-3040` | `90` | **Abyssal Kraken** | `VortexPull` suction + slam |
| Zone 13 | Tempest Thunder Spire | `-3040..-3280` | `98` | **Volt Serpent** | `ChainLightning` twin chained strikes |
| Zone 14 | Crimson Blood-Iron Citadel | `-3280..-3520` | `106` | **Crimson Juggernaut** | `BullCharge` high-speed ramming charge |
| Zone 15 | Astral Starforge Nebula | `-3520..-3760` | `114` | **Nebula Seraph** | `StarBarrage` 3-point orbital starfall |
| Zone 16 | Omega Chronos Nexus (Apex) | `-3760..-4020` | `124` | **Chronos Leviathan** (Apex Boss) | Chrono Nova + Twin Temporal Rifts |

### 2. Free Creator Store 3D Rendering (Studio Scene — All 16 Biomes & 10 New Monsters)
- Replaced all placeholder scenery across Zones 1–16 and all 10 new NPC monster rigs in `ReplicatedStorage.AssetModels.Enemies` with sanitized, free Roblox Creator Store 3D models (`0` paid assets, `0` AI generation tokens, `0` stray scripts, `0` `ProceduralModel`s, `0` `rbxassethash://` textures).
- **Biome 5 (`Zone5_VoidRift`) Redone & Unblocked:**
  - Removed the old overhanging `Zone5_Landmark` (`X = -90`) and replaced it with a sanitized free-stock **Ultraviolet Crystal Shrine** (`8216459029`) outside the West rail (`X = -247..-129`) with the preserved `$25K/s -> $100K/s` sign.
  - Replaced microscopic crystal props with towering 44–62 stud faceted Ultraviolet Crystals (`132757970707421`, `16797803045`) cleanly outside `X = ±116`.
- **Zone 6 Blocking Arch & Corridor Overhangs Cleared:**
  - Re-grouped and rotated the displaced `Zone6_Landmark` obsidian arch from centerline (`X = 8`) back across the summit gate (`Z = -1594`) and widened its legs outside the glass rails (`X = ±128`).
  - Cleared overhanging volcano props in Zone 7, nudged side props outside `X = ±116` in Zones 1, 3, 9, 13, 16, and scaled Zone 15 Astral Crystals to 42 studs.

### 3. Code Changes Synced to Repository (`main`)
- `src/ReplicatedStorage/Config/GameConfig.luau` — `WorldMinZ = -4020`, `Zones` 7–16
- `src/ReplicatedStorage/Config/RelicConfig.luau` — 20 new biome-exclusive Mythic/Secret relics (`z7_*`–`z16_*`), `ZoneRarityWeights` 7–16, `ZoneExclusiveRelics`
- `src/ReplicatedStorage/Config/MutationConfig.luau` — `ZoneAllowed` entries for Zones 7–16
- `src/ReplicatedStorage/Config/TsunamiConfig.luau` — `StartZ = -4045`, `IsInTrackHitBounds >= -4055`, Segments 7–16, Shelters 7–16, extended `GetFloorYAtZ`
- `src/ServerScriptService/GameBootstrap.server.luau` — Studio tuner `ProtoTpZone6` supports Zone 6 / 11 / 16 teleports
- `src/ServerScriptService/Services/RelicSpawnerService.luau` — 80% biome-exclusive relic roll in Zones 7–16, Zone 7–16 display labels & Meteor drops
- `src/ServerScriptService/Services/PvEGuardService.luau` — Preserves `--!native` & `GetSummary()`, adds 9 unique biome monsters + abilities, Zone 16 Apex World Boss, generic `Layout/BiomeHazards` loader, and fixes `isSnapSafeHaven` declaration order
- `src/StarterPlayer/StarterPlayerScripts/VFXAndGuideController.client.luau` — Animates `Zone16OmegaCore`, keeps Zone 6 procedural boss rig scoped to `SingularityOverlordBoss`
- `src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau` — `Sectors 1-16 Corridor` subtitle & Studio Tuner `TP: Z6/11/16` cycle button
