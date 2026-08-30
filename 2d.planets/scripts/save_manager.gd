extends Node

## SaveManager — persists and restores all game state across sessions.
##
## Usage:
##   SaveManager.save_game(slot)        — write slot N  (0-based)
##   SaveManager.load_game(slot)        — restore slot N into Global, then reload scene
##   SaveManager.slot_exists(slot)      — bool
##   SaveManager.get_slot_info(slot)    — { timestamp, play_time, systems_visited }
##   SaveManager.delete_slot(slot)      — erase a save
##
## After load_game() the caller is responsible for changing to the correct scene.
## Global state is fully populated; scenes read from Global in their _ready().

const SAVE_VERSION := 1
const SAVE_DIR     := "user://saves/"
const MANIFEST     := "user://saves/manifest.json"


# ── Public API ────────────────────────────────────────────────────────────────

func save_game(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)

	# Flush live tilemap → Global cache so the map is included in the save.
	if Global.player_on_surface:
		var world := get_tree().current_scene
		if world != null and world.has_method("cache_map_to_global"):
			world.cache_map_to_global()

	# Flush any papers on the research board back to Global.science_papers.
	if not Global.player_on_surface:
		var spacecraft := get_tree().current_scene
		if spacecraft != null and spacecraft.has_method("flush_research_to_global"):
			spacecraft.flush_research_to_global()

	# Flush the live player's vitals + personal inventory + skills too — all
	# three are only otherwise synced to Global on a scene transition
	# (ship↔surface), so a save taken mid-visit without transitioning first
	# would persist stale data (or, for inventory/skills, nothing at all)
	# without this.
	var players := get_tree().get_nodes_in_group("Player")
	if not players.is_empty():
		var v: VitalsComponent = players[0].get("vitals")
		if v != null:
			Global.player_vitals = v.serialize()
		var inv: InventoryComponent = players[0].get("inventory")
		if inv != null:
			Global.player_inventory = inv.serialize()
		var sk: SkillComponent = players[0].get("skills")
		if sk != null:
			Global.player_skills = sk.serialize()

	var data: Dictionary = {
		"version":   SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(),
		"player":    _ser_player(),
		"mission":   _ser_mission(),
		"ship":      _ser_ship(),
		"location":  _ser_location(),
		"stats":     _ser_stats(),
		"planets":   _ser_planets(),
		"crew":      _ser_crew(),
	}

	var path := _slot_path(slot)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[SaveManager] Cannot write %s (err %d)" % [path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	_update_manifest(slot, data)
	print("[SaveManager] Slot %d saved → %s" % [slot, path])
	return true


func load_game(slot: int) -> bool:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		push_error("[SaveManager] Slot %d not found: %s" % [slot, path])
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[SaveManager] Cannot read %s (err %d)" % [path, FileAccess.get_open_error()])
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[SaveManager] Corrupt save: %s" % path)
		return false

	var data: Dictionary = parsed
	if int(data.get("version", 0)) != SAVE_VERSION:
		push_warning("[SaveManager] Version mismatch in slot %d — loading anyway" % slot)

	_des_player(data.get("player",   {}))
	_des_mission(data.get("mission", {}))
	_des_ship(data.get("ship",       {}))
	_des_location(data.get("location", {}))
	_des_stats(data.get("stats",     {}))
	_des_planets(data.get("planets", {}))
	_des_crew(data.get("crew",       []))

	print("[SaveManager] Slot %d loaded from %s" % [slot, path])
	return true


func slot_exists(slot: int) -> bool:
	return FileAccess.file_exists(_slot_path(slot))


func get_slot_info(slot: int) -> Dictionary:
	return _load_manifest().get(str(slot), {})


func delete_slot(slot: int) -> void:
	var path := _slot_path(slot)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var manifest := _load_manifest()
	manifest.erase(str(slot))
	_write_manifest(manifest)


# ── Serialization helpers ─────────────────────────────────────────────────────

func _ser_player() -> Dictionary:
	return {
		"name":         Global.player_name,
		"role":         Global.player_role,
		"skin":         Global.skin,
		"hair_style":   Global.hair_style,
		"beard_style":  Global.beard_style,
		"female":       Global.female,
		"torso":        Global.torso,
		"top":          Global.top,
		"top_color":    _c(Global.top_color),
		"bottom":       Global.bottom,
		"bottom_color": _c(Global.bottom_color),
		"shoes_color":  _c(Global.shoes_color),
		"inventory":    Global.player_inventory.duplicate(true),
		"vitals":       Global.player_vitals.duplicate(true),
		"skills":       Global.player_skills.duplicate(true),
		"eva_oxygen":   Global.eva_oxygen,
	}


func _ser_mission() -> Dictionary:
	return {
		"tasks":              Global.mission_tasks.duplicate(true),
		"profile_signature":  Global.profile_signature,
		"completed_research": Global.completed_research.duplicate(),
		"go_to_cryogenics":   Global.go_to_cryogenics,
		"science_papers":     Global.science_papers.duplicate(true),
	}


func _ser_ship() -> Dictionary:
	return {
		"chemical_fuel":      Global.chemical_fuel,
		"xenon":              Global.xenon,
		"exotic_matter":      Global.exotic_matter,
		"dark_energy":        Global.dark_energy,
		"shuttle_o2":         Global.shuttle_o2,
		"hydroponics_active": Global.hydroponics_active,
		"water_active":       Global.water_active,
		"hydroponics_tilled": Global.hydroponics_tilled.map(func(c: Vector2i) -> String: return _v2i(c)),
		"hydroponics_plants": Global.hydroponics_plants.duplicate(true),
		"ship_storage":       Global.ship_storage.duplicate(true),
		"shuttle_inventory":  Global.shuttle_inventory.duplicate(true),
	}


func _ser_location() -> Dictionary:
	return {
		"system_seed":           Global.system_seed,
		"current_planet_index":  Global.current_planet_index,
		"destination_star_type": Global.destination_star_type,
		"current_planet_stats":  Global.current_planet_stats.duplicate(true),
		"planet_type":           int(Global.planet_type),
		"player_on_surface":     Global.player_on_surface,
	}


func _ser_stats() -> Dictionary:
	return {
		"play_time_seconds":   Global.play_time_seconds,
		"systems_visited":     Global.systems_visited,
		"planets_visited":     Global.planets_visited,
		"resources_harvested": Global.resources_harvested,
		"scanner_range_bonus": Global.scanner_range_bonus,
		"action_counts":       Global._action_counts.duplicate(true),
	}


func _ser_planets() -> Dictionary:
	return {
		"surveyed":          Global.surveyed_planets.duplicate(true),
		"landing_positions": _ser_landing_positions(),
		"surface_equipment": _ser_nested(Global.surface_equipment_cache),
		"atmo_samples":      _ser_nested(Global.planet_atmo_samples),
		"maps":              _ser_maps(),
	}


func _ser_landing_positions() -> Dictionary:
	var out: Dictionary = {}
	for seed_key: int in Global.planet_landing_positions:
		out[str(seed_key)] = {}
		for planet_key: int in Global.planet_landing_positions[seed_key]:
			var pos: Vector2 = Global.planet_landing_positions[seed_key][planet_key]
			out[str(seed_key)][str(planet_key)] = { "x": pos.x, "y": pos.y }
	return out


func _ser_nested(d: Dictionary) -> Dictionary:
	# { int_seed: { int_planet: value } } → { "seed": { "planet": value } }
	var out: Dictionary = {}
	for seed_key: int in d:
		out[str(seed_key)] = {}
		for planet_key: int in d[seed_key]:
			out[str(seed_key)][str(planet_key)] = d[seed_key][planet_key]
	return out


func _ser_maps() -> Dictionary:
	# planet_map_cache: { seed: { planet_idx: Array[ { Vector2i → [sid,ax,ay,alt] } ] } }
	# Vector2i keys cannot be stored in JSON directly — serialise as "x,y" strings.
	var out: Dictionary = {}
	for seed_key: int in Global.planet_map_cache:
		out[str(seed_key)] = {}
		for planet_key: int in Global.planet_map_cache[seed_key]:
			var layers: Array = Global.planet_map_cache[seed_key][planet_key]
			var s_layers: Array = []
			for layer_dict: Dictionary in layers:
				var s_layer: Dictionary = {}
				for cell: Vector2i in layer_dict:
					s_layer[_v2i(cell)] = layer_dict[cell]
				s_layers.append(s_layer)
			out[str(seed_key)][str(planet_key)] = s_layers
	return out


func _ser_crew() -> Array:
	var out: Array = []
	var npcs: Array = get_tree().get_nodes_in_group("crew_npc") if get_tree() else []
	for node: Node in npcs:
		if not node is NPC:
			continue
		var npc := node as NPC
		var entry: Dictionary = { "id": npc.npc_id, "name": npc.npc_name, "role": npc.role }
		if npc.vitals != null:
			entry["vitals"] = {
				"health":        npc.vitals.health,
				"food":          npc.vitals.food,
				"mood":          npc.vitals.mood,
				"daily_stamina": npc.vitals.daily_stamina,
			}
		if npc.skills != null:
			entry["skills"] = npc.skills.serialize()
		out.append(entry)
	return out


# ── Deserialization helpers ───────────────────────────────────────────────────

func _des_player(d: Dictionary) -> void:
	Global.player_name   = str(d.get("name",       Global.player_name))
	Global.player_role   = str(d.get("role",       Global.player_role))
	Global.skin          = int(d.get("skin",        0))
	Global.hair_style    = int(d.get("hair_style",  0))
	Global.beard_style   = int(d.get("beard_style", 0))
	Global.female        = bool(d.get("female",     false))
	Global.torso         = int(d.get("torso",       0))
	Global.top           = int(d.get("top",         0))
	Global.top_color     = _dc(d.get("top_color",    {}))
	Global.bottom        = int(d.get("bottom",      0))
	Global.bottom_color  = _dc(d.get("bottom_color", {}))
	Global.shoes_color   = _dc(d.get("shoes_color",  {}))
	Global.player_inventory = (d.get("inventory", []) as Array).duplicate(true)
	Global.player_vitals    = (d.get("vitals",    {}) as Dictionary).duplicate(true)
	Global.player_skills    = (d.get("skills",    {}) as Dictionary).duplicate(true)
	Global.eva_oxygen       = float(d.get("eva_oxygen", 100.0))


func _des_mission(d: Dictionary) -> void:
	Global.mission_tasks     = (d.get("tasks", {}) as Dictionary).duplicate(true)
	Global.profile_signature = float(d.get("profile_signature", 0.0))
	Global.go_to_cryogenics  = bool(d.get("go_to_cryogenics",  false))
	Global.completed_research.clear()
	for r: Variant in d.get("completed_research", []):
		Global.completed_research.append(str(r))
	Global.science_papers = (d.get("science_papers", []) as Array).duplicate(true)


func _des_ship(d: Dictionary) -> void:
	Global.chemical_fuel      = float(d.get("chemical_fuel",    Global.MAX_CHEMICAL_FUEL))
	Global.xenon              = float(d.get("xenon",            Global.MAX_XENON))
	Global.exotic_matter      = float(d.get("exotic_matter",    Global.MAX_EXOTIC_MATTER))
	Global.dark_energy        = float(d.get("dark_energy",      Global.MAX_DARK_ENERGY))
	Global.shuttle_o2         = float(d.get("shuttle_o2",       Global.MAX_SHUTTLE_O2))
	Global.hydroponics_active = bool(d.get("hydroponics_active", true))
	Global.water_active       = bool(d.get("water_active",       false))
	var tilled: Array[Vector2i] = []
	for c: String in (d.get("hydroponics_tilled", []) as Array):
		tilled.append(_iv2(c))
	Global.hydroponics_tilled = tilled
	Global.hydroponics_plants = (d.get("hydroponics_plants", []) as Array).duplicate(true)
	Global.ship_storage       = (d.get("ship_storage",     []) as Array).duplicate(true)
	Global.shuttle_inventory  = (d.get("shuttle_inventory", []) as Array).duplicate(true)
	Global.fuel_changed.emit()


func _des_location(d: Dictionary) -> void:
	Global.system_seed           = int(d.get("system_seed",           -1))
	Global.current_planet_index  = int(d.get("current_planet_index",  -1))
	Global.destination_star_type = int(d.get("destination_star_type", -1))
	Global.current_planet_stats  = (d.get("current_planet_stats", {}) as Dictionary).duplicate(true)
	Global.planet_type           = int(d.get("planet_type", -1))
	Global.player_on_surface     = bool(d.get("player_on_surface", false))


func _des_stats(d: Dictionary) -> void:
	Global.play_time_seconds   = float(d.get("play_time_seconds",   0.0))
	Global.systems_visited     = int(d.get("systems_visited",       1))
	Global.planets_visited     = int(d.get("planets_visited",       0))
	Global.resources_harvested = int(d.get("resources_harvested",   0))
	Global.scanner_range_bonus = float(d.get("scanner_range_bonus", 0.0))
	Global._action_counts      = (d.get("action_counts", {}) as Dictionary).duplicate(true)


func _des_planets(d: Dictionary) -> void:
	Global.surveyed_planets        = (d.get("surveyed", {}) as Dictionary).duplicate(true)
	Global.surface_equipment_cache = _des_nested(d.get("surface_equipment", {}))
	Global.planet_atmo_samples     = _des_nested(d.get("atmo_samples",      {}))
	_des_landing_positions(d.get("landing_positions", {}))
	Global.planet_map_cache        = _des_maps(d.get("maps", {}))


func _des_landing_positions(d: Dictionary) -> void:
	Global.planet_landing_positions.clear()
	for seed_str: String in d:
		var seed_int := int(seed_str)
		Global.planet_landing_positions[seed_int] = {}
		for planet_str: String in d[seed_str]:
			var p: Dictionary = d[seed_str][planet_str]
			Global.planet_landing_positions[seed_int][int(planet_str)] = \
				Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))


func _des_nested(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for seed_str: String in d:
		out[int(seed_str)] = {}
		for planet_str: String in d[seed_str]:
			out[int(seed_str)][int(planet_str)] = d[seed_str][planet_str]
	return out


func _des_maps(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for seed_str: String in d:
		out[int(seed_str)] = {}
		for planet_str: String in d[seed_str]:
			var s_layers: Array = d[seed_str][planet_str]
			var layers: Array = []
			for s_layer: Dictionary in s_layers:
				var layer_dict: Dictionary = {}
				for cell_key: String in s_layer:
					layer_dict[_iv2(cell_key)] = s_layer[cell_key]
				layers.append(layer_dict)
			out[int(seed_str)][int(planet_str)] = layers
	return out


func _des_crew(data: Array) -> void:
	# Populate Global.crew_save_data so NPC._restore_from_save() picks it up on _ready().
	Global.crew_save_data.clear()
	for entry: Dictionary in data:
		var npc_id: int = int(entry.get("id", -1))
		if npc_id < 0:
			continue
		Global.crew_save_data[npc_id] = {}
		if entry.has("vitals"):
			Global.crew_save_data[npc_id]["vitals"] = (entry["vitals"] as Dictionary).duplicate(true)
		if entry.has("skills"):
			Global.crew_save_data[npc_id]["skills"] = (entry["skills"] as Dictionary).duplicate(true)

	# Also patch live nodes if they're already in the scene tree (hot-reload / debug).
	var npcs: Array = get_tree().get_nodes_in_group("crew_npc") if get_tree() else []
	for node: Node in npcs:
		if not node is NPC:
			continue
		(node as NPC)._restore_from_save()


# ── Manifest ──────────────────────────────────────────────────────────────────

func _update_manifest(slot: int, data: Dictionary) -> void:
	var manifest := _load_manifest()
	manifest[str(slot)] = {
		"timestamp":       data.get("timestamp", ""),
		"play_time":       data.get("stats",    {}).get("play_time_seconds", 0.0),
		"systems_visited": data.get("stats",    {}).get("systems_visited",   1),
		"system_seed":     data.get("location", {}).get("system_seed",       -1),
	}
	_write_manifest(manifest)


func _load_manifest() -> Dictionary:
	if not FileAccess.file_exists(MANIFEST):
		return {}
	var file := FileAccess.open(MANIFEST, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _write_manifest(manifest: Dictionary) -> void:
	var file := FileAccess.open(MANIFEST, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(manifest, "\t"))
		file.close()


# ── Tiny conversion utilities ─────────────────────────────────────────────────

func _slot_path(slot: int) -> String:
	return SAVE_DIR + "slot_%d.json" % slot

func _v2i(v: Vector2i) -> String:
	return "%d,%d" % [v.x, v.y]

func _iv2(k: String) -> Vector2i:
	var parts := k.split(",")
	return Vector2i(int(parts[0]), int(parts[1]))

func _c(color: Color) -> Dictionary:
	return { "r": color.r, "g": color.g, "b": color.b, "a": color.a }

func _dc(d: Variant) -> Color:
	if not d is Dictionary or (d as Dictionary).is_empty():
		return Color.WHITE
	return Color(float(d.get("r", 1.0)), float(d.get("g", 1.0)),
				 float(d.get("b", 1.0)), float(d.get("a", 1.0)))
