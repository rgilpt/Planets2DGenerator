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

**Core emotional target:** the feeling of being a very small light in an immeasurably dark forest, pressing forward because the mission demands it.aaaaaaaa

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
    ├─ Analyse samples (Science Analyser, Quantum Lab, Biotech)
    ├─ Repair hull damage, refuel
    ├─ Process ore (Smelter, 3D Printer)
    ├─ Recover crew in medical bay, sleep
    │
    ▼
Interstellar jump → new system
    └─ (loop)
```

The loop rewards thoroughness. Rushing a survey costs resources and misses anomalies. Staying too long exhausts the crew and depletes O2 reserves.

---

## 4. Scenes & Locations

### 4.1 Spacecraft (spacecraft_base.tscn)

The home base between planets. The player and all six crew members move freely on a top-down deckplan. The ship contains a hydroponics bay that sustains the crew's long-term food supply; micro-meteorite damage to this section is a serious mid-game threat. Key interactables:

| Station | Action | Purpose |
|---|---|---|
| Solar Navigation Computer | `show_solar_navigation` | Travel between planets in the current system |
| Interstellar Navigation Computer | `open_interstellar_nav` | Jump to a new star system |
| Planet Information Computer | `show_planet_information` | Review current planet stats |
| Briefing Table | `open_mission_briefing` | Assign crew tasks before descending |
| Shuttle | `enter_shuttle` | Board the shuttle to descend |
| Science Analyser | `open_science_analyser` | Process field data and specimens |
| Electronics | `open_electronics` | Electronics crafting and repair |
| Biotech | `open_biotech` | Biological research; develop countermeasures for alien pathogens |
| Quantum Lab | `open_quantum_lab` | High-tier analysis of exotic finds |
| 3D Printer | `open_3d_printer` | Fabricate equipment from raw materials |
| Smelter | `open_smelter` | Refine ore into usable materials |
| Ship Storage | `open_ship_storage` | Access the main cargo hold (2000 capacity) |
| O2 Refill Station | `refill_eva_oxygen` | Refill EVA suit oxygen from shuttle tanks (500 units) |
| Bed | `sleep_in_bed` | Sleep 8 hours; restores daily stamina and 10 HP |
| Medical Bed | `sleep_in_medical_bed` | Sleep 8 hours; restores daily stamina and 20–40 HP (more with medic) |

### 4.2 Solar System View (solar_system_generator.tscn)

A top-down orrery showing the star, planets, and their orbits. The player moves the spacecraft to a planet's orbit to select it as a destination. Planets are procedurally generated per system seed: type, atmosphere, temperature, water coverage, fertility, life signatures, volcanic activity, gravity, and hazard level. Gas giants and frozen worlds appear at appropriate distances.

### 4.3 Interstellar View (interstellar_generator.tscn)

A starfield view for jumping between systems. Fuel type (exotic matter + dark energy) limits jump frequency. Each jump generates a new solar system from a new seed. The destination star type influences what planets are generated. Micro-meteorite density varies by region — dense interstellar clouds increase hull wear between jumps.

### 4.4 Planetary Surface (world.tscn)

A procedurally generated hexagonal tile map (256×256 tiles, 64 px per tile in world space). Three tile layers: base terrain, biome detail, and fine surface detail. The player, shuttle, and crew NPCs all exist in this scene. Features:

- **Landing approach**: manual shuttle flight to select a landing zone before the crew deploys
- **Day/night cycle**: four phases (day, dusk, night, dawn) with ambient lighting changes
- **Cloud shadows**: atmospheric planets have drifting cloud blobs that cast diffuse shadows; intensity and count depend on atmosphere type
- **Wind system**: per-planet wind vectors drive cloud drift; storms can push wind well beyond baseline
- **Tile movement modifiers**: terrain type slows or stops movement (water, lava, ice, dense vegetation)
- **Navigation mesh**: auto-generated region allows crew NPCs to pathfind across the full map
- **Planet map caching**: revisiting a planet restores the exact map state from the first visit

---

## 5. Planet Types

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

## 6. Stellar Systems & Habitable Zones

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

Five concentric zones are defined for each star type. The generator maps every planet's orbital distance (AU) to exactly one zone and draws its type from a weighted table.

| Zone | Character | Typical surface temp |
|---|---|---|
| **Inferno** | Extreme heat — atmosphere stripped, bare rock or lava | 600 – 3 000 °C |
| **Hot** | Too hot for surface liquid water; dense CO₂/SO₂ atmospheres possible | 100 – 600 °C |
| **Goldilocks** | Liquid water stable on the surface; biospheres possible | −30 – 80 °C |
| **Cold** | Surface water frozen; subsurface liquid possible via geothermal/tidal heat | −130 – −30 °C |
| **Frozen** | Beyond the volatile frost line; gas giants form here; ice moons dominate | −230 – −130 °C |

### Planet Type Weights by Zone (G-star reference)

Weights are tuned per star type in `solar_systems.json`. The table below shows G-star values as a reference baseline.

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
| Very small moon with active geysers | Enceladus | `OCEANIC` |

Conditions: host must be a `GAS_GIANT`; moon requires orbital resonance with siblings for sustained tidal heat (Heller & Barnes 2013).

### Anomalies

After a base planet type is assigned, an anomaly roll can override it. All anomalies have independent per-planet probabilities. This is the primary mechanism for sci-fi outliers.

| Anomaly | Probability | Applies to | Overrides to | Real basis |
|---|---|---|---|---|
| Runaway Greenhouse | 8 % | Goldilocks / Hot | `VOLCANIC` | Venus — 462 °C despite HZ placement |
| Extreme Tidal Heating | 5 % | Cold / Frozen | `VOLCANIC` | Io — orbital resonance with Jupiter |
| Subsurface Ocean | 10 % | Cold / Frozen | `OCEANIC` | Europa — 100 km ocean under ice |
| Atmospheric Stripping | 12 % | Goldilocks / Hot / Cold | `ARID` | Mars — magnetosphere lost ~3.9 Gya |
| Terminator Zone Habitation | 6 % | Hot / Goldilocks | `TERRESTRIAL` | Modelled for TRAPPIST-1 planets |
| Ocean World (comet delivery) | 7 % | Goldilocks / Cold | `OCEANIC` | Theoretical ocean planets (Léger 2004) |
| Extreme Eccentric Orbit | 8 % | Any | `DESERT` | HD 20782 b — eccentricity 0.97 |
| Ancient Biosphere (sci-fi) | 3 % | Hot / Cold / Frozen | `ARID` | Mars Noachian wet period (speculative) |
| Exotic Atmosphere (sci-fi) | 4 % | Hot / Goldilocks / Cold | `TERRESTRIAL` | Speculative: non-standard photochemistry |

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

## 7. Player Character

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

## 8. Crew & Team System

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

## 9. Skills System

Six skills, all shared between player and NPCs via `SkillComponent`. Levels 1–100.

| Skill | Key Use |
|---|---|
| Piloting | EVA suit proficiency, grappling hook, night-vision goggles, shuttle handling |
| Navigation | Emergency beacon range, data uplink, pathfinding efficiency |
| Biology | Med kit effectiveness, bio scanner, field lab, biofluid analysis, pathogen identification |
| Engineering | Hull repairs, plasma cutter, shield generator, smelter and printer output |
| Science | Geological scanner, atmospheric sampler, quantum scanner, specimen analysis |
| Cooking | Improves the morale bonus of food; Medic Torres' cooking measurably affects crew wellbeing |

**XP curve:** `floor(100 × level^1.5)` — 100 XP to reach level 2, ~10 000 XP to reach level 100. Performing relevant field actions awards XP to the matching skill.

---

## 10. Vitals System

All characters (player and NPCs) run a `VitalsComponent` with five stats:

- **Health** (0–100): Reduced by direct damage, starvation bleed, critical fatigue, alien pathogens, and toxic exposure. Zero = dead.
- **Food** (0–100): Drains at 0.05/s (~33 min to empty). Starvation drains health at 0.02/s. Hydroponics bay damage cuts long-term food supply.
- **Mood** (0–100): Drains when daily stamina falls below 40%. Restored by food, sleep, and events.
- **Instant Stamina** (0–100): Sprint resource. Drains at 20/s sprinting, regens at 8/s at rest. Regen cap is linked to daily stamina.
- **Daily Stamina** (0–100): Long-term fatigue. Drains at 0.02/s (~83 min to empty). Only `sleep()` restores it. Below 20%, both mood and health drain.

NPC vitals bars appear above their heads **only when any stat drops below 50%**, keeping the world uncluttered during normal operations.

---

## 11. Sleep & Recovery

Sleep is triggered by interacting with a bed on the spacecraft. It lasts 8 real-time seconds (representing 8 game hours) and **cannot be interrupted**. The sleep overlay blocks all input until the sequence completes.

| Bed | HP Recovered | Notes |
|---|---|---|
| Standard Bed | +10 HP | Restores daily stamina to 100% |
| Medical Bed | +20 HP | Restores daily stamina to 100% |
| Medical Bed + Medic on board | +40 HP | Medic Torres must be present on the spacecraft |

A progress overlay shows sleep duration, daily stamina bar, and health bar during the sequence. On completion, the crew member is marked rested.

---

## 12. Environmental Hazards

The universe does not declare war on the crew. It simply does not know they exist — and that indifference is what makes it lethal.

### Alien Pathogens

Every world that has ever hosted life — or hosted conditions that *could* support life — carries microbial chemistry that evolved in complete isolation from Earth biology. The atmospheric analyser detects known compound classes; it does not detect the unknown. A crew member who removes their EVA suit in an apparently safe environment may show no symptoms for hours, then deteriorate rapidly. Alien viruses and bacteria are not tracked by existing medical databases. Recovery requires the medical bay and Medic Torres' expertise; Biology skill determines recovery speed. A high-tier Science Analyser result or Biotech research can produce countermeasures for recurring threats.

### Toxic Atmospheres

Novel atmospheric compounds — gases with no entry in the ship's database — are flagged as unknowns by the atmospheric sampler but cannot be fully assessed without laboratory analysis. Brief exposure at low concentration causes health drain and requires medical bay rest. Prolonged or high-concentration exposure can be fatal. The EVA suit filters protect against known toxins; protection against novel ones depends on suit integrity and the crew's Engineering skill level.

### Micro-meteorite Bombardment

In deep space, micro-meteorite impacts are continuous and unavoidable. The engineering crew (Reyes and Park) must conduct regular hull inspections and patch detected breaches. A sustained high-density impact event — triggered by certain stellar regions, gas giant proximity, or debris fields — can cause cascading damage:

| Target | Consequence |
|---|---|
| Hull plating | Slow atmosphere bleed; pressure loss over time |
| Engine nacelles | Reduced thrust; increased chemical fuel consumption |
| Alcubierre drive coils | Interstellar jump disabled until repaired |
| Hydroponics bay | Food production halted; existing stores begin depleting |

Engineering skill determines repair speed. Unaddressed damage compounds. A ship that arrives at a new system with a damaged Alcubierre drive cannot leave until it is fixed.

### Radiation

Certain planetary formations — specific crater types, volcanic mineral concentrations, and anomalous geological structures — read radiation levels far beyond natural sources. The Radiation Detector flags these before visual confirmation. Prolonged unshielded exposure drains health and eventually causes permanent stat reduction (planned).

---

## 13. Inventory & Items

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

### Equipment (selected)

| Item | Context | Key Use |
|---|---|---|
| Geological Scanner | Surface | Reads mineral composition and tectonic stress |
| Portable Miner | Surface | Deployed by drag-and-drop onto the surface; mines resources autonomously |
| EVA Suit | Both | Protection for toxic atmospheres and vacuum; O2 supply in hostile environments |
| Atmospheric Sampler | Surface | Traces gases and organic signatures; flags novel compounds as unknowns |
| Bio Scanner | Surface | Detects life signatures up to 50 m |
| Radiation Detector | Surface | Gamma burst logging; some craters exceed natural limits |
| Med Kit | Both | Heals 50 HP; effectiveness scales with Biology skill |
| Survival Pack | Surface | Emergency rations (eat 30) + minor heal (10) |
| Field Lab Kit | Surface | On-site analysis of fertility, water coverage |
| Quantum Scanner | Both | Detects quantum-coherent structures and directed technological activity |
| Alien Artefact | Both | Collected resource; composition and purpose unknown; do not attempt to open |
| Data Uplink Device | Spacecraft | Uploads field data to ship archive |

Items have **context gates** (`"context"` field in items.json): surface-only items cannot be used on the spacecraft and vice versa. The hand slot tints grey when the equipped item cannot be used in the current scene.

### Drag-and-Drop Transfers

- **Shuttle ↔ Player:** Open shuttle panel with `[E]` near the shuttle; drag equipment between shuttle hold and carried
- **Inventory / Hand → World:** Drag a Portable Miner from either the inventory or a hand slot and drop it anywhere on the planet surface to place it

---

## 14. Fuel & Propulsion

| Fuel | Max | Used For | Cost |
|---|---|---|---|
| Chemical Fuel | 1000 | In-system travel | 40 units / AU |
| Xenon | 500 | Ion thruster supplement | 10 units / AU |
| Exotic Matter | 200 | Interstellar jumps | 50 per jump |
| Dark Energy | 200 | Interstellar jumps | 50 per jump |
| O2 Tanks | 500 | EVA suit refills | consumed per refill |

Running out of chemical fuel strands the ship in-system. Running out of exotic matter + dark energy prevents interstellar jumps. Micro-meteorite damage to engines increases chemical fuel consumption. Fuel replenishment comes from mined resources and planetary extraction.

---

## 15. Spacecraft Stations

All stations are defined in `data/interactables.json` with `action` callbacks and placed on the ship deckplan. Stations currently stubbed are noted.

| Station | Status | Planned / Active Function |
|---|---|---|
| Solar Navigation Computer | Active | Travel between planets in the current system |
| Interstellar Navigation Computer | Active | Jump to a new star system |
| Planet Information Computer | Active | Review current planet stats |
| Briefing Table | Active | Assign crew tasks and review mission parameters before descent |
| Shuttle | Active | Open BOARD/CARGO panel; board shuttle to descend |
| Ship Storage | Active | Access main cargo hold (2000 capacity) |
| O2 Refill Station | Active | Refill EVA suit from shuttle oxygen tanks; tanks are finite |
| Bed | Active | 8-hour sleep; restores daily stamina + 10 HP |
| Medical Bed | Active | 8-hour sleep; restores daily stamina + 20–40 HP (medic bonus) |
| Science Analyser | Stubbed | Process specimens and field data into research points |
| Electronics | Stubbed | Craft/repair electronic components and upgrade equipment |
| Biotech | Stubbed | Analyse biological specimens; develop pathogen countermeasures |
| Quantum Lab | Stubbed | High-tier analysis; decrypt alien artefact data; research Dark Forest lore |
| 3D Printer | Stubbed | Fabricate equipment from raw materials using Engineering skill |
| Smelter | Stubbed | Refine metal ore and exotic materials into usable stock |

---

## 16. Deployable Equipment

### Portable Miner

The only currently placeable field object. Placed by drag-and-drop from inventory or hand slot directly onto the planet surface. On placement:

- One unit consumed from the player's inventory
- The hand slot clears if the miner was equipped there
- A `_PlacedMiner` node appears at the world position: a pulsing rotating gear icon (drawn procedurally)
- Future: produces ore/resources over time, deposited to a nearby container or the shuttle hold

---

## 17. World Generation

The map generator uses a DNA-propagation system: each "seed" carries float values for vegetable, mineral, water, and RGB channels. Seeds are planted across the map and propagate outward, blending with neighbours when delta-energy is low enough. Three passes:

1. **Base terrain** (base TileMapLayer): flood-fill + terrain seeds + river propagation
2. **Biome detail** (Layer 1): vegetation, rocky outcrops, flora — driven by `data/biome_seeds.json`
3. **Fine detail** (Layer 2): fine-grain surface features

River type, width, and direction vary by planet type. Desert planets have no rivers. Frozen planets have glacier cracks. Oceanic planets have wide ocean straits.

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

## 19. UI Summary

| Element | Location | Toggle |
|---|---|---|
| Vitals bars (HP / Food / Stam / Daily / O2) | Bottom-left, always visible | — |
| Hand slots [1] / [2] | Bottom-left, right of vitals | — |
| Clock / day-night indicator | Top-right | — |
| Team panel | Top-right, below clock | `TEAM` button |
| Inventory / Skills panel | Full-screen overlay | `[I]` |
| Shuttle panel (BOARD / CARGO) | Full-screen overlay | `[E]` near shuttle (surface) |
| Trade panel | Full-screen overlay | `[E]` near NPC |
| Sleep overlay | Full-screen, uninterruptible | Auto on bed interaction |
| NPC labels / equipment labels | Above NPC / item | Mouse hover |
| NPC vitals bars | Above NPC heads | Auto: shown below 50% |

All HUD elements live on a CanvasLayer at z=2, above the day/night overlay (z=1) and the world tiles (z=0).

---

## 20. Systems Not Yet Implemented

The following are designed or partially stubbed but not yet functional:

- **Spacecraft station gameplay** — Science Analyser, Quantum Lab, Electronics, 3D Printer, Smelter, Biotech
- **Alien pathogen system** — exposure detection, symptom progression, Biotech countermeasures
- **Hull damage / micro-meteorite events** — engineering repair loop, hydroponics bay damage
- **Hydroponics bay** — passive food production on the spacecraft; vulnerable to hull breaches
- **Alien anomaly generation** — unusual structures, signals, and artefacts on planet surfaces
- **Crew AI** — autonomous task behaviour, morale events, inter-crew dynamics
- **Resource output from Portable Miner** — time-based ore production
- **Lore progression / research tree** — discoveries feeding into branching research
- **Combat / hostile encounters** — implied by shield generator and explosive charges in items
- **Save / load** — serialization APIs exist on VitalsComponent and SkillComponent; full save system pending
- **Crew death and consequences** — permadeath or incapacitation with mission impact
- **Dialogue system** — crew conversations that evolve with mission progress
- **Profile Signature mechanic** — threat meter rising with high-energy activity and major discoveries

---

## 21. Minerals & Ores

Sixteen mineable resources across four rarity tiers, all surface-context only. All produced by the Portable Miner and refined in the ship's Smelter. Rarity is a field in `items.json`; the world generator and miner implementation use planet type and biome to determine what is available where.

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

### Planet Type Affinity (planned)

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

## 22. Technical Notes

| Concern | Approach |
|---|---|
| Scene architecture | Three top-level scenes: `world.tscn` (surface), `spacecraft_base.tscn` (ship), `solar_system_generator.tscn` (orbit) |
| Shared components | `SkillComponent`, `VitalsComponent`, `InventoryComponent`, `ActionComponent`, `MovementModifierComponent` — all `class_name` nodes attached as children |
| Context system | `ActionComponent.Context { NONE, SURFACE, SHUTTLE, SPACECRAFT }` gates item use per scene |
| Item database | `data/items.json` — single source of truth for item metadata, sprite atlas coordinates, context rules, and descriptions |
| Interactables database | `data/interactables.json` — all spacecraft station definitions: sprite atlas coordinates, interaction area, ship position, action callback |
| Stellar zone database | `data/solar_systems.json` — star types, zone boundaries (AU), planet type weights per zone, moon habitability rules, anomaly definitions; sources: Kopparapu 2013, Heller & Armstrong 2014 |
| NPC data | `data/npcs.json` — crew manifest loaded at startup into `Global.crew`; spawners and `NPC._init_skills()` read from here |
| Map cache | `Global.planet_map_cache` — keyed by system seed + planet index; visiting a planet a second time restores the exact first-visit state |
| Vitals persistence | `Global.player_vitals` (serialized dict) and `Global.eva_oxygen` carry player state across scene changes |
| Shuttle resources | `Global.shuttle_o2` (max 500) tracks oxygen tank level; consumed by EVA refills on surface and spacecraft |
| Drag-and-drop | All HUD elements share CanvasLayer z=2; `MOUSE_FILTER_PASS` overlay at z=-1 catches world-placement drops that miss HUD panels |
| Procedural generation | DNA propagation system in `MapGeneratorComponent`; biome parameters driven by `data/biome_seeds.json` |
