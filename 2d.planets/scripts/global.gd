extends Node

enum PlanetType { ARID, DESERT, OCEANIC, VOLCANIC, TERRESTRIAL, GAS_GIANT, FROZEN }

const NPCS_PATH              := "res://data/npcs.json"
const ITEMS_PATH             := "res://data/items.json"
const TASKS_PATH             := "res://data/tasks.json"
const PLANET_RESOURCES_PATH  := "res://data/planet_resources.json"
const PLANET_INFO_PATH       := "res://data/planets_information.json"
const TECH_TREE_PATH         := "res://data/tech_tree.json"
const PRINTER_RECIPES_PATH   := "res://data/printer_recipes.json"
const SMELTER_RECIPES_PATH   := "res://data/smelter_recipes.json"
const ELECTRONICS_RECIPES_PATH := "res://data/electronics_recipes.json"
const PLAYER_DATA_PATH       := "user://player.json"
const BALANCE_PATH           := "res://data/balance.json"
const UI_PATH                := "res://data/ui.json"

# ── Balance / difficulty ──────────────────────────────────────────────────────
## Raw dictionary loaded from the active balance JSON file.
## Read values via bget(section, key, default) — never access directly in gameplay.
var balance: Dictionary = {}

# ── Player ────────────────────────────────────────────────────────────────────
var player_name: String = "Commander"
var player_role: String = "Commander"

var skin:int = 0
var hair_style:int = 0
var beard_style:int = 0

var top:int = 0
var top_color:Color = Color.WHITE
var bottom:int = 0
var bottom_color:Color = Color.WHITE
var female = false
var torso:int = 0

var shoes_color = Color.WEB_GRAY

## Loaded from data/ui.json — list of { label, scale } entries.
var ui_options: Array = []

## Active scale multiplier; set by the player in the Customize screen.
var ui_scale: float = 1.0

## Music volume (0.0 = muted, 1.0 = full), set from the pause menu. Applied
## via a dedicated "Music" audio bus (see _ensure_music_bus()) so it never
## affects sound effects, even after those are added later.
var music_volume: float = 0.8

## Creates the "Music" audio bus if it doesn't exist yet (fresh project audio
## config has only "Master") and applies the current music_volume to it.
## spacecraft_base.gd's AudioStreamPlayer2D routes to this bus.
func _ensure_music_bus() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	apply_music_volume()


## Applies music_volume to the "Music" bus. Call after changing music_volume.
func apply_music_volume() -> void:
	var idx := AudioServer.get_bus_index("Music")
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, music_volume <= 0.0)
	if music_volume > 0.0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(music_volume, 0.0, 1.0)))


## Personal items carried by the player (picked up during exploration).
## Each entry: { name, quantity, unit, weight, category, description }
var player_inventory: Array = []

# ── Mission tasks ─────────────────────────────────────────────────────────────
## Set by the commander at the Briefing Table and pushed to each crew NPC individually.
## Key: npc_id (int) → { "high": task_name, "medium": task_name }
var mission_tasks: Dictionary = {}

# ── Crew manifest ─────────────────────────────────────────────────────────────
## Loaded from res://data/npcs.json at startup.
## Each entry mirrors the JSON schema: id, name, role, skills, personality, …
## Spawners (spacecraft_base, world) and NPC._init_skills() read from here.
var crew: Array = []

## Permanently removes a crew member from the master roster after they die
## (health hit 0 — see npc.gd's _on_stat_depleted() and
## spacecraft_base.gd/world.gd's on_npc_died()). Idempotent — a second call
## with the same npc_id is a no-op, since they're already gone.
func remove_crew_member(npc_id: int) -> void:
	for i in range(crew.size()):
		if int(crew[i].get("id", -1)) == npc_id:
			crew.remove_at(i)
			return

# ── Item database ─────────────────────────────────────────────────────────────
## Loaded from res://data/items.json at startup.
## Look up by id: items_db.filter(func(i): return i.id == "alien_artifact")[0]
var items_db: Array = []

# ── Task database ─────────────────────────────────────────────────────────────
## Loaded from res://data/tasks.json at startup.
## Each entry: { id, name, category, description }
var tasks_db: Array = []

# ── Planet resource database ───────────────────────────────────────────────────
## Loaded from res://data/planet_resources.json at startup.
## Keyed by planet_type_name (e.g. "ARID"). Each value: { level_1, level_2, level_3 }
var planet_resources_db: Dictionary = {}
var planet_info_db: Dictionary = {}      ## keyed by planet_type_name, loaded from planets_information.json

## Survey results cache. Key: "system_seed:planet_index" → Array of {name, level}.
## Populated by survey_planet(); persists for the session.
var surveyed_planets: Dictionary = {}

# ── Research ──────────────────────────────────────────────────────────────────

## All tech nodes from data/tech_tree.json "tech_tree" array.
## Scientist AI reads this to find available techs.
var tech_tree: Array = []

## Category→personality affinity map from data/tech_tree.json "category_affinities".
var tech_category_affinities: Dictionary = {}

## 3D Printer manufacturing recipes from data/printer_recipes.json "recipes".
var printer_recipes: Array = []

## Smelter refining recipes from data/smelter_recipes.json "recipes".
var smelter_recipes: Array = []

## Electronics Station fabrication recipes from data/electronics_recipes.json "recipes".
var electronics_recipes: Array = []

## Tech ids that have been fully researched this session.
var completed_research: Array[String] = []

## Generated science papers available for the research puzzle.
## Each entry: {uid, tier, science_type, west_type, value, links, rotation}
var science_papers: Array = []

## Cumulative ship profile signature (0.0–1.0). Raised by active transmissions
## and high-risk research; passive science does not increase it.
var profile_signature: float = 0.0

## Global crew order: when true all NPCs should navigate to a cryogenics pod
## and wait there.  Set via the CRYO ORDER button on the spacecraft HUD, or
## triggered automatically when the player stands in the meeting zone.
var go_to_cryogenics: bool = false

## True while the player (and NPC crew) are on a planet surface (world.tscn).
## Set in world.gd _ready(); cleared in ascend_shuttle() before returning.
var player_on_surface: bool = false

## True when the shuttle is physically docked in the shuttle bay.
## Set false the moment the manifest confirms boarding; set true when spacecraft_base loads.
var shuttle_on_board: bool = true

## Running count of actions performed (action_id → count).
## Increment via record_action() so ai.gd can check research requirements.
var _action_counts: Dictionary = {}


func _ready() -> void:
	load_balance()
	_load_npcs()
	_load_items()
	_load_tasks()
	_load_planet_resources()
	_load_planet_info()
	_load_tech_tree()
	_load_printer_recipes()
	_load_smelter_recipes()
	_load_electronics_recipes()
	_load_shuttle_manifest()
	_load_ship_storage()
	_load_ui()
	load_player_data()
	apply_ui_scale()
	_ensure_music_bus()


func _load_ui() -> void:
	var file := FileAccess.open(UI_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open ui file: " + UI_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_error("Global: ui.json root must be a dictionary")
		return
	ui_options = parsed.get("text_size_options", [])


## Load a balance JSON file and apply it.
## Pass a path like "res://data/balance_easy.json" to switch difficulty.
func load_balance(path: String = BALANCE_PATH) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open balance file: " + path)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_error("Global: balance JSON root must be a dictionary")
		return
	balance = parsed
	var warp = bget("time_warp", "levels", null)
	if warp is Array and not (warp as Array).is_empty():
		TIME_WARP_LEVELS.clear()
		for v in warp:
			TIME_WARP_LEVELS.append(float(v))
	print("Global: balance loaded from %s  [difficulty: %s]" % [
		path, balance.get("_difficulty", "?")])


## Read a value from the balance dictionary.
## section = top-level key (e.g. "oxygen"), key = field name.
## Returns default if the section or key is missing.
func bget(section: String, key: String, default: Variant) -> Variant:
	var sec: Variant = balance.get(section)
	if sec is Dictionary:
		return (sec as Dictionary).get(key, default)
	return default


func _load_npcs() -> void:
	var file := FileAccess.open(NPCS_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [NPCS_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("crew"):
		push_error("Global: npcs.json root must be a dict with a 'crew' array")
		return
	crew = parsed["crew"]
	print("Global: loaded %d crew members from %s" % [crew.size(), NPCS_PATH])


func _load_items() -> void:
	var file := FileAccess.open(ITEMS_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [ITEMS_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("items"):
		push_error("Global: items.json root must be a dict with an 'items' array")
		return
	items_db = parsed["items"]
	print("Global: loaded %d items from %s" % [items_db.size(), ITEMS_PATH])


func _load_tasks() -> void:
	var file := FileAccess.open(TASKS_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [TASKS_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("tasks"):
		push_error("Global: tasks.json root must be a dict with a 'tasks' array")
		return
	tasks_db = parsed["tasks"]
	print("Global: loaded %d tasks from %s" % [tasks_db.size(), TASKS_PATH])


func _load_planet_resources() -> void:
	var file := FileAccess.open(PLANET_RESOURCES_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [PLANET_RESOURCES_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: planet_resources.json root must be a dictionary")
		return
	planet_resources_db = parsed
	planet_resources_db.erase("_readme")
	print("Global: loaded planet resources for %d planet types" % planet_resources_db.size())


func _load_planet_info() -> void:
	var file := FileAccess.open(PLANET_INFO_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [PLANET_INFO_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: planets_information.json root must be a dictionary")
		return
	planet_info_db = (parsed.get("planet_types", {}) as Dictionary).duplicate(true)
	print("Global: loaded planet info for %d planet types" % planet_info_db.size())


func _load_tech_tree() -> void:
	var file := FileAccess.open(TECH_TREE_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [TECH_TREE_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: tech_tree.json root must be a dictionary")
		return
	var raw_tree: Variant = parsed.get("tech_tree", [])
	tech_tree = (raw_tree as Array).filter(func(e): return e.has("id"))
	tech_category_affinities = parsed.get("category_affinities", {})
	print("Global: loaded %d tech nodes from %s" % [tech_tree.size(), TECH_TREE_PATH])


func _load_printer_recipes() -> void:
	var file := FileAccess.open(PRINTER_RECIPES_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [PRINTER_RECIPES_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: printer_recipes.json root must be a dictionary")
		return
	printer_recipes = (parsed.get("recipes", []) as Array).filter(func(e): return e.has("item_id"))
	print("Global: loaded %d printer recipes from %s" % [printer_recipes.size(), PRINTER_RECIPES_PATH])


func _load_smelter_recipes() -> void:
	var file := FileAccess.open(SMELTER_RECIPES_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [SMELTER_RECIPES_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: smelter_recipes.json root must be a dictionary")
		return
	smelter_recipes = (parsed.get("recipes", []) as Array).filter(func(e): return e.has("item_id"))
	print("Global: loaded %d smelter recipes from %s" % [smelter_recipes.size(), SMELTER_RECIPES_PATH])


func _load_electronics_recipes() -> void:
	var file := FileAccess.open(ELECTRONICS_RECIPES_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open %s (error %d)" % [ELECTRONICS_RECIPES_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: electronics_recipes.json root must be a dictionary")
		return
	electronics_recipes = (parsed.get("recipes", []) as Array).filter(func(e): return e.has("item_id"))
	print("Global: loaded %d electronics recipes from %s" % [electronics_recipes.size(), ELECTRONICS_RECIPES_PATH])


## Returns true if ship_storage contains at least count of the named item.
## Matches by the item's "id" field if present, otherwise by "name" (case-insensitive).
func storage_has_item(item_id: String, count: int) -> bool:
	for slot in ship_storage:
		var matches: bool = slot.get("id", "") == item_id or \
							slot.get("name", "").to_lower() == item_id.to_lower()
		if matches and int(slot.get("quantity", 0)) >= count:
			return true
	return false


## Record that an action was performed once. Called by ActionComponent or world.gd.
func record_action(action_id: String) -> void:
	_action_counts[action_id] = _action_counts.get(action_id, 0) + 1


## Returns how many times action_id has been performed this session.
func get_action_count(action_id: String) -> int:
	return _action_counts.get(action_id, 0)


## Award science XP to an NPC's SkillComponent. Looks up the live NPC node by id.
## No-op if the NPC is not currently in the scene tree.
func add_research_xp(npc_id: int, amount: int) -> void:
	var npcs := get_tree().get_nodes_in_group("crew_npc") if get_tree() != null else []
	for node in npcs:
		if node is NPC and node.npc_id == npc_id:
			if node.skills != null:
				node.skills.add_xp(SkillComponent.SCIENCE, amount)
			return


## Seeded Fisher-Yates shuffle, used by survey_planet() to pick deposits
## deterministically from the planet seed.
static func _seeded_shuffle(rng: RandomNumberGenerator, arr: Array) -> Array:
	var shuffled := arr.duplicate()
	for i: int in range(shuffled.size() - 1, 0, -1):
		var j: int = rng.randi() % (i + 1)
		var tmp: Variant = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = tmp
	return shuffled


## Deterministically generate and cache the resource map for this planet.
## Always picks 2 ores + 2 minerals per level (or fewer if a pool doesn't
## have enough entries) — up to 12 deposits per planet across 3 levels.
## Returns an Array of { "name": String, "level": int, "type": "ores"|"minerals" }.
func survey_planet(planet_index: int, planet_type_name: String, sys_seed: int) -> Array:
	var cache_key := "%d:%d" % [sys_seed, planet_index]
	if surveyed_planets.has(cache_key):
		return surveyed_planets[cache_key]

	var pool: Dictionary = planet_resources_db.get(planet_type_name, {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cache_key)

	var result: Array = []
	for level in [1, 2, 3]:
		var level_pool: Dictionary = pool.get("level_%d" % level, {})
		for bucket: String in ["ores", "minerals"]:
			var candidates: Array = _seeded_shuffle(rng, level_pool.get(bucket, []) as Array)
			var count: int = mini(2, candidates.size())
			for i: int in count:
				result.append({"name": candidates[i], "level": level, "type": bucket})

	surveyed_planets[cache_key] = result
	return result


## Returns cached survey results for the current planet, or [] if not yet surveyed.
func get_planet_resources(planet_index: int) -> Array:
	return surveyed_planets.get("%d:%d" % [system_seed, planet_index], [])


## True if a geological survey has been run on this planet this session.
func is_planet_surveyed(planet_index: int) -> bool:
	return surveyed_planets.has("%d:%d" % [system_seed, planet_index])


## Resolves a RESOURCES-category items_db entry by exact display name (used
## to map a survey deposit name, e.g. "Iron Ore", onto its crafting item).
## Returns null when the deposit has no matching items.json entry.
func find_resource_item_by_name(item_name: String) -> Variant:
	for e in items_db:
		if e.get("category", "") == "RESOURCES" and e.get("name", "") == item_name:
			return e
	return null


## Finds a bespoke RESOURCES item whose name appears inside deposit_name
## (e.g. "Iron Ore" inside "Meteoric Iron Ore") so an unimplemented, themed
## deposit can still borrow a fitting icon/economy instead of the fully
## generic placeholder. Prefers the longest contained name. Returns null
## when nothing matches.
func find_resource_item_contained_in(deposit_name: String) -> Variant:
	var best: Variant = null
	var best_len: int = 0
	for e in items_db:
		if e.get("category", "") != "RESOURCES":
			continue
		var nm: String = e.get("name", "")
		if nm.is_empty() or nm == deposit_name:
			continue
		if deposit_name.contains(nm) and nm.length() > best_len:
			best = e
			best_len = nm.length()
	return best


## Returns { "level": int, "type": "ores"|"minerals" } for a deposit name, by
## scanning planet_resources_db across all planet types. Defaults to
## { "level": 1, "type": "minerals" } if not found (shouldn't happen for a
## name that actually came out of a survey).
func deposit_info(deposit_name: String) -> Dictionary:
	for planet_type: String in planet_resources_db:
		var levels: Dictionary = planet_resources_db[planet_type]
		for lvl_key: String in levels:
			var buckets: Dictionary = levels[lvl_key]
			for bucket: String in ["ores", "minerals"]:
				if (buckets.get(bucket, []) as Array).has(deposit_name):
					return {"level": int(lvl_key.trim_prefix("level_")), "type": bucket}
	return {"level": 1, "type": "minerals"}


## Builds a mined-ore inventory dict for a survey deposit name. The item
## always keeps the deposit's own display name (e.g. "Meteoric Iron Ore"),
## never a generic placeholder's name. Its icon/economy resolve from, in
## order: (1) a bespoke items_db entry with the exact same name (e.g. "Iron
## Ore"); (2) a bespoke item whose name is contained in the deposit name
## (e.g. "Iron Ore" borrowed for "Meteoric Iron Ore") so themed-but-not-yet-
## bespoke deposits still look right; (3) one of the six generic "Level N
## Ore" / "Level N Mineral" placeholders (items.json), picked by the
## deposit's survey level and whether it's from the ores or minerals pool.
## Most of data/planet_resources.json's deposit names don't have bespoke
## items yet — that's planned future content — so mining them still
## produces a real, stackable item instead of a one-off generated entry.
## Shared by the Geological Pickaxe (world.gd) and the Portable Miner
## (deployed_equipment.gd) so both mining methods agree on what a given
## deposit name produces.
func mined_ore_item(deposit_name: String, qty: int = 1) -> Dictionary:
	var db: Variant = find_resource_item_by_name(deposit_name)
	var alias_name: String = ""
	if db == null:
		db = find_resource_item_contained_in(deposit_name)
		if db != null:
			alias_name = (db as Dictionary).get("name", "")
	if db == null:
		var info: Dictionary = deposit_info(deposit_name)
		var bucket: String = "Ore" if info.get("type", "minerals") == "ores" else "Mineral"
		db = find_resource_item_by_name("Level %d %s" % [int(info.get("level", 1)), bucket])
	if db == null:
		# Only reachable if the generic placeholders are missing from items.json.
		return {
			"id": deposit_name.to_snake_case(), "name": deposit_name, "category": "RESOURCES",
			"quantity": qty, "unit": "kg", "weight": 3.0, "value": 15, "container_type": "solid",
			"stackable": true,
		}
	var d: Dictionary = db as Dictionary
	var result: Dictionary = {
		"id": deposit_name.to_snake_case(), "name": deposit_name,
		"category": "RESOURCES", "quantity": qty, "unit": d.get("unit", "kg"),
		"weight": float(d.get("weight", 3.0)), "value": int(d.get("value", 15)),
		"container_type": "solid", "stackable": true,
		"file": d.get("file", ""), "x_pos": d.get("x_pos", 0), "y_pos": d.get("y_pos", 0),
		"width": d.get("width", 32), "height": d.get("height", 32),
	}
	if alias_name != "":
		# So e.g. "Meteoric Iron Ore" (no bespoke item of its own) still
		# counts as "Iron Ore" feedstock at the Smelter/3D Printer — see
		# LabPanel._player_item_count()/_remove_one_matching().
		result["smelts_as"] = alias_name
	return result


## Returns a random level-1 (surface) survey deposit name for the given
## planet, or "" when the planet hasn't been surveyed yet or has no
## level-1 deposits. Level 1 is the tier reachable by surface tools (the
## Geological Pickaxe and Portable Miner) — see data/planet_resources.json.
func random_surface_deposit_name(planet_index: int) -> String:
	if not is_planet_surveyed(planet_index):
		return ""
	var pool: Array = get_planet_resources(planet_index).filter(
		func(r: Dictionary) -> bool: return int(r.get("level", 1)) == 1)
	if pool.is_empty():
		return ""
	return (pool[randi() % pool.size()] as Dictionary).get("name", "")


func apply_ui_scale() -> void:
	pass  # font sizes are scaled via fs(); content_scale_factor is not used

func fs(n: int) -> int:
	return int(n * ui_scale)


func save_player_data() -> void:
	var data := {
		"hair_style":   hair_style,
		"beard_style":  beard_style,
		"female":       female,
		"torso":        torso,
		"top":          top,
		"top_color":    { "r": top_color.r,    "g": top_color.g,    "b": top_color.b,    "a": top_color.a    },
		"bottom":       bottom,
		"bottom_color": { "r": bottom_color.r, "g": bottom_color.g, "b": bottom_color.b, "a": bottom_color.a },
		"ui_scale":     ui_scale,
		"music_volume": music_volume,
	}
	var file := FileAccess.open(PLAYER_DATA_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Global: cannot write %s (error %d)" % [PLAYER_DATA_PATH, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	print("Global: player data saved to %s" % PLAYER_DATA_PATH)


func load_player_data() -> void:
	if not FileAccess.file_exists(PLAYER_DATA_PATH):
		return
	var file := FileAccess.open(PLAYER_DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot read %s (error %d)" % [PLAYER_DATA_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Global: player.json root is not a dictionary")
		return
	hair_style  = int(parsed.get("hair_style",  0))
	beard_style = int(parsed.get("beard_style", 0))
	female      = bool(parsed.get("female",     false))
	torso       = int(parsed.get("torso",       0))
	top         = int(parsed.get("top",         0))
	bottom      = int(parsed.get("bottom",      0))
	var tc: Variant = parsed.get("top_color",    {})
	var bc: Variant = parsed.get("bottom_color", {})
	top_color    = Color(float(tc.get("r", 1.0)), float(tc.get("g", 1.0)), float(tc.get("b", 1.0)), float(tc.get("a", 1.0)))
	bottom_color = Color(float(bc.get("r", 1.0)), float(bc.get("g", 1.0)), float(bc.get("b", 1.0)), float(bc.get("a", 1.0)))
	ui_scale     = float(parsed.get("ui_scale", 1.0))
	music_volume = float(parsed.get("music_volume", 0.8))
	print("Global: player data loaded from %s" % PLAYER_DATA_PATH)


## Item display name, appending its seed species when relevant — e.g. a
## generic "Seeds Container" carrying corn shows as "Seeds Container (Corn)".
## Per-species seed items ("Corn Seeds") already say the type in their own
## name, so no redundant suffix is added there. Used everywhere an item's
## name is rendered (ship storage, player inventory, hand slots) so a
## container's contents are visible without needing to plant it first.
func display_name_for_item(item: Dictionary) -> String:
	var base_name: String = item.get("name", "?")
	var plant_type: String = item.get("plant_type", "")
	if plant_type.is_empty():
		return base_name
	if base_name.to_lower().contains(plant_type.to_lower()):
		return base_name
	return "%s (%s)" % [base_name, plant_type.capitalize()]


## Convenience: look up a single item definition by its id string.
## Returns null if not found or if item_id is empty.
func get_item(item_id: String) -> Variant:
	if item_id.is_empty():
		return null
	for item in items_db:
		if item.get("id", "") == item_id:
			return item
	return null


# ── Item sprite atlas ─────────────────────────────────────────────────────────
# Atlas images are loaded once and cached; subsequent calls are free.
var _atlas_cache: Dictionary = {}   # file_name → Texture2D

## Godot's own project icon, pre-rendered at 32×32 (see assets/default_item_icon.png) —
## used as a stand-in whenever an item has no painted icon yet (missing "file", or the
## referenced sprite sheet doesn't load). Keeps items usable in the UI before their art
## exists. Pre-rendered rather than loading icon.svg directly: an on-demand SVG load
## reports its native ~128×128 size as the texture's minimum size, which blows up any
## TextureRect that sizes itself from the texture (e.g. default expand_mode) instead of
## a fixed box — capping the source image keeps it inventory-icon-sized everywhere.
const _DEFAULT_ICON_PATH := "res://assets/default_item_icon.png"
var _default_icon_tex: Texture2D = null

func _get_default_item_texture() -> Texture2D:
	if _default_icon_tex == null:
		_default_icon_tex = load(_DEFAULT_ICON_PATH) as Texture2D
	return _default_icon_tex


## Return an AtlasTexture for an item dict that has "file", "x_pos", "y_pos",
## "width" and "height" fields. Falls back to Godot's default icon when the
## file field is absent or the image cannot be loaded — never returns null.
func get_item_texture(item_data: Dictionary) -> Texture2D:
	var file: String = item_data.get("file", "")
	if file.is_empty():
		return _get_default_item_texture()

	# Load the base image once.
	if not _atlas_cache.has(file):
		var path := "res://assets/" + file
		var tex := load(path) as Texture2D
		if tex == null:
			push_warning("Global.get_item_texture: cannot load '%s'" % path)
			return _get_default_item_texture()
		_atlas_cache[file] = tex

	var atlas := AtlasTexture.new()
	atlas.atlas  = _atlas_cache[file]
	atlas.region = Rect2(
		int(item_data.get("x_pos",  0)),
		int(item_data.get("y_pos",  0)),
		int(item_data.get("width",  32)),
		int(item_data.get("height", 32))
	)
	return atlas


## Convenience: look up a crew member by numeric id.
## Returns null if not found.
func get_crew_member(npc_id: int) -> Variant:
	for member in crew:
		if int(member.get("id", -1)) == npc_id:
			return member
	return null

var planet_type: PlanetType = -1

## Player vitals persisted across scene changes (shuttle up/down).
## Populated by world.gd before leaving; consumed on arrival.
var player_vitals: Dictionary = {}

## Player skill levels/XP persisted across scene changes — same lifecycle as
## player_vitals above (the player node, SkillComponent included, is fully
## destroyed and recreated on every ship↔surface transition). Empty means
## "not yet flushed" (fresh game); SkillComponent.deserialize() with {} is a
## no-op, so a fresh player just keeps its default lv-1 skills.
var player_skills: Dictionary = {}

## EVA suit oxygen level (0–100) persisted across shuttle up/down.
## Saved by world.gd on ascent; restored on descent; refilled by shuttle station.
var eva_oxygen: float = 100.0

## Shuttle oxygen tank reserves consumed when refilling the EVA suit.
const MAX_SHUTTLE_O2: float = 500.0
var shuttle_o2: float = MAX_SHUTTLE_O2

# ── Time warp ─────────────────────────────────────────────────────────────────
## Available only on the spacecraft / solar system view, never on planet surface.
## Populated from balance.json on startup; default matches normal difficulty.
var TIME_WARP_LEVELS: Array[float] = [1.0, 5.0, 10.0, 50.0, 100.0]
var time_scale: float = 1.0

# ── Ship systems ──────────────────────────────────────────────────────────────
## False while the hydroponics bay is damaged (micro-meteorite events, future).
var hydroponics_active: bool = true
## Water system state (on/off in the hydroponics bay).
var water_active: bool = false
## Which hydroponics soil cells have been tilled — the HydroponicsSoil
## TileMapLayer itself is recreated from scratch every time spacecraft_base
## reloads (e.g. after a trip to the surface), so this is the only thing
## that actually survives the round trip.
var hydroponics_tilled: Array[Vector2i] = []
## Live hydroponics-bay plants — the Plant nodes themselves are destroyed
## along with HydroponicsSoil on every spacecraft_base reload, same as
## above. Each entry anchors growth to "planted_at" (a play_time_seconds
## snapshot — a continuous clock that keeps ticking across scene changes,
## see player.gd's _process) rather than a locally-ticking timer, so time
## spent away (e.g. a trip to the surface) is credited automatically on
## return instead of the plant simply ceasing to exist. See plant.gd's
## restore_state() / spacecraft_base.gd's _restore_hydroponics_plants().
## Entry: { cell_x, cell_y, plant_type, planted_at, is_dead, stage }
var hydroponics_plants: Array = []

# ── Session statistics (reset on new mission) ─────────────────────────────────
var play_time_seconds:    float  = 0.0
var systems_visited:      int    = 1   # the starting system counts
var planets_visited:      int    = 0
var resources_harvested:  int    = 0
var cause_of_death:       String = ""
var scanner_range_bonus:  float  = 0.0  # cumulative bonus from scanner_module upgrades

func reset_session_stats() -> void:
	play_time_seconds   = 0.0
	systems_visited     = 1
	planets_visited     = 0
	resources_harvested = 0
	cause_of_death      = ""
	scanner_range_bonus = 0.0
	player_vitals       = {}
	player_inventory    = []
	player_skills       = {}
	eva_oxygen          = 100.0
	shuttle_o2          = MAX_SHUTTLE_O2
	time_scale          = 1.0
	hydroponics_active  = true
	water_active        = false
	hydroponics_tilled  = []
	hydroponics_plants  = []

# Index of the planet the spacecraft is currently orbiting.
# Set by solar_system_generator whenever the spacecraft moves.
var current_planet_index: int = -1

# RNG seed used for the current solar system. -1 means "not yet generated".
# Stored here so spacecraft_base.tscn can re-seed and regenerate the exact
# same system when returning from a planet surface.
var system_seed: int = -1

# Star type of the system the player jumped to. -1 means "pick randomly".
# Set by interstellar_generator before changing system_seed, consumed once
# by solar_system_generator._pick_star_type() then reset to -1.
var destination_star_type: int = -1

# Populated by solar_system_generator when the spacecraft planet is determined.
# Keys: planet_type_name, temperature, atmosphere, water_coverage (int %),
#       fertility (int %), life_detected, volcanic_activity, hazard_level,
#       profile_signature (float 0-1), gravity (float g)
var current_planet_stats: Dictionary = {}

# Substrings that mark an atmosphere string (current_planet_stats.atmosphere)
# as breathable / hostile. Matched case-insensitively against the whole string.
const ATMOSPHERE_POISON_MARKERS := ["Toxic", "Sulfur", "Chlorine", "Methane"]

## True if the current planet's atmosphere contains free oxygen.
func atmosphere_has_oxygen() -> bool:
	return current_planet_stats.get("atmosphere", "").to_lower().contains("oxygen")

## True if the current planet's atmosphere is toxic to breathe.
func atmosphere_is_poisonous() -> bool:
	var atmo: String = current_planet_stats.get("atmosphere", "").to_lower()
	for marker in ATMOSPHERE_POISON_MARKERS:
		if atmo.contains(marker.to_lower()):
			return true
	return false

## True if the current planet's air can be breathed suitless without health risk.
func atmosphere_is_safe_to_breathe() -> bool:
	return atmosphere_has_oxygen() and not atmosphere_is_poisonous()

# ── Planet map cache ──────────────────────────────────────────────────────────
# Stores the tile state of every visited planet so returning to it restores the
# same map that was generated on first visit.
# Outer key: system_seed (int) — one entry per visited star system.
# Inner key: planet_index (int)
# Value: Array[3] — one Dictionary per TileMapLayer
#   Each dict: { Vector2i cell → [source_id, atlas_x, atlas_y, alt_tile] }
var planet_map_cache: Dictionary = {}

func has_planet_map(planet_index: int) -> bool:
	return planet_map_cache.get(system_seed, {}).has(planet_index)

func cache_planet_map(planet_index: int, layers: Array) -> void:
	if not planet_map_cache.has(system_seed):
		planet_map_cache[system_seed] = {}
	var sys_cache: Dictionary = planet_map_cache[system_seed]
	var saved: Array = []
	for layer: TileMapLayer in layers:
		var d: Dictionary = {}
		for cell: Vector2i in layer.get_used_cells():
			var ac := layer.get_cell_atlas_coords(cell)
			d[cell] = [
				layer.get_cell_source_id(cell),
				ac.x, ac.y,
				layer.get_cell_alternative_tile(cell)
			]
		saved.append(d)
	sys_cache[planet_index] = saved

func restore_planet_map(planet_index: int, layers: Array) -> void:
	var sys_cache: Dictionary = planet_map_cache.get(system_seed, {})
	if not sys_cache.has(planet_index):
		return
	var saved: Array = sys_cache[planet_index]
	for i in range(layers.size()):
		layers[i].clear()
		for cell: Vector2i in saved[i]:
			var t: Array = saved[i][cell]
			layers[i].set_cell(cell, t[0], Vector2i(t[1], t[2]), t[3])

func clear_planet_map_cache() -> void:
	# Clears only the current system's cache; other systems retain their state.
	planet_map_cache.erase(system_seed)
	planet_landing_positions.erase(system_seed)

# ── Landing positions ─────────────────────────────────────────────────────────
# Stores where the shuttle landed on each visited planet so returning players
# spawn at the same spot they left.
# Outer key: system_seed (int), inner key: planet_index (int), value: Vector2.
var planet_landing_positions: Dictionary = {}

func get_landing_pos(planet_index: int) -> Vector2:
	return planet_landing_positions.get(system_seed, {}).get(planet_index, Vector2.ZERO)

func save_landing_pos(planet_index: int, pos: Vector2) -> void:
	if not planet_landing_positions.has(system_seed):
		planet_landing_positions[system_seed] = {}
	planet_landing_positions[system_seed][planet_index] = pos

# ── Surface equipment cache ───────────────────────────────────────────────────
# Stores serialized DeployedEquipment data per planet so equipment survives
# the shuttle up/down scene transition.
# Outer key: system_seed (int), inner key: planet_index (int) → Array of dicts.
var surface_equipment_cache: Dictionary = {}

func has_surface_equipment(planet_index: int) -> bool:
	return surface_equipment_cache.get(system_seed, {}).has(planet_index)

func cache_surface_equipment(planet_index: int, data: Array) -> void:
	if not surface_equipment_cache.has(system_seed):
		surface_equipment_cache[system_seed] = {}
	surface_equipment_cache[system_seed][planet_index] = data

func get_surface_equipment(planet_index: int) -> Array:
	return surface_equipment_cache.get(system_seed, {}).get(planet_index, [])

# ── NPC save state cache ──────────────────────────────────────────────────────
# Populated by SaveManager.load_game() before the scene reloads.
# NPC._restore_from_save() reads from here in _ready().
# Key: npc_id (int) → { "vitals": {...}, "skills": {...} }
var crew_save_data: Dictionary = {}

# ── Atmospheric samples collected per planet ───────────────────────────────────
# Outer key: system_seed (int), inner key: planet_index (int) → Array[int] of tier IDs.
var planet_atmo_samples: Dictionary = {}

func get_atmo_samples(planet_index: int) -> Array:
	return planet_atmo_samples.get(system_seed, {}).get(planet_index, [])

func add_atmo_sample(planet_index: int, tier_id: int) -> void:
	if not planet_atmo_samples.has(system_seed):
		planet_atmo_samples[system_seed] = {}
	var sys: Dictionary = planet_atmo_samples[system_seed]
	if not sys.has(planet_index):
		sys[planet_index] = []
	sys[planet_index].append(tier_id)

# ── Fuel ──────────────────────────────────────────────────────────────────────
signal fuel_changed

const MAX_CHEMICAL_FUEL := 1000.0
const MAX_XENON         := 500.0
const MAX_EXOTIC_MATTER := 200.0
const MAX_DARK_ENERGY   := 200.0

const CHEM_COST_PER_AU  := 40.0
const XENON_COST_PER_AU := 10.0
const JUMP_EXOTIC_COST  := 50.0
const JUMP_DARK_COST    := 50.0

var chemical_fuel : float = MAX_CHEMICAL_FUEL
var xenon         : float = MAX_XENON
var exotic_matter : float = MAX_EXOTIC_MATTER
var dark_energy   : float = MAX_DARK_ENERGY


func calc_travel_cost(from_au: float, to_au: float) -> Dictionary:
	var d = abs(to_au - from_au)
	return { "chemical": d * CHEM_COST_PER_AU, "xenon": d * XENON_COST_PER_AU }


func can_travel(from_au: float, to_au: float) -> bool:
	if not shuttle_on_board:
		return false  # shuttle is not in the bay
	return chemical_fuel >= calc_travel_cost(from_au, to_au)["chemical"]


func can_jump() -> bool:
	if not shuttle_on_board:
		return false  # shuttle is not in the bay
	return exotic_matter >= JUMP_EXOTIC_COST and dark_energy >= JUMP_DARK_COST


func spend_travel(from_au: float, to_au: float) -> void:
	var c := calc_travel_cost(from_au, to_au)
	chemical_fuel = maxf(0.0, chemical_fuel - c["chemical"])
	xenon         = maxf(0.0, xenon         - c["xenon"])
	fuel_changed.emit()


func spend_jump() -> void:
	exotic_matter = maxf(0.0, exotic_matter - JUMP_EXOTIC_COST)
	dark_energy   = maxf(0.0, dark_energy   - JUMP_DARK_COST)
	fuel_changed.emit()


# ── Ship storage ──────────────────────────────────────────────────────────────
# Permanent cargo hold on the spacecraft. Larger capacity than the shuttle.
# Same item schema as shuttle_inventory (+ slot_size / container_type / stackable).
const SHIP_MAX_CAPACITY := 2000
const SHIP_STORAGE_PATH := "res://data/standard_ship_storage.json"

var ship_storage: Array = []

# ── Shuttle inventory ─────────────────────────────────────────────────────────
# Each entry: { name, category, quantity, unit, weight }
#   category : "EQUIPMENT" | "PERSONNEL" | "RESOURCES"
#   weight   : cargo units consumed per item (used for capacity bar)
const SHUTTLE_MAX_CAPACITY := 800
const SHUTTLE_MANIFEST_PATH := "res://data/standard_shuttle_manifest.json"

var shuttle_inventory: Array = []

## Persistent room damage. room_id → float 0.0 (intact) … 1.0 (destroyed).
## Populated by DisasterManager micro_meteorite events; reduced by engineer repair.
var room_damage: Dictionary = {}

## Per-room oxygen level. room_id → float 0.0 (vacuum) … 100.0 (breathable).
## Drains while room_damage > 0; refills from life support once repaired.
var room_oxygen: Dictionary = {}

## Skill levels chosen during new-game skill allocation. skill_name → level (1–6).
## Consumed by player.gd _ready() and cleared immediately after.
var player_start_skills: Dictionary = {}

func _load_shuttle_manifest() -> void:
	var file := FileAccess.open(SHUTTLE_MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open shuttle manifest: " + SHUTTLE_MANIFEST_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary or not parsed.has("items"):
		push_error("Global: shuttle manifest JSON must have an 'items' array")
		return
	shuttle_inventory = parsed["items"]


func _load_ship_storage() -> void:
	var file := FileAccess.open(SHIP_STORAGE_PATH, FileAccess.READ)
	if file == null:
		push_error("Global: cannot open ship storage: " + SHIP_STORAGE_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary or not parsed.has("items"):
		push_error("Global: ship storage JSON must have an 'items' array")
		return
	ship_storage = parsed["items"]
