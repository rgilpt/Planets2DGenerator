# Echoes of Silence — Game Design Document

**Studio:** MadFoxLabs  
**Engine:** Godot 4  
**Genre:** 2D Top-Down Space Exploration / Survival  
**Status:** Active Development  

---

## 1. Vision & Theme

Echoes of Silence is a 2D top-down space exploration game built around the **Dark Forest hypothesis** and the **Fermi Paradox**. The universe is ancient and vast, yet silent. The player commands a research vessel crewed by six specialists whose mission is to study exoplanets across uncharted star systems. What they find is not absence — it is evidence of absence. Civilisations that rose, flourished, and vanished. Structures that should not exist. Signals that do not repeat.

The tone is quiet, methodical, and unsettling. Horror here is not jump-scares; it is the accumulation of data that leads to a conclusion the crew would rather not reach.

The universe does not need to be hostile to kill you. It simply needs to be alien. You could step onto a world with a breathable atmosphere, temperate climate, and standing water — and be dead in three hours from a virus that evolved here without us and has no reason to be gentle. Hazardous gases too novel for your atmospheric analyser to recognise may not kill you outright, but they will put you in the medical bay for days. In transit between systems, micro-meteorites pepper the hull constantly; your engineering crew patches and monitors around the clock. A sustained impact event can breach the hydroponics bay, destroying the crew's food supply and turning a routine survey into a race against starvation.

**Core emotional target:** the feeling of being a very small light in an immeasurably dark forest, pressing forward because the mission demands it.

---

## 2. Elevator Pitch

> You are the Commander. Six specialists, one ship, no roadmap. Every star system is procedurally generated. Every planet is different. Your crew will get hungry, tired, and frightened. You will find things that make silence seem like a mercy. Keep the mission going as long as you can.

---

## 3. Core Gameplay Loop

```
Spacecraft (orbit)
    │
    ├─ Navigate solar system → select target planet
    ├─ Load shuttle manifest (crew + equipment)
    │
    ▼
Shuttle descent → landing approach (manual flight)
    │
    ▼
Planet surface (procedural map)
    │
    ├─ Explore terrain, collect samples
    ├─ Deploy equipment (miners, scanners, field labs)
    ├─ Manage crew vitals (food, stamina, health, mood, O2)
    ├─ Trade with / direct crew NPCs
    ├─ Discover anomalies, artefacts, ruins
    │
    ▼
Shuttle ascent → return to spacecraft
    │
    ├─ Analyse samples (Science Analyser → reports → Research Papers puzzle)
    ├─ Repair hull damage, refuel
    ├─ Process ore (Smelter, 3D Printer)
    ├─ Recover crew in medical bay, sleep
    │
    ▼
Interstellar jump → new system  (star-streak animation → flash → new planet)
    └─ (loop)
```

The loop rewards thoroughness. Rushing a survey costs resources and misses anomalies. Staying too long exhausts the crew and depletes O2 reserves.

---

## 4. Feature Status

### ✅ Features Done

#### Core Systems
- **Save / Load system** — JSON slot files (3 slots), SaveManager autoload, slot manifest with timestamp/play-time/systems-visited. Save/Load UI: SaveLoadPanel (hover effects, overwrite confirmation). PauseMenu ESC toggle during gameplay. Save works from both spacecraft and planet surface (map flush before serialization).
- **Balance configuration system** — `balance.json` with all tunable rates; difficulty key for future easy/hard variants. `Global.bget()` reads nested keys with defaults.
- **Player customization** — skin, hair, beard, clothing, colours; persisted to save file and restored on load.
- **Text size accessibility** — three scale options (Normal 1.0×, Large 2.0×, X-Large 3.0×) configured in `data/ui.json`; selected from the Customize screen; persisted to `player.json`. `Global.fs(n)` multiplies any hardcoded font size by the active scale; applied to every label across all panels, NPCs, machines, and HUD elements.
- **Player vitals** — HP, Food, Stamina (instant + daily), Mood, O2 tracked in real time; serialised across scene changes via `Global.player_vitals` / `Global.eva_oxygen`.
- **Context system** — `ActionComponent.Context { NONE, SURFACE, SHUTTLE, SPACECRAFT }` gates item use per scene; hand slots tint grey for invalid context.
- **Skills system** — 8 skills (biology, cooking, engineering, navigation, piloting, science, sculpting, strength), levels 1–100, XP curve `floor(100 × level^1.5)`; shared between player and NPCs via `SkillComponent`.
- **Time warp** — 5 selectable speeds (×1, ×5, ×10, ×50, ×100).

#### Spacecraft
- **Spacecraft base scene** — top-down deckplan with all stations positioned and interactable.
- **Ship storage** — 2000-capacity hold; drag-and-drop inventory panel.
- **Shuttle manifest** — crew + equipment selection before descent.
- **O2 refill station** — refills EVA suit from shuttle O2 tanks (500 units max).
- **Bed / Medical Bed** — 8-hour sleep (8 real seconds); standard +10 HP, medical +20–40 HP; daily stamina restored to 100%; Medic bonus: active when Medic Torres is on board.
- **Solar navigation** — top-down orrery, travel between planets, fuel cost (chemical fuel + xenon, 40 and 10 units/AU). Blocked when player is on the surface.
- **Interstellar navigation** — jump to new star systems; fuel cost (exotic matter + dark energy, 50/jump). Blocked when player is on the surface or shuttle is deployed. On jump: 2-second animation — stars stretch into horizontal streaks, a blue-white flash fills the screen, current planet shrinks away, new planet fades in.
- **Hydroponics system** — passive food production on board; `hydroponics_active` flag in save.
- **Control room panel** — mission briefing, planet info, crew assignment.
- **Mission briefing panel** — crew task pre-assignment before descent.
- **Survey results panel** — displays discovered resources per planet.
- **Science Analyser** — active station; player deposits field samples (mineral, atmospheric, biological) and triggers analysis to produce typed research reports. Report types: Geological, Thermodynamic, Fauna, Flora, Microbiology. Processing consumes the source sample. Opens into Research Papers or Tech Tree via footer buttons.
- **Research Papers puzzle** — grid board (16 × 11 cells) accessible from the Science Analyser. Reports are converted into science papers with typed connector ports (Geology, Flora, Fauna, Thermodynamic, Microbiology, General wildcard). Player places papers on the board, aligns matching OUT→IN ports between adjacent cells, and rotates papers (`[R]`) to build connected chains. When the largest chain's cumulative value ≥ a tech's `research_points` threshold, that tech is discovered and `tech_discovered` signal fires. Papers on the board are automatically returned to the player's hand before any scene change (shuttle descent or interstellar jump).
- **Tech Tree** — accessible from Science Analyser; displays branching research paths with requirements and unlock rewards.

#### Planet Surface
- **Procedural tile map** — DNA-propagation generator, 256×256 tiles, 64 px/tile, three TileMapLayers (base terrain, biome detail, fine detail). `data/biome_seeds.json` drives per-type parameters.
- **Multi-chunk planet maps by gravity:**
  - Small (gravity ≤ 0.35 g): 1 chunk (256×256)
  - Medium (0.35–0.70 g): 5 chunks — centre + N, S, W, E (cross pattern, ~768×768 effective)
  - Large (≥ 0.70 g): 9 chunks — full 3×3 grid (~1280×1280 effective)
- **Deferred background generation** — centre chunk generated `call_deferred` while landing selection shows; extra chunks generated one per frame (`await get_tree().process_frame`); `_center_ready` flag blocks landing until terrain is ready.
- **Planet map persistence** — `Global.planet_map_cache` keyed by `system_seed + planet_index`; revisiting a planet restores the exact first-visit state. Cache serialised in save file.
- **Landing approach** — manual shuttle flight (thrust/rotate/brake) to select landing zone before crew deploys.
- **Day/night cycle** — four phases (day, dusk, night, dawn) with ambient lighting changes.
- **Cloud shadows** — atmospheric planets have drifting cloud blobs; intensity, count, and speed vary by atmosphere type; bounds scale with planet size.
- **Wind system** — per-planet wind vectors drive cloud drift; storms can push beyond baseline.
- **Tile movement modifiers** — terrain type slows movement (water, lava, ice, dense vegetation).
- **Navigation mesh** — auto-generated NavigationRegion2D; area scales with planet chunk count.
- **Surface equipment deployment** — drag-and-drop from inventory/hand slot onto surface; `DeployedEquipment` node persists position; equipment cache serialised in save file.
- **Per-planet atmospheric sample cap** — max 3 per planet; tier formula using biology/engineering/science/danger/anomaly stats.
- **Survey system** — resource discovery per planet type; tiered results stored in `Global.planets_surveyed`.
- **Sculpting system** — terrain sculpting tool with panel UI.
- **Disaster / weather manager** — `disaster_manager.gd` triggers surface events.

#### NPC & AI
- **Crew NPC system** — 6 permanent crew (Dr. Chen, Dr. Vasquez, Dr. Okafor, Eng. Reyes, Eng. Park, Medic Torres); fixed identity with procedural skill variance (±1 per skill on spawn); roles: Scientist, Engineer, Medic.
- **NPC vitals** — HP, Food, Mood, Daily Stamina tracked in real time; bars shown above head only when any stat < 50%.
- **NPC name labels** — floating name tag appears above the NPC on mouse hover. Rendered in a screen-space CanvasLayer (layer 10) to remain crisp at all camera zoom levels; position tracked each frame via `get_canvas_transform()`. Font size scales with the active text size setting.
- **NPC AI — Neural Network (Primary)** — `neural_network3.gd` + `action_selection2.gd`; trained weights in `data/AI/NN/nn_action_selection.json`; general training data in `data/AI/general_train_data.json`.
- **NPC AI — Finite State Machine (Secondary)** — `finite_state_machine.gd` dispatcher with states:
  - `fsm_eat.gd` — navigate to food source, eat
  - `fsm_sleep_in_bed.gd` — find and sleep in standard bed
  - `fsm_sleep_in_medical_bed.gd` — find and sleep in medical bed
  - `fsm_work.gd` — general work task
  - `fsm_cryogenics.gd` — cryosleep state
  - `fsm_socialize.gd` — social interaction between crew
  - `fsm_explore.gd` — surface exploration behaviour
  - `fsm_idle.gd` — default idle state
  - `fsm_pathfinding.gd` — navigation helper
  - `fsm_get_prize.gd` / `fsm_return_prize.gd` — resource collection loop
- **Social component** — `social_component.gd` tracks inter-crew relationships.
- **NPC pathfinding** — NavigationAgent2D on surface and spacecraft.
- **NPC trade** — interact `[E]` near crew member to open equipment transfer panel.
- **Team system** — add/remove crew to surface team; team panel (top-right HUD); team carry capacity stacks.

#### Progression & Mission
- **Profile signature** — per-planet value built from biology/engineering/science/danger/anomaly; stored in save.
- **Mission tasks** — `Global.mission_tasks` dict; completed research list tracked in save.
- **Cryogenics** — `go_to_cryogenics` mission flag; `fsm_cryogenics` FSM state.

#### Procedural Generation
- **Stellar system generation** — star types (M, K, G, F, A, B, red_giant) with frequency weights; habitable zone boundaries from Kopparapu 2013.
- **Zone system** — 5 concentric zones (Inferno, Hot, Goldilocks, Cold, Frozen); planet type weights per zone per star type from `data/solar_systems.json`.
- **Planet type anomalies** — 9 anomaly types (Runaway Greenhouse, Extreme Tidal Heating, Subsurface Ocean, Atmospheric Stripping, Terminator Zone, Ocean World, Extreme Eccentric Orbit, Ancient Biosphere, Exotic Atmosphere) with independent per-planet probabilities.
- **Moon pseudo-Goldilocks** — gas giants in Cold/Frozen zones have 20% chance of interesting moons (VOLCANIC, OCEANIC, FROZEN) via tidal heating and radiogenic mechanisms.
- **Per-planet stats** — atmosphere, temperature, fertility, water coverage, life signatures, volcanic activity, gravity, hazard level, anomaly detected, profile signature.
- **Deterministic seeds** — all content reproducible from `Global.system_seed`; chunk seeds `system_seed ^ (planet_index * 1337) ^ (chunk_idx * 999983)`.

#### Items & Inventory
- **Item database** — `data/items.json`; single source for metadata, sprite atlas, context rules, descriptions.
- **Inventory component** — weight-based; drag-and-drop UI; stack management.
- **Equipment** — Geological Scanner, Atmospheric Sampler, EVA Suit, Portable Miner, Repair Kit, Bio Scanner, Radiation Detector, Med Kit, Survival Pack, Field Lab Kit, Scanner Module, Large Batteries, Portable Solar Panel, Sculpting Tools.
- **Resources** — Iron Ore, Aluminium Ore, Copper Ore, Silica, Graphite, Titanium Ore, Lithium Ore, Cobalt Ore, Tungsten Ore, Rare Metals Ore, Beryllium Ore, Platinum Ore, Thorium Ore, Uranium Ore, Iridium Ore, Plutonium Ore; Water, Xenon Propellant, Oxygen Tanks, Food Rations.
- **Drag-and-drop** — shuttle ↔ player transfers; hand slot → world surface placement for deployables; CanvasLayer z=2 overlay catches world-drop targets.
- **Hand slots** — two hand slots `[1]`/`[2]`; `[E]` uses active item; context-gated use.
- **Eat panel** — select food item from inventory to consume.

#### UI & HUD
- **Vitals HUD** — always-visible HP/Food/Stam/Daily/O2 bars (bottom-left).
- **Clock / day indicator** — top-right.
- **Inventory / skills panel** — full-screen overlay `[I]`; Character Skills sub-panel has a scrollable list when content overflows at large text sizes.
- **Pause menu** — ESC toggle during gameplay; save/load access.
- **Save/Load panel** — 3 slots, hover effects, overwrite confirmation, play time display.
- **Sleep overlay** — uninterruptible 8-second sequence with progress bars.
- **Sculpting panel** — tool options for terrain editing.
- **Game over screen** — `game_over.gd`.
- **Customize screen** — skin, hair, beard, clothing, colours, and TEXT SIZE setting (reads options from `data/ui.json`; selection persisted to save file).

#### Spacecraft Stations (Stubbed — interaction exists, gameplay not implemented)
- **Biotech lab** — analyse biological specimens; develop countermeasures for alien pathogens; requires Biology + Science skill combination.

---

### 🔲 Features Planned

#### Spacecraft Stations (Stubbed — interaction exists, gameplay not implemented)
- **Quantum Lab** — high-tier analysis of exotic artefacts; decrypt alien data patterns; gate for Dark Forest narrative revelations.
- **Electronics** — craft/repair electronic components; upgrade equipment; Engineering-skill-gated recipes.
- **3D Printer** — fabricate equipment from raw materials; Engineering skill determines recipe access and output quality.
- **Smelter** — refine metal and exotic ores into stock for printer and repair; Engineering skill determines yield.
- **Probe Designer** — Design probes that can land on non landable planets, send to other planets in the solar system to get data and research reports; Engineering skill determines yield.

#### Probe Designer
- **Probe Engine** — Land and send data, Land and return, move to another system, send data, return.
- **Probe Sensors** — Atmosphere, Microbiology, Geological, Fauna and Flora.
- **Probe Anthenas** — Send data back.
- **Probe Heat and Environment shields** — Protect the probe.
- **Probe Plan** — What the probe is going to do: Move to another planet, entering atmosphere, land, return to orbit, return to main spacecraft, transmit data.

#### Hazard Systems
- **Alien pathogen system** — exposure detection on worlds with `life_detected = true` or high biology score; symptom progression (latency → drain → critical); Biotech countermeasures; Biology skill determines recovery speed.
- **Hull damage / micro-meteorite events** — continuous low-level impacts in deep space; `disaster_manager` triggers sustained impact events; cascading targets (hull plating, engine nacelles, Alcubierre drive, hydroponics bay); Engineering repair loop.
- **Hydroponics bay damage** — breach event halts passive food production; food store depletion accelerates; Engineering repair required.
- **Radiation damage** — prolonged exposure to high-radiation formations drains HP; `radiation_detector` already flags anomalous sources; permanent stat reduction at extreme doses.
- **Toxic atmosphere exposure** — novel compounds flagged as unknowns by sampler; EVA suit filters known toxins; suit integrity + Engineering skill gate protection.

#### Surface Content
- **Alien anomaly generation** — unusual structures, signals, and artefacts procedurally placed on surface; driven by `anomaly_detected` planet flag; anomaly types vary by planet type (ruins, monoliths, signal beacons, impact craters with impossible radiation, deliberate excavation sites).
- **Alien artefact interaction** — collectible surface objects; composition unknown; Quantum Lab required for analysis; each artefact contributes to Profile Signature.
- **Life detection gameplay** — `life_detected` flag triggers surface bio-scanner events; micro-organism samples for Biotech analysis; macrofauna encounters.
- **Resource output from Portable Miner** — time-based ore production; deposit to nearby container or shuttle hold; rate scales with Engineering skill; battery/solar panel power dependency.

#### Research & Progression
- **Lore progression** — discoveries accumulate into the "Silence Index"; crew logs evolve with mission progress; major finds permanently change crew dialogue context.
- **Profile Signature gameplay** — threat-meter mechanic; rises with high-energy transmissions, artefact analysis, and anomaly interaction; at high values, unknown consequences begin occurring.
- **XP gain from field actions** — skills currently defined but XP award calls not yet wired to all relevant actions.

#### NPC & Crew
- **Crew death and consequences** — permadeath or incapacitation; mission impact (losing Medic reverts Medical Bed to standard HP; losing Engineer slows repairs); crew log entry generated.
- **Dialogue system** — crew conversations that evolve with mission progress; context-aware; crew members reference events from save data (planets visited, anomalies found, crew casualties).
- **Inter-crew social dynamics** — `social_component` exists; relationship values influence work efficiency and morale events; conflict/bonding system.
- **Morale events** — triggered by low daily stamina, food shortage, anomaly discoveries, or crew death; affect mood and daily stamina drain rates.

#### Combat / Threat
- **Combat / hostile encounters** — implied by shield generator and explosive charges in items.json; no hostile AI yet implemented; planned as a late-game escalation tied to Profile Signature threshold.
- **Shield generator** — deployable surface item; absorbs incoming damage; Engineering-skill-dependent uptime.

#### Special World Types
- **Gas giant interactions** — currently view-only from orbit; planned: orbital-only science events (atmospheric probe, cloud sampling via shuttle); no surface landing.
- **Frozen world subsurface** — `OCEANIC` anomaly in Frozen zone implies subsurface ocean; planned: drill equipment to access; different resource set and life-detection mechanics.

#### Meta / Platform
- **Difficulty system** — `_difficulty` key in `balance.json` exists but only `"normal"` is tuned; easy and hard variants planned.
- **Crew roster expansion** — current 6 are fixed; planned: optional crew recruitment at deep-space stations or derelict vessels.

---

## 5. Scenes & Locations

### 5.1 Spacecraft (spacecraft_base.tscn)

The home base between planets. The player and all six crew members move freely on a top-down deckplan. Key interactables:

| Station | Status | Purpose |
|---|---|---|
| Solar Navigation Computer | Active | Travel between planets in the current system |
| Interstellar Navigation Computer | Active | Jump to a new star system (blocked while on surface) |
| Planet Information Computer | Active | Review current planet stats |
| Briefing Table | Active | Assign crew tasks before descending |
| Shuttle | Active | Open BOARD/CARGO panel; board to descend |
| Ship Storage | Active | Main cargo hold (2000 capacity) |
| O2 Refill Station | Active | Refill EVA suit from shuttle tanks (500 units) |
| Bed | Active | 8-hour sleep; +10 HP, daily stamina restored |
| Medical Bed | Active | 8-hour sleep; +20–40 HP (medic bonus) |
| Science Analyser | Active | Convert field samples into typed research reports; access Research Papers puzzle and Tech Tree |
| Electronics | Stubbed | Craft and repair electronic components |
| Biotech | Stubbed | Biological analysis; develop pathogen countermeasures |
| Quantum Lab | Stubbed | High-tier artefact analysis; Dark Forest lore gate |
| 3D Printer | Stubbed | Fabricate equipment from raw materials |
| Smelter | Stubbed | Refine ore into usable stock |

### 5.2 Solar System View (solar_system_generator.tscn)

A top-down orrery showing the star, planets, and their orbits. The player moves the spacecraft to a planet's orbit to select it as a destination. Planets are procedurally generated per system seed: type, atmosphere, temperature, water coverage, fertility, life signatures, volcanic activity, gravity, and hazard level. Gas giants and frozen worlds appear at appropriate distances.

### 5.3 Interstellar View (interstellar_generator.tscn)

A starfield view for jumping between systems. Fuel type (exotic matter + dark energy) limits jump frequency. Each jump generates a new solar system from a new seed. The destination star type influences what planets are generated. Micro-meteorite density varies by region — dense interstellar clouds increase hull wear between jumps.

**Jump animation:** when the jump is confirmed, a 2-second transition plays: stars stretch into horizontal streaks (flash_t 0→1), a blue-white overlay blooms to full opacity, the current planet shrinks to nothing, then the overlay fades and the new planet rises into view. The animation is seeded from `Global.system_seed` change detection in `_process()` — reliable across all code paths that trigger a jump.

### 5.4 Planetary Surface (world.tscn)

A procedurally generated tile map. Three tile layers: base terrain, biome detail, and fine surface detail. The player, shuttle, and crew NPCs all exist in this scene.

**Map size by planet gravity:**

| Size | Gravity | Chunks | Effective area |
|---|---|---|---|
| Small (moon) | ≤ 0.35 g | 1 (centre) | ~256×256 tiles |
| Medium | 0.35–0.70 g | 5 (cross) | ~768×768 tiles |
| Large | ≥ 0.70 g | 9 (3×3 grid) | ~1280×1280 tiles |

Extra chunks generate in the background (one per frame) while the player selects a landing zone, so the full map is ready before boots hit the ground.

---

## 6. Planet Types

| Type | Base Terrain | Character |
|---|---|---|
| Arid | Rocky grey | Dry cracked basins, dust patches, stone outcrops |
| Desert | Sandy tan | Dunes, rare oasis pools, eroded orange rock |
| Oceanic | Deep blue | Ocean floor, small green islands, submerged rock |
| Volcanic | Dark brown | Solidified lava plains, obsidian, lava flows |
| Terrestrial | Dark green | Lush forest, rivers, dirt paths, mountain stone |
| Frozen | Light grey | Snow/ice surface, frozen ocean cracks, rock outcrops |

*(Gas Giant: no surface; viewed only from orbit.)*

---

## 7. Stellar Systems & Habitable Zones

Planet type distribution is driven by **stellar physics**, not random chance. All zone boundaries and planet weights are stored in `data/solar_systems.json` (sources: Kopparapu et al. 2013 ApJ 765:131; Heller & Armstrong 2014; Heller & Barnes 2013).

### Star Types

| ID | Name | Frequency | Colour | HZ inner (AU) | HZ outer (AU) | Lifespan (Gyr) |
|---|---|---|---|---|---|---|
| M | Red Dwarf | 76 % | Deep orange | 0.15 | 0.35 | 45 – 200 |
| K | Orange Dwarf | 12 % | Orange | 0.41 | 0.97 | 15 – 70 |
| G | Yellow Dwarf ☉ | 7 % | Yellow | 0.75 | 1.77 | 7 – 15 |
| F | Yellow-White | 3 % | Pale yellow | 1.30 | 3.06 | 2 – 7 |
| A | White Star | 0.6 % | Blue-white | 3.36 | 7.91 | 0.5 – 2 |
| B | Blue Giant | 0.1 % | Blue | 23.7 | 55.9 | 0.01 – 0.5 |
| red_giant | Red Giant | rare | Deep red | 10.6 | 25.0 | 0.1 – 2 |

All HZ boundaries computed from the Kopparapu 2013 formula `d = √(L / Seff)` AU with optimistic limits (Recent Venus inner Seff = 1.776; Early Mars outer Seff = 0.320). Snow line at `2.7 × √(L)` AU marks the outer boundary of the Cold Zone and the start of gas giant territory.

### Zone System

| Zone | Character | Typical surface temp |
|---|---|---|
| **Inferno** | Extreme heat — atmosphere stripped, bare rock or lava | 600 – 3 000 °C |
| **Hot** | Too hot for surface liquid water; dense CO₂/SO₂ atmospheres possible | 100 – 600 °C |
| **Goldilocks** | Liquid water stable on the surface; biospheres possible | −30 – 80 °C |
| **Cold** | Surface water frozen; subsurface liquid possible via geothermal/tidal heat | −130 – −30 °C |
| **Frozen** | Beyond the volatile frost line; gas giants form here; ice moons dominate | −230 – −130 °C |

### Planet Type Weights by Zone (G-star reference)

| Zone | VOLCANIC | ARID | DESERT | OCEANIC | TERRESTRIAL | GAS_GIANT | FROZEN |
|---|---|---|---|---|---|---|---|
| Inferno | **55** | 30 | 15 | — | — | — | — |
| Hot | 18 | 28 | **38** | — | 10 | 6 | — |
| Goldilocks | 6 | 20 | 14 | 22 | **35** | 3 | — |
| Cold | — | 25 | 20 | 3 | 12 | 2 | **38** |
| Frozen | — | 6 | 6 | — | — | **40** | 48 |

### Moon Pseudo-Goldilocks

Gas giants in the **Cold** or **Frozen** zone have a 20 % chance of hosting an interesting moon. Moons bypass stellar irradiation through:

| Mechanism | Real example | Moon type in game |
|---|---|---|
| Tidal heating (extreme) | Io — lava lakes, sulphur plumes | `VOLCANIC` |
| Tidal heating (moderate) + subsurface ocean | Europa, Enceladus | `OCEANIC` |
| Dense N₂-CH₄ atmosphere | Titan — hydrocarbon lakes | `FROZEN` |
| Weak tidal + radiogenic heating | Ganymede — deep internal ocean | `FROZEN` |

### Anomalies

After a base planet type is assigned, an anomaly roll can override it.

| Anomaly | Probability | Overrides to | Real basis |
|---|---|---|---|
| Runaway Greenhouse | 8 % | `VOLCANIC` | Venus — 462 °C despite HZ placement |
| Extreme Tidal Heating | 5 % | `VOLCANIC` | Io — orbital resonance with Jupiter |
| Subsurface Ocean | 10 % | `OCEANIC` | Europa — 100 km ocean under ice |
| Atmospheric Stripping | 12 % | `ARID` | Mars — magnetosphere lost ~3.9 Gya |
| Terminator Zone Habitation | 6 % | `TERRESTRIAL` | Modelled for TRAPPIST-1 planets |
| Ocean World (comet delivery) | 7 % | `OCEANIC` | Theoretical ocean planets (Léger 2004) |
| Extreme Eccentric Orbit | 8 % | `DESERT` | HD 20782 b — eccentricity 0.97 |
| Ancient Biosphere (sci-fi) | 3 % | `ARID` | Mars Noachian wet period (speculative) |
| Exotic Atmosphere (sci-fi) | 4 % | `TERRESTRIAL` | Non-standard photochemistry |

**Design intent:** anomalies are the primary source of narrative tension at the planetary level. A `VOLCANIC` world in the Goldilocks zone of a K-dwarf begs explanation. An `OCEANIC` world in the Frozen zone implies something is keeping it warm. The scanner will tell the crew the surface conditions; it will not tell them why.

### Star-Specific Flavour

- **M dwarf**: HZ planets likely tidally locked — permanent day side / night side. One survivable strip at the terminator. High XUV flare activity strips atmospheres over Gyr. Very long lifespan (45–200 Gyr).
- **K dwarf**: Statistically the best candidate for complex life — minimal tidal locking, low flare activity, 15–70 Gyr lifespan ("superhabitable"; Heller & Armstrong 2014).
- **G dwarf**: Earth-analogue reference. Snow line at 2.7 AU; gas giant formation beyond that line.
- **F dwarf**: Elevated UV; HZ reaches asteroid-belt distances (1.3–3.1 AU). Shorter lifespan.
- **A star**: Short-lived (0.5–2 Gyr). HZ at 3.4–7.9 AU coincides with gas giant territory. Intense UV.
- **B giant**: Extremely rare, lifespan 10–500 Myr. Lethal ionising radiation at all distances. Sci-fi use: pre-supernova ruins, extreme hostile environments.
- **Red giant**: Post-main-sequence. Former inner planets scorched; former ice-moon systems now potentially habitable for ~0.1–2 Gyr. The HZ has migrated outward to 10.6–25 AU.

---

## 8. Player Character

**Role:** Commander  
**Controls:** WASD / Arrow keys, Camera zoom, Sprint (Shift)

### Hand Slots

Two item slots displayed bottom-left of the HUD, next to the vitals bars.

- `[1]` selects left hand, `[2]` selects right hand
- `[E]` uses the active hand item (context-gated — some items only work on surface or spacecraft)
- Drag equipment from inventory onto a hand slot to equip it
- Drag from a hand slot onto the world surface to **place** deployable items (e.g. Portable Miner)
- Context tint: greyed when the item cannot be used in the current scene

### Vitals HUD

Always-visible compact bar panel, bottom-left:

| Bar | Colour | Range | Notes |
|---|---|---|---|
| HP | Red | 0–100 | Starvation, fatigue bleed, alien pathogens, and hull breach events drain health |
| FOOD | Orange | 0–100 | Drains ~0.05/s; hits health at 0; hydroponics bay loss accelerates depletion |
| STAM | Cyan | 0–100 | Short-term; drains while sprinting, regens at rest |
| DAILY | Blue | 0–100 | Long-term fatigue; only sleep restores it |
| O2 | Sky blue | 0–100 | EVA suit oxygen; drains on planet surface; refill at shuttle O2 station |

Instant stamina regen cap is linked to daily stamina — an exhausted character cannot fully recover between sprints. Mood is tracked internally and affects the wellbeing score; at low daily stamina, mood degrades and eventually health suffers.

---

## 9. Crew & Team System

### Crew Roster

Six permanent crew members, loaded from `data/npcs.json`. Each has a fixed identity with procedural skill variance (±1 per skill on spawn).

| ID | Name | Role | Standout Skills | Character Note |
|---|---|---|---|---|
| 0 | Dr. Chen | Scientist | Science 6, Biology 4 | Astrobiologist; survivor of a prior silent expedition; never discusses what they found |
| 1 | Dr. Vasquez | Scientist | Science 5, Biology 3 | Geochemist; created the "Silence Index" — his own model's conclusions trouble him |
| 2 | Dr. Okafor | Scientist | Science 7, Biology 5 | Xenobiologist; three prior surveys; one mission report classified at a level that does not officially exist |
| 3 | Eng. Reyes | Engineer | Engineering 6, Piloting 5 | Structural systems; four hull breaches patched; keeps a family photo on every console |
| 4 | Eng. Park | Engineer | Engineering 5, Navigation 4 | Communications; first deep-space posting; has been logging an unexplained background noise pattern for six weeks |
| 5 | Medic Torres | Medic | Biology 7, Cooking 5 | Physician and nutritionist; present at the only confirmed xenobiological contamination event; keeps a second encrypted medical log; unanimously considered the best cook on board |

### Surface Teams

The player can take any number of crew members on a surface mission. Selected NPCs appear in the **Team Panel** (top-right HUD, below the clock). Each team member increases the player's total carry capacity by their own `max_weight` value. The TEAM button toggles the panel; crew can be added or removed at any time. A "STOP TEAM" button clears the current team.

NPCs use `NavigationAgent2D` for pathfinding on the surface. They are interactable via `[E]` — approaching a crew member opens a trade dialogue allowing equipment transfers.

### Medical Bed Bonus

When a crew member with the Medic role is on board the spacecraft, sleeping in the Medical Bed restores health at twice the normal medical rate (40 HP per sleep vs. 20 HP). Medic Torres specifically is the only crew member whose presence activates this bonus.

---

## 10. Skills System

Eight skills, all shared between player and NPCs via `SkillComponent`. Levels 1–100.

| Skill | Key Use |
|---|---|
| Piloting | EVA suit proficiency, grappling hook, night-vision goggles, shuttle handling |
| Navigation | Emergency beacon range, data uplink, pathfinding efficiency |
| Biology | Med kit effectiveness, bio scanner, field lab, biofluid analysis, pathogen identification |
| Engineering | Hull repairs, plasma cutter, shield generator, smelter and printer output |
| Science | Geological scanner, atmospheric sampler, quantum scanner, specimen analysis |
| Cooking | Improves the morale bonus of food; Medic Torres' cooking measurably affects crew wellbeing |
| Sculpting | Terrain sculpting efficiency and quality |
| Strength | Carry weight capacity |

**XP curve:** `floor(100 × level^1.5)` — 100 XP to reach level 2, ~10 000 XP to reach level 100. Performing relevant field actions awards XP to the matching skill.

**Starting allocation:** the Character Skills panel (shown after New Game) lets the player distribute 10 bonus points across all 8 skills (base 1, max +5 per skill). The panel is scrollable to accommodate all skills at any text size.

---

## 11. Vitals System

All characters (player and NPCs) run a `VitalsComponent` with five stats:

- **Health** (0–100): Reduced by direct damage, starvation bleed, critical fatigue, alien pathogens (planned), and toxic exposure (planned). Zero = dead.
- **Food** (0–100): Drains at 0.05/s (~33 min to empty). Starvation drains health at 0.02/s. Hydroponics bay damage cuts long-term food supply.
- **Mood** (0–100): Drains when daily stamina falls below 40%. Restored by food, sleep, and events.
- **Instant Stamina** (0–100): Sprint resource. Drains at 20/s sprinting, regens at 8/s at rest. Regen cap is linked to daily stamina.
- **Daily Stamina** (0–100): Long-term fatigue. Drains at 0.02/s (~83 min to empty). Only `sleep()` restores it. Below 20%, both mood and health drain.

NPC vitals bars appear above their heads **only when any stat drops below 50%**, keeping the world uncluttered during normal operations.

---

## 12. Sleep & Recovery

Sleep is triggered by interacting with a bed on the spacecraft. It lasts 8 real-time seconds (representing 8 game hours) and **cannot be interrupted**. The sleep overlay blocks all input until the sequence completes.

| Bed | HP Recovered | Notes |
|---|---|---|
| Standard Bed | +10 HP | Restores daily stamina to 100% |
| Medical Bed | +20 HP | Restores daily stamina to 100% |
| Medical Bed + Medic on board | +40 HP | Medic Torres must be present on the spacecraft |

A progress overlay shows sleep duration, daily stamina bar, and health bar during the sequence. On completion, the crew member is marked rested.

---

## 13. Environmental Hazards

The universe does not declare war on the crew. It simply does not know they exist — and that indifference is what makes it lethal.

### Alien Pathogens *(Planned)*

Every world that has ever hosted life carries microbial chemistry that evolved in complete isolation from Earth biology. The atmospheric analyser detects known compound classes; it does not detect the unknown. A crew member who removes their EVA suit in an apparently safe environment may show no symptoms for hours, then deteriorate rapidly. Alien viruses and bacteria are not tracked by existing medical databases. Recovery requires the medical bay and Medic Torres' expertise; Biology skill determines recovery speed. A high-tier Science Analyser result or Biotech research can produce countermeasures for recurring threats.

### Toxic Atmospheres *(Planned)*

Novel atmospheric compounds — gases with no entry in the ship's database — are flagged as unknowns by the atmospheric sampler but cannot be fully assessed without laboratory analysis. Brief exposure at low concentration causes health drain and requires medical bay rest. Prolonged or high-concentration exposure can be fatal. The EVA suit filters protect against known toxins; protection against novel ones depends on suit integrity and the crew's Engineering skill level.

### Micro-meteorite Bombardment *(Planned)*

In deep space, micro-meteorite impacts are continuous and unavoidable. The engineering crew (Reyes and Park) must conduct regular hull inspections and patch detected breaches. A sustained high-density impact event can cause cascading damage:

| Target | Consequence |
|---|---|
| Hull plating | Slow atmosphere bleed; pressure loss over time |
| Engine nacelles | Reduced thrust; increased chemical fuel consumption |
| Alcubierre drive coils | Interstellar jump disabled until repaired |
| Hydroponics bay | Food production halted; existing stores begin depleting |

Engineering skill determines repair speed. Unaddressed damage compounds.

### Radiation *(Partially planned)*

Certain planetary formations — specific crater types, volcanic mineral concentrations, and anomalous geological structures — read radiation levels far beyond natural sources. The Radiation Detector flags these before visual confirmation. Prolonged unshielded exposure drains health and eventually causes permanent stat reduction (planned).

---

## 14. Inventory & Items

Three layers of storage, all sharing the same item schema.

| Storage | Capacity | Notes |
|---|---|---|
| Ship Storage | 2000 | Full cargo hold on the spacecraft |
| Shuttle Hold | 800 | Loaded per mission from the manifest panel |
| Player Carried | 20 kg base | Personal backpack; expanded by team members' carry capacity |

Items have categories:

- **EQUIPMENT** — tools and gear that can be equipped to hand slots and used in the field
- **RESOURCES** — raw materials, liquids, gases, specimens, and consumables
- **PERSONNEL** — crew manifested in the shuttle

### Equipment

| Item | Context | Key Use |
|---|---|---|
| Geological Scanner | Surface | Reads mineral composition and tectonic stress |
| Portable Miner | Surface | Deployed by drag-and-drop onto the surface; mines resources autonomously (output planned) |
| EVA Suit | Both | Protection for toxic atmospheres and vacuum; O2 supply in hostile environments |
| Atmospheric Sampler | Surface | Traces gases and organic signatures; flags novel compounds as unknowns; cap 3 per planet |
| Bio Scanner | Surface | Detects life signatures up to 50 m |
| Radiation Detector | Surface | Gamma burst logging; some craters exceed natural limits |
| Med Kit | Both | Heals 50 HP; effectiveness scales with Biology skill |
| Survival Pack | Surface | Emergency rations (eat 30) + minor heal (10) |
| Field Lab Kit | Surface | On-site analysis of fertility, water coverage |
| Sculpting Tools | Surface | Terrain editing |
| Large Batteries | Both | Power storage for deployed equipment |
| Portable Solar Panel | Surface | Power generation for deployed equipment |
| Repair Kit | Both | Hull and equipment repair |

Items have **context gates** (`"context"` field in items.json): surface-only items cannot be used on the spacecraft and vice versa.

### Drag-and-Drop Transfers

- **Shuttle ↔ Player:** Open shuttle panel with `[E]` near the shuttle; drag equipment between shuttle hold and carried
- **Inventory / Hand → World:** Drag a Portable Miner from either the inventory or a hand slot and drop it anywhere on the planet surface to place it

---

## 15. Fuel & Propulsion

| Fuel | Max | Used For | Cost |
|---|---|---|---|
| Chemical Fuel | 1000 | In-system travel | 40 units / AU |
| Xenon | 500 | Ion thruster supplement | 10 units / AU |
| Exotic Matter | 200 | Interstellar jumps | 50 per jump |
| Dark Energy | 200 | Interstellar jumps | 50 per jump |
| O2 Tanks | 500 | EVA suit refills | consumed per refill |

Running out of chemical fuel strands the ship in-system. Running out of exotic matter + dark energy prevents interstellar jumps. Micro-meteorite damage to engines increases chemical fuel consumption (planned). Fuel replenishment comes from mined resources and planetary extraction.

---

## 16. World Generation

The map generator uses a DNA-propagation system: each "seed" carries float values for vegetable, mineral, water, and RGB channels. Seeds are planted across the map and propagate outward, blending with neighbours when delta-energy is low enough. Three passes:

1. **Base terrain** (base TileMapLayer): flood-fill + terrain seeds + river propagation
2. **Biome detail** (Layer 1): vegetation, rocky outcrops, flora — driven by `data/biome_seeds.json`
3. **Fine detail** (Layer 2): fine-grain surface features

River type, width, and direction vary by planet type. Desert planets have no rivers. Frozen planets have glacier cracks. Oceanic planets have wide ocean straits.

Extra chunks (for medium/large planets) use the same generator via a staging pattern: snapshot centre tiles → clear local area → generate → translate tiles by chunk delta → restore centre. One chunk per frame.

---

## 17. Research System

The research loop converts field work into technological progress.

### Sample Collection (Surface)
Field samples are picked up on the planet surface and stored in the player's inventory:
- **Mineral Sample** — from geological scanning or mining
- **Atmospheric Sample** — from the Atmospheric Sampler (max 3 per planet)
- **Biological Sample** — from Bio Scanner or Field Lab Kit

### Science Analyser (Spacecraft)
Samples deposited at the Science Analyser are processed into **typed research reports**:

| Report | Consumes | Science Type |
|---|---|---|
| Geological Report | Mineral Sample | Geology |
| Thermodynamic Report | Mineral Sample + Atmospheric Sample | Thermodynamic |
| Fauna Report | Biological Sample | Fauna |
| Flora Report | Biological Sample | Flora |
| Microbiology Report | Biological Sample | Microbiology |

Processing consumes the source sample(s). XP is awarded to the Science skill.

### Research Papers Puzzle
Reports are converted into **science papers** — card objects with typed connector ports — and placed on a 16×11 grid board. Connection rules:
- Each paper has a fixed **WEST input port** plus randomly generated N/E/S ports
- Port types: Geology (amber), Flora (green), Fauna (blue), Thermodynamic (red), Microbiology (purple), General (wildcard grey)
- An OUT port connects to an IN port of matching type, or either side is General
- Press `[R]` to rotate a paper, shifting which board edge each port faces
- Papers on the board are **automatically returned to hand** before any scene change (descent to surface, interstellar jump) to prevent loss

When the largest connected chain's cumulative value meets or exceeds a tech's `research_points` threshold, the tech is discovered (`tech_discovered` signal → alert shown).

### Tech Tree
Unlocked via the Research Papers puzzle. Branches into equipment recipes, stat bonuses, and narrative revelations. Accessible as a separate panel from the Science Analyser footer.

---

## 18. Narrative Design

The game's horror is environmental and diegetic. Each item description, crew biography, and planet stat is a narrative element. Understanding is never given — it accumulates.

**Running threads in existing content:**

- Dr. Chen's prior team went silent on Kepler-442b. She took notes. She still does.
- Dr. Vasquez's "Silence Index" statistically models civilisational extinction rates by star type. His own model produces a figure he finds hard to publish.
- Dr. Okafor required psychiatric re-clearance before departure. His third mission report is classified at a level that does not officially exist.
- Eng. Park has been logging an irregular cosmic background noise pattern for six weeks and has not decided whether to report it.
- Medic Torres was present at the only confirmed xenobiological contamination event in recorded history. The official report says it was contained. She keeps a second encrypted log.
- The Alien Artefact item description: *"Do not attempt to open."*
- The Quantum Scanner: *"It finds things."*
- Some mineral sample cores: *"Some layers have been deliberately torn out."*
- Some craters read radiation levels "far higher than any natural source can explain."
- Some Plutonium Ore deposits: *"Natural deposits should not exist — half-life too short. The age of what you find does not add up."*

The crew does not deliver lore. They are themselves lore — contradictions held together by professionalism and the shared decision not to say what they are all thinking.

---

## 19. Minerals & Ores

Sixteen mineable resources across four rarity tiers, all surface-context only. All produced by the Portable Miner and refined in the ship's Smelter. Rarity is a field in `items.json`.

### Common — found on most planet types

| Ore | Weight | Value | Primary Use |
|---|---|---|---|
| Iron Ore | 4 kg | 15 cr | Structural steel, hull plating, machinery |
| Aluminium Ore | 3 kg | 20 cr | Lightweight structural alloy, hull panels |
| Copper Ore | 4 kg | 30 cr | Electrical conduit, heat exchangers, sensor shielding |
| Silica | 2 kg | 18 cr | Glass, solar panels, semiconductor substrates |
| Graphite | 2 kg | 22 cr | Reactor neutron moderator, electrodes, carbon composite feedstock |

### Uncommon — requires engineering skill to identify and extract cleanly

| Ore | Weight | Value | Primary Use |
|---|---|---|---|
| Titanium Ore | 4 kg | 85 cr | Hull frames, pressure vessels, thruster components |
| Lithium Ore | 2 kg | 70 cr | Batteries, fusion breeding blankets, lightweight alloys |
| Cobalt Ore | 4 kg | 95 cr | High-temp engine superalloys, battery cathodes |
| Tungsten Ore | 6 kg | 110 cr | Thruster nozzle linings, plasma-facing components, reentry shielding |

### Rare — requires science skill; often found in geologically anomalous zones

| Ore | Weight | Value | Notes |
|---|---|---|---|
| Rare Metals Ore | 3 kg | 380 cr | Mixed lanthanides: neodymium (drive magnets), dysprosium, yttrium |
| Beryllium Ore | 2 kg | 420 cr | Neutron reflector, heat shields — **acutely toxic as dust** |
| Platinum Ore | 5 kg | 950 cr | Fuel cell catalyst, corrosion-proof contacts; outer-system reserve currency |
| Thorium Ore | 5 kg | 650 cr | Thorium-cycle fission fuel; 3× more abundant than uranium, cleaner waste |

### Very Rare — radioactive or anomalous; radiation detector will alert first

| Ore | Weight | Value | Notes |
|---|---|---|---|
| Uranium Ore | 6 kg | 1800 cr | Fissile fuel. Some formations show extraction marks that predate us. |
| Iridium Ore | 7 kg | 2400 cr | Densest natural element; thruster tips and probe casings. Found mostly at impact sites. |
| Plutonium Ore | 6 kg | 8500 cr | RTG fuel and fissile material. Natural deposits should not exist — half-life too short. The age of what you find does not add up. |

### Planet Type Affinity *(Planned — not yet wired to generator)*

| Planet Type | Likely Ores |
|---|---|
| Arid | Iron, Silica, Copper, Tungsten |
| Desert | Silica, Aluminium, Iron, Rare Metals |
| Oceanic | Cobalt, Lithium, Platinum, Graphite |
| Volcanic | Iron, Titanium, Tungsten, Uranium, Iridium |
| Terrestrial | Iron, Aluminium, Copper, Cobalt, Graphite |
| Frozen | Lithium, Beryllium, Thorium, Plutonium |

Radioactive ores (uranium, thorium, plutonium) are always flagged by the Radiation Detector before visual confirmation. Beryllium, while not radioactive, requires sealed handling per its hazardous tag.

---

## 20. UI Summary

| Element | Location | Toggle |
|---|---|---|
| Vitals bars (HP / Food / Stam / Daily / O2) | Bottom-left, always visible | — |
| Hand slots [1] / [2] | Bottom-left, right of vitals | — |
| Clock / day-night indicator | Top-right | — |
| Team panel | Top-right, below clock | `TEAM` button |
| Inventory / Skills panel | Full-screen overlay | `[I]` |
| Character Skills (new game) | Full-screen overlay, scrollable | After "New Game" |
| Shuttle panel (BOARD / CARGO) | Full-screen overlay | `[E]` near shuttle (surface) |
| Trade panel | Full-screen overlay | `[E]` near NPC |
| Eat panel | Full-screen overlay | Food item use |
| Sleep overlay | Full-screen, uninterruptible | Auto on bed interaction |
| Save / Load panel | Full-screen overlay | PauseMenu or MainMenu |
| Research Papers board | Full-screen overlay | Science Analyser → "Research Papers" |
| Tech Tree panel | Full-screen overlay | Science Analyser → "Tech Tree" |
| NPC name labels | Above NPC (screen-space) | Mouse hover |
| NPC vitals bars | Above NPC heads | Auto: shown below 50% |
| Text size setting | Customize screen | Main menu → Customize |

All HUD elements live on a CanvasLayer at z=2, above the day/night overlay (z=1) and the world tiles (z=0). NPC name labels use a dedicated per-NPC CanvasLayer (layer 10) that tracks the NPC's world position each frame — this keeps labels crisp regardless of camera zoom.

---

## 21. Technical Notes

| Concern | Approach |
|---|---|
| Scene architecture | Three top-level scenes: `world.tscn` (surface), `spacecraft_base.tscn` (ship), `solar_system_generator.tscn` (orbit) |
| Shared components | `SkillComponent`, `VitalsComponent`, `InventoryComponent`, `ActionComponent`, `MovementModifierComponent`, `SocialComponent` — all `class_name` nodes attached as children |
| Context system | `ActionComponent.Context { NONE, SURFACE, SHUTTLE, SPACECRAFT }` gates item use per scene |
| Item database | `data/items.json` — single source of truth for item metadata, sprite atlas coordinates, context rules, and descriptions |
| Interactables database | `data/interactables.json` — all spacecraft station definitions: sprite atlas coordinates, interaction area, ship position, action callback |
| Stellar zone database | `data/solar_systems.json` — star types, zone boundaries (AU), planet type weights per zone, moon habitability rules, anomaly definitions; sources: Kopparapu 2013, Heller & Armstrong 2014 |
| NPC data | `data/npcs.json` — crew manifest loaded at startup into `Global.crew`; spawners and `NPC._init_skills()` read from here |
| Balance config | `data/balance.json` — all tunable rates and thresholds; `Global.bget()` reads nested keys with defaults |
| UI scale config | `data/ui.json` — text size options list (`label`, `scale` pairs); loaded into `Global.ui_options` at startup; active scale stored in `Global.ui_scale` and persisted to `player.json` |
| Font scaling | `Global.fs(n: int) -> int` — multiplies any hardcoded pixel font size by `Global.ui_scale`; called at every `add_theme_font_size_override()` site across all panels, NPCs, and machines |
| NPC labels | Per-NPC `CanvasLayer` (layer 10, `follow_viewport_enabled = false`); offset updated each `_process()` frame via `get_canvas_transform() * global_position`; renders at screen resolution regardless of camera zoom |
| Jump animation | `SpacecraftBackground.star_flash_t` drives streak width and blue-white overlay alpha; `planet_scale` drives fade-out/fade-in; triggered by `Global.system_seed` change detection in `_process()` (catches all jump code paths including `interstellar_generator.gd`) |
| Map cache | `Global.planet_map_cache[system_seed][planet_index]` — keyed by system seed + planet index; all chunks captured in a single `get_used_cells()` pass across all three TileMapLayers |
| Chunk seeds | `system_seed ^ (planet_index * 1337) ^ (chunk_idx * 999983)` — unique per-chunk, deterministic, reproducible |
| Vitals persistence | `Global.player_vitals` (serialized dict) and `Global.eva_oxygen` carry player state across scene changes |
| Shuttle resources | `Global.shuttle_o2` (max 500) tracks oxygen tank level; consumed by EVA refills on surface and spacecraft |
| Drag-and-drop | All HUD elements share CanvasLayer z=2; `MOUSE_FILTER_PASS` overlay at z=-1 catches world-placement drops that miss HUD panels |
| Procedural generation | DNA propagation system in `MapGeneratorComponent`; biome parameters driven by `data/biome_seeds.json` |
| Save format | JSON slot files at `user://saves/slot_N.json`; manifest at `user://saves/manifest.json`; version field for migration |
| Web export compatibility | All Label/Button text uses ASCII-only characters — Godot's bundled web font does not include extended Unicode glyphs (arrows, check marks, snowflake, warning triangle) |
| Navigation guards | `Global.can_jump()` and `Global.can_travel()` both check `Global.player_on_surface` first; jumping or travelling while the crew is on the surface is blocked at the UI and logic level |
| Research paper safety | `ResearchPanel.save_board_to_hand()` is called before every scene change that leaves the spacecraft (shuttle descent, interstellar jump) to return any papers on the board to `Global.science_papers` |
