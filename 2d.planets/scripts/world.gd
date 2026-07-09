extends Node2D

const NPC_SCENE = preload("res://scenes/npc.tscn")

## Offsets (in pixels) from the landing position where each crew member spawns.
const NPC_LAND_OFFSETS: Array[Vector2] = [
	Vector2(-48.0, -48.0),
	Vector2(  0.0, -48.0),
	Vector2( 48.0, -48.0),
	Vector2(-48.0,  48.0),
	Vector2(  0.0,  48.0),
	Vector2( 48.0,  48.0),
]

@onready var dna_proto = preload("res://scripts/WorldGen/DNA.tscn")
@onready var my_generator: MapGeneratorComponent = $TileMap/MapGeneratorComponent
@onready var tile_map: TileMapLayer = $TileMap/TileMapLayer

@onready var tile_map_layer_1: TileMapLayer = my_generator.tilemap_layer_1
@onready var tile_map_layer_2: TileMapLayer = my_generator.tilemap_layer_2

@onready var shuttle: Node2D       = $Shuttle
@onready var player_node: CharacterBody2D = $Player

var crew_npcs: Array[NPC] = []

const BIOME_CONFIG_PATH := "res://data/biome_seeds.json"
var biome_config: Dictionary = {}

# ── Landing selection ─────────────────────────────────────────────────────────
# tile size 32 * TileMapLayer scale 2 = 64 px per tile in world space
const TILE_WORLD_SIZE := 64.0

const SHUTTLE_ROTATION_SPEED := 2.0    # radians / second
const SHUTTLE_ACCEL          := 250.0  # pixels / second²
const SHUTTLE_MAX_SPEED      := 500.0  # pixels / second
const SHUTTLE_DRAG           := 0.4    # fraction of speed lost per second (gentle glide)
const SHUTTLE_BRAKE_DRAG     := 4.0    # stronger damping when ui_down held

var _selecting_landing  := false
var _selection_canvas: CanvasLayer = null
var _shuttle_velocity   := Vector2.ZERO

var _shuttle_layer: CanvasLayer = null
var _shuttle_panel: ShuttlePanel = null

# ─────────────────────────────────────────────────────────────────────────────
# BIOME DEFINITIONS — base TileMapLayer (Hexa2.png, TileSet_71j4m, source 2)
#
#   col →    0             1            2            3
#   row 0  Tan/Sand(0)   Orange(1)   Brown(2)    Dark Brown(3)
#   row 1  Yel-Green(4)  Mid Green(5) Dark Green(6) Deep Green(7)
#   row 2  Lt Yellow(8)  Pale Yel(9)  Lt Green(10)  Yellow(11)
#   row 3  Blue(12)      Cyan(13)     Lt Grey(14)   Dark Grey(15)
#
# Each entry defines terrain indices for the base flood-fill and terrain seeds.
#   base  — flood-fill ground (entire map before seeds run)
#   water — water / rivers / lava flows
#   dirt  — soil / dust / island patches
#   rocks — stone outcrops / obsidian / seabed rock
# ─────────────────────────────────────────────────────────────────────────────

const PLANET_TERRAIN = {
	Global.PlanetType.ARID: {
		"base":   14,  # Lt Grey    — barren rocky surface
		"water":  15,  # Dark Grey  — dried-up basins (no real water)
		"dirt":    0,  # Tan/Sand   — dust and sand patches
		"rocks":   3,  # Dark Brown — stone outcrops
	},
	Global.PlanetType.DESERT: {
		"base":    0,  # Tan/Sand   — dominant sandy surface
		"water":  13,  # Cyan       — rare oasis pools
		"dirt":    8,  # Lt Yellow  — pale dunes
		"rocks":   1,  # Orange     — eroded orange rock
	},
	Global.PlanetType.OCEANIC: {
		"base":   12,  # Blue       — deep ocean floor
		"water":  12,  # Blue       — open water
		"dirt":    5,  # Mid Green  — small island vegetation
		"rocks":  14,  # Lt Grey    — submerged rocky seabed
	},
	Global.PlanetType.VOLCANIC: {
		"base":    3,  # Dark Brown — solidified lava plains
		"water":  11,  # Yellow     — lava flows (hot, glowing)
		"dirt":    2,  # Brown      — cooled lava / ash deposits
		"rocks":  15,  # Dark Grey  — obsidian and basalt
	},
	Global.PlanetType.TERRESTRIAL: {
		"base":    6,  # Dark Green — lush forest ground
		"water":  12,  # Blue       — rivers and lakes
		"dirt":    9,  # Pale Yel   — dirt paths and sandy soil
		"rocks":  14,  # Lt Grey    — mountain stone
	},
	Global.PlanetType.FROZEN: {
		"base":   14,  # Lt Grey    — snow and ice surface
		"water":  12,  # Blue       — deep frozen ocean / cracks
		"dirt":   13,  # Cyan       — ice patches and frost
		"rocks":  15,  # Dark Grey  — exposed rock through ice
	},
}

var main_tile_is_terrain: bool = true
var dna_field = []
var tile_id = 0

var map_width  = 256
var map_height = 256
var offset     = -1

var planet_type = Global.PlanetType.ARID

# ── Tile movement modifiers ───────────────────────────────────────────────────
# Populated in _build_tile_modifier_table() after biome_config and planet_type
# are both known.  Key: "source_id:atlas_x:atlas_y" → float (0.0–1.0).
# 1.0 = full speed;  lower = slower terrain.
var _tile_modifier_table: Dictionary = {}

# ── Day / night cycle ────────────────────────────────────────────────────────
var day_night: DayNightCycle = null

# ── Survey results panel ──────────────────────────────────────────────────────
var _survey_layer: CanvasLayer        = null
var _survey_panel: SurveyResultsPanel = null
var _scan_ring_layer: CanvasLayer     = null

# ── Sculpting panel ───────────────────────────────────────────────────────────
var _sculpting_layer: CanvasLayer    = null
var _sculpting_panel: SculptingPanel = null

# ── Item use handlers ─────────────────────────────────────────────────────────

func _register_item_handlers() -> void:
	player_node.actions.set_context(ActionComponent.Context.SURFACE)
	player_node.actions.clear_handlers()
	if not player_node.item_placed_on_world.is_connected(_on_item_placed_on_world):
		player_node.item_placed_on_world.connect(_on_item_placed_on_world)
	player_node.actions.register_handler("geological_scanner",  _use_geological_scanner)
	player_node.actions.register_handler("quantum_scanner",     _use_geological_scanner)
	player_node.actions.register_handler("scanner_module",      _use_scanner_module)
	player_node.actions.register_handler("sculpting_tools",     _use_sculpting_tools)
	player_node.actions.register_handler("portable_miner",      _use_portable_miner)
	player_node.actions.register_handler("atmospheric_sampler", _use_atmospheric_sampler)
	player_node.actions.register_handler("bio_scanner",         _use_bio_scanner)
	player_node.actions.register_handler("radiation_detector",  _use_radiation_detector)
	player_node.actions.register_handler("med_kit",             _use_med_kit)
	player_node.actions.register_handler("survival_pack",       _use_survival_pack)
	player_node.actions.register_handler("sample_container",    _use_sample_container)
	player_node.actions.register_handler("field_lab_kit",       _use_field_lab_kit)


func _use_geological_scanner(item: Dictionary) -> void:
	var stats     := Global.current_planet_stats
	var type_name: String = stats.get("planet_type_name", "UNKNOWN")
	var all_resources := Global.survey_planet(
		Global.current_planet_index, type_name, Global.system_seed)
	# Inventory dicts don't carry db fields like scan_range — resolve from items_db.
	var base_range: float = 500.0
	if item.has("scan_range"):
		base_range = float(item["scan_range"])
	else:
		var db_entry: Variant = Global.get_item(item.get("id", ""))
		if db_entry == null:
			for e in Global.items_db:
				if e.get("name", "") == item.get("name", ""):
					db_entry = e
					break
		if db_entry != null:
			base_range = float(db_entry.get("scan_range", 500))
	var science_lv: int        = player_node.skills.get_level(SkillComponent.SCIENCE)
	var effective_range: float = base_range + science_lv * 25.0 + Global.scanner_range_bonus
	var positioned             := _assign_resource_positions(all_resources)
	var in_range: Array = positioned.filter(
		func(r: Dictionary) -> bool: return float(r.get("dist", 0.0)) <= effective_range)
	_show_scan_ring()
	_show_survey_panel(in_range, type_name, effective_range)
	player_node.skills.add_xp(SkillComponent.SCIENCE, 5)


func _assign_resource_positions(resources: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:pos" % [Global.system_seed, Global.current_planet_index])
	var result: Array = []
	for entry: Variant in resources:
		var level: int = int(entry.get("level", 1))
		var min_d: float
		var max_d: float
		match level:
			1: min_d = 100.0; max_d = 800.0
			2: min_d = 400.0; max_d = 1500.0
			_: min_d = 800.0; max_d = 2500.0
		var d: Dictionary = (entry as Dictionary).duplicate()
		d["dist"] = rng.randf_range(min_d, max_d)
		result.append(d)
	return result


func _use_scanner_module(_item: Dictionary) -> void:
	Global.scanner_range_bonus += 250.0


func _use_sculpting_tools(_item: Dictionary) -> void:
	if _sculpting_layer == null:
		_sculpting_layer = CanvasLayer.new()
		add_child(_sculpting_layer)
		_sculpting_panel = SculptingPanel.new()
		_sculpting_layer.add_child(_sculpting_panel)
		_sculpting_panel.setup(player_node.skills, player_node.inventory)
		_sculpting_panel.close_requested.connect(
			func() -> void: _sculpting_layer.visible = false)
	_sculpting_panel.populate()
	_sculpting_layer.visible = true


func _show_scan_ring() -> void:
	if _scan_ring_layer == null:
		_scan_ring_layer = CanvasLayer.new()
		add_child(_scan_ring_layer)
	for child in _scan_ring_layer.get_children():
		child.queue_free()
	_scan_ring_layer.add_child(_ScanRing.new())


func _show_survey_panel(resources: Array, planet_type_name: String, scan_range: float = 0.0) -> void:
	if _survey_layer == null:
		_survey_layer = CanvasLayer.new()
		add_child(_survey_layer)
		_survey_panel = SurveyResultsPanel.new()
		_survey_layer.add_child(_survey_panel)
		_survey_panel.close_requested.connect(
			func() -> void: _survey_layer.visible = false)
	_survey_panel.populate(resources, planet_type_name, scan_range)
	_survey_layer.visible = true


func _use_portable_miner(_item: Dictionary) -> void:
	print("[Portable Miner] Drag the miner from your inventory or hand slot to place it on the surface.")


func _use_atmospheric_sampler(_item: Dictionary) -> void:
	var stats := Global.current_planet_stats
	print("[Atmo Sampler] %s — temperature: %s, hazard: %d" % [
		stats.get("atmosphere", "None"),
		stats.get("temperature", "?"),
		stats.get("hazard_level", 0),
	])


func _use_bio_scanner(_item: Dictionary) -> void:
	var stats := Global.current_planet_stats
	var detected: bool = stats.get("life_detected", false)
	print("[Bio Scanner] Life detected: %s" % str(detected))


func _use_radiation_detector(_item: Dictionary) -> void:
	var hazard: int = Global.current_planet_stats.get("hazard_level", 0)
	print("[Radiation Detector] Hazard level: %d / 10" % hazard)


func _use_med_kit(_item: Dictionary) -> void:
	player_node.vitals.heal(50.0)
	print("[Med Kit] Healed 50 HP → %.0f / %.0f" % [
		player_node.vitals.health, VitalsComponent.MAX_HEALTH])


func _use_survival_pack(_item: Dictionary) -> void:
	player_node.vitals.eat(30.0)
	player_node.vitals.heal(10.0)
	print("[Survival Pack] Emergency rations consumed.")


func _use_sample_container(_item: Dictionary) -> void:
	var pos := player_node.global_position
	print("[Sample Container] Surface sample collected at (%.0f, %.0f)" % [pos.x, pos.y])


func _use_field_lab_kit(_item: Dictionary) -> void:
	var stats := Global.current_planet_stats
	print("[Field Lab Kit] On-site analysis: fertility %d%%, water %d%%" % [
		stats.get("fertility", 0),
		stats.get("water_coverage", 0),
	])


func _on_item_placed_on_world(item: Dictionary, world_pos: Vector2) -> void:
	# Inventory dicts don't carry the 'placeable' flag — resolve it from the DB.
	var db: Variant = Global.get_item(item.get("id", ""))
	if db == null:
		for e in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db = e
				break
	if db == null or not db.get("placeable", false):
		return
	# Merge: DB entry supplies equipment config; inventory item supplies quantity/weight.
	var full: Dictionary = db.duplicate()
	full.merge(item)   # adds keys absent from DB without overwriting DB fields
	_place_equipment(full, world_pos)
	print("[%s] Placed at (%.0f, %.0f)" % [full.get("name", "?"), world_pos.x, world_pos.y])


const _DEPLOYED_SCENE := preload("res://scenes/deployed_equipment.tscn")

func _place_equipment(item: Dictionary, world_pos: Vector2) -> void:
	var eq := _DEPLOYED_SCENE.instantiate() as DeployedEquipment
	eq.item_data     = item
	eq.placer_skills = player_node.skills
	eq.position      = world_pos
	add_child(eq)


# ── Cloud shadows ─────────────────────────────────────────────────────────────
var _cloud_layer: Node2D = null

## World-space wind vector (pixels / second).
## Change this at runtime to trigger wind events — all clouds follow it instantly.
## X = east/west component, Y = north/south component.
var wind_velocity: Vector2 = Vector2.ZERO

# Per-atmosphere cloud settings: [count, alpha, Color shadow tint]
const CLOUD_PRESETS := {
	"Nitrogen-Oxygen Mix":   [8,  0.18, Color(0.05, 0.06, 0.15, 1.0)],
	"Thin Carbon Dioxide":   [3,  0.10, Color(0.10, 0.08, 0.05, 1.0)],
	"Thin Nitrogen Mix":     [3,  0.08, Color(0.08, 0.08, 0.06, 1.0)],
	"Toxic Sulfur Dioxide":  [6,  0.22, Color(0.18, 0.14, 0.02, 1.0)],
}

# Baseline wind speed (px/s) per planet type — set once in _start_cloud_layer().
# Storms or weather events can push wind_velocity well beyond these values.
const WIND_BASE := {
	Global.PlanetType.ARID:        Vector2(18.0,  2.0),
	Global.PlanetType.DESERT:      Vector2(22.0,  4.0),
	Global.PlanetType.OCEANIC:     Vector2(12.0,  1.0),
	Global.PlanetType.VOLCANIC:    Vector2(30.0,  8.0),
	Global.PlanetType.TERRESTRIAL: Vector2(10.0,  1.5),
	Global.PlanetType.FROZEN:      Vector2(26.0,  6.0),
}

func _ready():
	Global.time_scale = 1.0   # no time warp on the surface
	_load_biome_config()
	planet_type = Global.planet_type
	_build_tile_modifier_table()
	print(planet_type)

	if Global.has_planet_map(Global.current_planet_index):
		# Returning to a visited planet — restore map and drop player where they left
		Global.restore_planet_map(Global.current_planet_index, [tile_map, tile_map_layer_1, tile_map_layer_2])

		var saved := Global.get_landing_pos(Global.current_planet_index)
		_place_at(saved)
	else:
		Global.planets_visited += 1
		world_generator()
		var saved := Global.get_landing_pos(Global.current_planet_index)
		if saved != Vector2.ZERO:
			_place_at(saved)
		else:
			_enter_landing_selection()

	_start_cloud_layer()
	_start_day_night_cycle()
	_register_item_handlers()
	_start_disaster_manager()


var _disaster_manager: DisasterManager = null

func _start_disaster_manager() -> void:
	var atmo: String = Global.current_planet_stats.get("atmosphere", "None")
	_disaster_manager = DisasterManager.new()
	_disaster_manager.setup_surface(self, planet_type, atmo, player_node)
	add_child(_disaster_manager)
	_disaster_manager.wind_changed.connect(set_wind)
	_disaster_manager.camera_shake.connect(_on_disaster_camera_shake)


func _on_disaster_camera_shake(strength: float, duration: float) -> void:
	var cam: Camera2D = player_node.get_node_or_null("Camera2D")
	if cam == null:
		return
	var tween := create_tween()
	var elapsed := 0.0
	var step := 0.05
	var origin := cam.offset
	while elapsed < duration:
		var s := strength * (1.0 - elapsed / duration) * 6.0
		tween.tween_property(cam, "offset",
			origin + Vector2(randf_range(-s, s), randf_range(-s, s)), step)
		elapsed += step
	tween.tween_property(cam, "offset", origin, step)


func _place_at(pos: Vector2) -> void:
	shuttle.position     = pos
	player_node.position = pos
	_restore_player_vitals()
	_build_planet_nav_region()
	_spawn_crew(pos)
	_equip_surface_gear()
	_restore_surface_equipment()


func _restore_surface_equipment() -> void:
	if not Global.has_surface_equipment(Global.current_planet_index):
		return
	for entry: Variant in Global.get_surface_equipment(Global.current_planet_index):
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry.get("item_data", {})
		if item.is_empty():
			continue
		var eq := _DEPLOYED_SCENE.instantiate() as DeployedEquipment
		var pos_d: Dictionary = entry.get("position", {})
		eq.item_data     = item
		eq.placer_skills = player_node.skills
		eq.position      = Vector2(float(pos_d.get("x", 0.0)), float(pos_d.get("y", 0.0)))
		add_child(eq)
		eq.restore_equipment_state(entry.get("equipment", {}))

func _enter_landing_selection() -> void:
	_selecting_landing = true
	player_node.visible = false
	player_node.set_physics_process(false)
	player_node.set_process_input(false)
	# Zoom out so the player can see more of the map while picking
	player_node.get_node("Camera2D").zoom = Vector2(2, 2)
	# Keep camera centred on the map while in selection mode
	_shuttle_velocity    = Vector2.ZERO
	shuttle.rotation     = 0.0
	player_node.position = Vector2(8192, 8192)
	shuttle.position     = Vector2(8192, 8192)
	# Instruction overlay (stays on screen regardless of camera)
	_selection_canvas = CanvasLayer.new()
	add_child(_selection_canvas)
	var label := Label.new()
	label.text = "LANDING APPROACH  |  ← → Rotate   ↑ Thrust   ↓ Brake   ENTER Land"
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_font_size_override("font_size", 14)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0, 8)
	_selection_canvas.add_child(label)

func _input(event: InputEvent) -> void:
	if not _selecting_landing:
		return
	if event.is_action_pressed("ui_accept"):
		_confirm_landing()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_process_clouds(delta)

	if not _selecting_landing:
		return

	# ── Rotation ──────────────────────────────────────────────────────────────
	if Input.is_action_pressed("ui_left"):
		shuttle.rotation -= SHUTTLE_ROTATION_SPEED * delta
	if Input.is_action_pressed("ui_right"):
		shuttle.rotation += SHUTTLE_ROTATION_SPEED * delta

	# ── Thrust / brake ────────────────────────────────────────────────────────
	var facing := Vector2(cos(shuttle.rotation), sin(shuttle.rotation))
	if Input.is_action_pressed("ui_up"):
		_shuttle_velocity += facing * SHUTTLE_ACCEL * delta
		_shuttle_velocity  = _shuttle_velocity.limit_length(SHUTTLE_MAX_SPEED)

	var drag := SHUTTLE_BRAKE_DRAG if Input.is_action_pressed("ui_down") else SHUTTLE_DRAG
	_shuttle_velocity = _shuttle_velocity.lerp(Vector2.ZERO, drag * delta)

	# ── Move & clamp to map bounds ─────────────────────────────────────────────
	shuttle.position += _shuttle_velocity * delta
	var min_c = (offset + 1) * TILE_WORLD_SIZE
	var max_c = (offset + map_width - 1) * TILE_WORLD_SIZE
	shuttle.position.x = clamp(shuttle.position.x, min_c, max_c)
	shuttle.position.y = clamp(shuttle.position.y, min_c, max_c)

	# ── Camera follows shuttle ─────────────────────────────────────────────────
	player_node.position = shuttle.position

func _confirm_landing() -> void:
	_selecting_landing = false
	# Clamp within map tile bounds
	var min_c = (offset + 1) * TILE_WORLD_SIZE
	var max_c = (offset + map_width - 1) * TILE_WORLD_SIZE
	var pos   := shuttle.position
	pos.x = clamp(pos.x, min_c, max_c)
	pos.y = clamp(pos.y, min_c, max_c)
	shuttle.position     = pos
	player_node.position = pos
	player_node.visible  = true
	player_node.set_physics_process(true)
	player_node.set_process_input(true)
	player_node.get_node("Camera2D").zoom = Vector2(5, 5)
	if _selection_canvas:
		_selection_canvas.queue_free()
		_selection_canvas = null
	Global.save_landing_pos(Global.current_planet_index, pos)
	_restore_player_vitals()
	_build_planet_nav_region()
	_spawn_crew(pos)
	_equip_surface_gear()

func _load_biome_config() -> void:
	var file := FileAccess.open(BIOME_CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("Failed to open %s: error %d" % [BIOME_CONFIG_PATH, FileAccess.get_open_error()])
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("biome_seeds.json root is not a dictionary")
		return
	biome_config = parsed

func get_initial_tile_terrain_planet_type():
	tile_id = PLANET_TERRAIN[planet_type]["base"]


# ── Tile movement modifier ────────────────────────────────────────────────────

## Build a source_id:atlas_x:atlas_y → move_modifier lookup for the current
## planet type.  Called once in _ready() after biome_config and planet_type
## are both known.  When two entries share atlas coords the most restrictive
## (lowest) modifier wins.
func _build_tile_modifier_table() -> void:
	_tile_modifier_table.clear()
	var planet_key: String = Global.PlanetType.keys()[planet_type]
	var biome: Dictionary  = biome_config.get(planet_key, {})
	for layer_key in ["layer1", "layer2"]:
		for entry: Dictionary in biome.get(layer_key, []):
			var mod: float = float(entry.get("move_modifier", 1.0))
			var sid: int   = int(entry.get("source_id", 0))
			for coord in entry.get("coords", []):
				var key := "%d:%d:%d" % [sid, int(coord[0]), int(coord[1])]
				if not _tile_modifier_table.has(key) or mod < _tile_modifier_table[key]:
					_tile_modifier_table[key] = mod


## Return the movement speed modifier (0.0–1.0) for the tile at world_pos.
## Checks layer 2 first, then layer 1; falls back to 1.0 (open ground).
func get_tile_move_modifier(world_pos: Vector2) -> float:
	for layer: TileMapLayer in [tile_map_layer_2, tile_map_layer_1]:
		var cell := layer.local_to_map(layer.to_local(world_pos))
		var sid   := layer.get_cell_source_id(cell)
		if sid == -1:
			continue
		var ac  := layer.get_cell_atlas_coords(cell)
		var key := "%d:%d:%d" % [sid, ac.x, ac.y]
		if _tile_modifier_table.has(key):
			return _tile_modifier_table[key]
	return 1.0

# ─────────────────────────────────────────────────────────────────────────────
# INITIAL MAP  (flood-fills the base TileMapLayer with the planet's terrain)
# ─────────────────────────────────────────────────────────────────────────────

func make_initial_map(width, height, p_offset):
	var my_tilemap  = tile_map
	var seed_cells  = []
	var base_dna    = _make_base_dna()

	for make_y in range(height):
		for make_x in range(width):
			var my_dna = dna_proto.instantiate()
			my_dna.vegetable = base_dna.vegetable
			my_dna.mineral   = base_dna.mineral
			my_dna.water     = base_dna.water
			my_dna.red       = base_dna.red
			my_dna.green     = base_dna.green
			my_dna.blue      = base_dna.blue

			if main_tile_is_terrain:
				seed_cells.append(Vector2i(make_x + p_offset, make_y + p_offset))
			else:
				my_tilemap.set_cell(Vector2i(make_x + p_offset, make_y + p_offset), tile_id)

			dna_field.append({'x': make_x + p_offset, 'y': make_y + p_offset, 'DNA': my_dna})

	if main_tile_is_terrain:
		my_tilemap.set_cells_terrain_connect(seed_cells, 0, tile_id)

# Returns the DNA fingerprint that matches the planet's base terrain.
# Used to flood-fill the initial map so delta_energy comparisons are meaningful.
func _make_base_dna() -> Object:
	var d = dna_proto.instantiate()
	match planet_type:
		Global.PlanetType.ARID:
			d.vegetable = 0.05; d.mineral = 0.80; d.water = 0.02
			d.red = 0.70;       d.green   = 0.55; d.blue  = 0.30
		Global.PlanetType.DESERT:
			d.vegetable = 0.05; d.mineral = 0.70; d.water = 0.02
			d.red = 0.85;       d.green   = 0.65; d.blue  = 0.30
		Global.PlanetType.OCEANIC:
			d.vegetable = 0.10; d.mineral = 0.05; d.water = 0.95
			d.red = 0.05;       d.green   = 0.25; d.blue  = 0.85
		Global.PlanetType.VOLCANIC:
			d.vegetable = 0.00; d.mineral = 0.95; d.water = 0.00
			d.red = 0.20;       d.green   = 0.10; d.blue  = 0.08
		Global.PlanetType.TERRESTRIAL:
			d.vegetable = 0.65; d.mineral = 0.15; d.water = 0.25
			d.red = 0.30;       d.green   = 0.70; d.blue  = 0.20
		Global.PlanetType.FROZEN:
			d.vegetable = 0.02; d.mineral = 0.40; d.water = 0.70
			d.red = 0.72;       d.green   = 0.82; d.blue  = 0.95
	return d

# ─────────────────────────────────────────────────────────────────────────────
# WORLD GENERATOR ENTRY POINT
# ─────────────────────────────────────────────────────────────────────────────

func world_generator():
	get_initial_tile_terrain_planet_type()
	create_map()

func open_shuttle_panel() -> void:
	if _shuttle_layer == null:
		_shuttle_layer = CanvasLayer.new()
		add_child(_shuttle_layer)
		_shuttle_panel = ShuttlePanel.new()
		_shuttle_layer.add_child(_shuttle_panel)
		_shuttle_panel.setup(player_node.inventory, player_node)
		_shuttle_panel.board_requested.connect(ascend_shuttle)
		_shuttle_panel.close_requested.connect(_close_shuttle_panel)
	else:
		_shuttle_panel.populate()
	_shuttle_layer.visible = true


func _close_shuttle_panel() -> void:
	if _shuttle_layer != null:
		_shuttle_layer.visible = false


func is_panel_open() -> bool:
	return _shuttle_layer != null and _shuttle_layer.visible


func close_active_panel() -> bool:
	if _survey_layer != null and _survey_layer.visible:
		_survey_layer.visible = false
		return true
	if _sculpting_layer != null and _sculpting_layer.visible:
		_sculpting_layer.visible = false
		return true
	if _shuttle_layer != null and _shuttle_layer.visible:
		_shuttle_layer.visible = false
		return true
	return false


func ascend_shuttle() -> void:
	Global.player_vitals = player_node.vitals.serialize()
	Global.eva_oxygen    = player_node.player_composition.eva_suit.oxygen
	Global.save_landing_pos(Global.current_planet_index, player_node.position)
	Global.cache_planet_map(Global.current_planet_index, [tile_map, tile_map_layer_1, tile_map_layer_2])
	Global.cache_surface_equipment(Global.current_planet_index, _collect_surface_equipment())
	get_tree().change_scene_to_file("res://scenes/spacecraft_base.tscn")


func _collect_surface_equipment() -> Array:
	var result: Array = []
	for child in get_children():
		if child is DeployedEquipment:
			result.append(child.serialize())
	return result


## Restore previously saved vitals into the (freshly instantiated) player node.
## Does nothing on first launch when no vitals have been saved yet.
func _restore_player_vitals() -> void:
	if not Global.player_vitals.is_empty():
		player_node.vitals.deserialize(Global.player_vitals)

func create_map():
	make_initial_map(map_width, map_height, offset)

	my_generator.my_init()
	my_generator.my_grow_type   = my_generator.Grow_type.GROW_8X8
	my_generator.my_grow_number = my_generator.Grow_number.QUADRUPLE
	my_generator.grow_coef      = 4.0
	my_generator.dna_field      = dna_field
	my_generator.map_height     = map_height
	my_generator.map_width      = map_width
	my_generator.offset         = offset

	# ── Pass 1: base terrain patches + river ─────────────────────────────────
	_create_terrain_seeds()
	my_generator.propagate()

	# River — direction and variance vary by planet
	var river_seed = {'x': offset, 'y': 60, 'DNA': _create_water_dna(), 'energy': 100}
	_run_river(river_seed)

	# ── Pass 2: biome detail on layer 1 ──────────────────────────────────────
	my_generator.reset_seeds()
	my_generator.my_grow_number = my_generator.Grow_number.DOUBLE
	_create_biome_seeds_layer1()
	my_generator.propagate()

	# ── Pass 3: fine detail on layer 2 ───────────────────────────────────────
	my_generator.reset_seeds()
	my_generator.my_grow_number = my_generator.Grow_number.SINGLE
	_create_biome_seeds_layer2()
	my_generator.propagate()

	# ── Cleanup: erase tiles placed outside map bounds ────────────────────────
	_clear_outside_bounds(tile_map)
	_clear_outside_bounds(tile_map_layer_1)
	_clear_outside_bounds(tile_map_layer_2)

func _clear_outside_bounds(layer: TileMapLayer) -> void:
	for cell in layer.get_used_cells():
		if cell.x < offset or cell.x >= offset + map_width or \
		   cell.y < offset or cell.y >= offset + map_height:
			layer.erase_cell(cell)

# ─────────────────────────────────────────────────────────────────────────────
# CLOUD SHADOWS
# Spawns drifting Polygon2D blobs between the tilemap and the player to simulate
# cloud shadows on atmospheric planets.  Each blob slowly drifts in a fixed
# direction and wraps around when it leaves the map bounds.
# ─────────────────────────────────────────────────────────────────────────────

func _start_cloud_layer() -> void:
	var atmo: String = Global.current_planet_stats.get("atmosphere", "")
	if not CLOUD_PRESETS.has(atmo):
		return

	var preset: Array = CLOUD_PRESETS[atmo]
	var count:  int   = preset[0]
	var alpha:  float = preset[1]
	var tint:   Color = preset[2]

	# Set baseline wind for this planet type.
	wind_velocity = WIND_BASE.get(planet_type, Vector2(12.0, 1.0))

	_cloud_layer      = Node2D.new()
	_cloud_layer.name = "CloudShadowLayer"
	_cloud_layer.z_index = 1          # above tiles (z 0), below player (z 2+)
	add_child(_cloud_layer)

	var rng := RandomNumberGenerator.new()
	rng.seed = Global.system_seed ^ (Global.current_planet_index * 1337)

	var map_px: float = map_width  * TILE_WORLD_SIZE
	var origin: float = offset     * TILE_WORLD_SIZE

	for i in count:
		var base_r: float = rng.randf_range(100.0, 260.0)
		var aspect: float = rng.randf_range(1.5,  3.2)

		var cloud := _CloudBlob.new()
		cloud.init_blob(tint, alpha, _make_cloud_polygon(rng, base_r, aspect))
		cloud.position = Vector2(
			origin + rng.randf_range(0.0, map_px),
			origin + rng.randf_range(0.0, map_px)
		)
		# Each cloud moves at a slightly different fraction of the shared wind.
		# Larger/denser clouds drift a bit slower; thin wisps move faster.
		cloud.set_meta("speed_factor", rng.randf_range(0.6, 1.4))
		_cloud_layer.add_child(cloud)


func _process_clouds(delta: float) -> void:
	if _cloud_layer == null:
		return
	var map_px: float = map_width * TILE_WORLD_SIZE
	var origin: float = offset    * TILE_WORLD_SIZE
	for cloud in _cloud_layer.get_children():
		var factor: float = cloud.get_meta("speed_factor")
		cloud.position += wind_velocity * factor * delta
		# Wrap on both axes so clouds never disappear
		if cloud.position.x > origin + map_px + 300.0:
			cloud.position.x = origin - 300.0
		elif cloud.position.x < origin - 300.0:
			cloud.position.x = origin + map_px + 300.0
		if cloud.position.y > origin + map_px + 300.0:
			cloud.position.y = origin - 300.0
		elif cloud.position.y < origin - 300.0:
			cloud.position.y = origin + map_px + 300.0


## Change the wind direction and speed at runtime.
## Call this to trigger a storm, calm, or any weather event.
##   new_velocity — world-space pixels/second, e.g. Vector2(80, 15) for a gale
func set_wind(new_velocity: Vector2) -> void:
	wind_velocity = new_velocity


# ── Day / night cycle ─────────────────────────────────────────────────────────

func _start_day_night_cycle() -> void:
	day_night = DayNightCycle.new()
	day_night.name = "DayNightCycle"
	day_night.setup(planet_type)
	add_child(day_night)

	# Dim cloud shadows at night — less alpha when brightness drops.
	day_night.phase_changed.connect(_on_day_night_phase_changed)


func _on_day_night_phase_changed(phase: String) -> void:
	# Adjust cloud alpha so shadows are less prominent at night.
	if _cloud_layer == null:
		return
	var target_alpha_scale := 1.0
	match phase:
		"night": target_alpha_scale = 0.4
		"dawn":  target_alpha_scale = 0.7
		"dusk":  target_alpha_scale = 0.8
		"day":   target_alpha_scale = 1.0
	for cloud in _cloud_layer.get_children():
		if cloud is _CloudBlob:
			cloud.apply_alpha_scale(target_alpha_scale)


## Build an organic blob polygon: perturbed ellipse with `aspect` width-to-height ratio.
func _make_cloud_polygon(rng: RandomNumberGenerator, base_r: float, aspect: float) -> PackedVector2Array:
	var pts  := PackedVector2Array()
	var steps := 18
	for i in steps:
		var a := (float(i) / steps) * TAU
		var r := base_r * rng.randf_range(0.55, 1.45)
		pts.append(Vector2(cos(a) * r * aspect, sin(a) * r))
	return pts


## Diffuse cloud blob: draws several concentric scaled copies of the outline
## polygon at increasing opacity toward the centre, so edges fade smoothly.
class _CloudBlob extends Node2D:
	# [scale_factor, alpha_weight] — drawn outermost-first so inner layers
	# blend on top and build up density in the middle.
	const _LAYERS := [
		[1.00, 0.10],
		[0.80, 0.20],
		[0.58, 0.30],
		[0.35, 0.25],
	]

	var _tint:        Color               = Color.WHITE
	var _base_alpha:  float               = 0.18
	var _alpha_scale: float               = 1.0
	var _poly:        PackedVector2Array  = PackedVector2Array()

	func init_blob(t: Color, a: float, p: PackedVector2Array) -> void:
		_tint       = t
		_base_alpha = a
		_poly       = p

	func apply_alpha_scale(s: float) -> void:
		_alpha_scale = s
		queue_redraw()

	func _draw() -> void:
		if _poly.is_empty():
			return
		for layer in _LAYERS:
			var sc: float = layer[0]
			var aw: float = layer[1]
			var scaled := PackedVector2Array()
			for pt in _poly:
				scaled.append(pt * sc)
			draw_colored_polygon(
				scaled,
				Color(_tint.r, _tint.g, _tint.b, _base_alpha * _alpha_scale * aw)
			)

# ─────────────────────────────────────────────────────────────────────────────
# PASS 1 — terrain seeds  (is_terrain = true, paint on base TileMapLayer)
# ─────────────────────────────────────────────────────────────────────────────

func _create_terrain_seeds():
	match planet_type:
		Global.PlanetType.ARID:
			_spawn(5,  _create_water_dna())          # rare dried-up basins
			_spawn(40, _create_dirt_dna())
			_spawn(40, _create_rocks_dna())
		Global.PlanetType.DESERT:
			_spawn(3,  _create_water_dna())          # oasis
			_spawn(35, _create_dirt_dna())
			_spawn(10, _create_rocks_dna())
		Global.PlanetType.OCEANIC:
			_spawn(20, _create_water_dna())          # deep ocean patches
			_spawn(8,  _create_dirt_dna())           # small islands
			_spawn(5,  _create_rocks_dna())
		Global.PlanetType.VOLCANIC:
			_spawn(2,  _create_water_dna())          # lava lakes (water slot)
			_spawn(10, _create_dirt_dna())           # cooled lava flows
			_spawn(35, _create_rocks_dna())
		Global.PlanetType.TERRESTRIAL:
			_spawn(5,  _create_water_dna())
			_spawn(30, _create_dirt_dna())
			_spawn(15, _create_rocks_dna())
		Global.PlanetType.FROZEN:
			_spawn(14, _create_water_dna())   # frozen ocean patches / cracks
			_spawn(38, _create_dirt_dna())    # ice and frost patches
			_spawn(22, _create_rocks_dna())   # rock outcrops through ice

func _run_river(river_seed):
	# propagate_river(seed, width, direction, grow, p_variance, p_new_direction, p_new_branch)
	# width: side-branch energy multiplier — 0.2 ≈ 2 tiles wide, 0.5 ≈ 3 tiles wide
	match planet_type:
		Global.PlanetType.ARID:
			# Dry cracked channel — 2 tiles wide
			my_generator.propagate_river(river_seed, 0.20, 2, 0.05, 0.02, 0.05, 0.01)
		Global.PlanetType.DESERT:
			# No river on desert planets
			pass
		Global.PlanetType.OCEANIC:
			# Wide ocean strait — 3 tiles wide
			my_generator.propagate_river(river_seed, 0.50, 2, 0.12, 0.05, 0.10, 0.04)
		Global.PlanetType.VOLCANIC:
			# Lava flow — 2-3 tiles wide
			my_generator.propagate_river(river_seed, 0.30, 2, 0.08, 0.01, 0.06, 0.01)
		Global.PlanetType.TERRESTRIAL:
			# Standard river — 2-3 tiles wide
			my_generator.propagate_river(river_seed, 0.40, 2, 0.10, 0.03, 0.08, 0.02)
		Global.PlanetType.FROZEN:
			# Glacier crack — narrow, slow-turning channel
			my_generator.propagate_river(river_seed, 0.22, 2, 0.05, 0.02, 0.06, 0.01)

# ─────────────────────────────────────────────────────────────────────────────
# PASS 2 — biome detail seeds on tilemap_layer_1  (driven by biome_seeds.json)
#
# Source IDs for TileSet_qfnet:
#   0 = HexaL2.png      — vegetation/flora    — valid coords: (0-3, 0)  only
#   1 = HexaL2Rocky.png — mineral/rocky       — valid coords: (0-3, 0-3)
# ─────────────────────────────────────────────────────────────────────────────

func _create_biome_seeds_layer1():
	_spawn_seeds_from_config("layer1", tile_map_layer_1)

# ─────────────────────────────────────────────────────────────────────────────
# PASS 3 — fine detail on tilemap_layer_2  (driven by biome_seeds.json)
# ─────────────────────────────────────────────────────────────────────────────

func _create_biome_seeds_layer2():
	_spawn_seeds_from_config("layer2", tile_map_layer_2)

func _spawn_seeds_from_config(layer_key: String, tilemap: TileMapLayer) -> void:
	var type_name: String = Global.PlanetType.keys()[planet_type]
	if not biome_config.has(type_name):
		push_error("No biome config for planet type: %s" % type_name)
		return
	var layer_data: Array = biome_config[type_name].get(layer_key, [])
	for entry in layer_data:
		var coords_list: Array = entry.get("coords", [[entry.get("coords_x", 0), entry.get("coords_y", 0)]])
		var count: int
		if entry.has("count_min") and entry.has("count_max"):
			count = randi_range(int(entry.count_min), int(entry.count_max))
		else:
			count = int(entry.count)
		var energy: int = int(entry.get("energy", 20))
		# Pick a random starting coord for the seed origin; the full list is
		# stored in the DNA so every cell placed during propagation also picks randomly.
		var first_pair: Array = coords_list[randi() % coords_list.size()]
		var dna = _create_biome_dna(
			tilemap,
			Vector2i(int(first_pair[0]), int(first_pair[1])),
			int(entry.source_id),
			float(entry.veg), float(entry.min), float(entry.wat),
			float(entry.r),   float(entry.g),   float(entry.b),
			energy,
			coords_list
		)
		_spawn(count, dna)

# ─────────────────────────────────────────────────────────────────────────────
# DNA FACTORIES
# ─────────────────────────────────────────────────────────────────────────────

# Convenience: spawn n copies of the same dna.
# Node.duplicate() does NOT copy Node-typed export vars (tile_map_layer comes
# back null), so we save and restore it manually after each duplicate.
func _spawn(count: int, dna: Object):
	for _i in range(count):
		my_generator.create_specific_seed(dna)
		# duplicate() only copies @export vars; manually carry over non-exported fields
		var dup = dna.duplicate()
		dup.tile_map_layer           = dna.tile_map_layer
		dup.tile_id                  = dna.tile_id
		dup.tile_coords              = dna.tile_coords
		dup.tile_coords_list         = dna.tile_coords_list
		dup.initial_energy           = dna.initial_energy
		dup.max_difference_threshold = dna.max_difference_threshold
		dup.layer                    = dna.layer
		dna = dup

# Base terrain DNA — fingerprints match the base DNA for each planet type so
# delta_energy comparisons are meaningful. tile_id comes from PLANET_TERRAIN.

func _create_water_dna() -> Object:
	var d = dna_proto.instantiate()
	d.vegetable = 0.2;  d.mineral = 0.1;  d.water = 1.0
	d.red = 0.0;        d.green   = 0.0;  d.blue  = 0.9
	d.tile_id    = PLANET_TERRAIN[planet_type]["water"]
	d.is_terrain = true
	return d

func _create_dirt_dna() -> Object:
	var d = dna_proto.instantiate()
	match planet_type:
		Global.PlanetType.ARID, Global.PlanetType.DESERT:
			d.vegetable = 0.05; d.mineral = 0.75; d.water = 0.02
			d.red = 0.80;       d.green   = 0.55; d.blue  = 0.20
		Global.PlanetType.VOLCANIC:
			d.vegetable = 0.00; d.mineral = 0.90; d.water = 0.00
			d.red = 0.30;       d.green   = 0.15; d.blue  = 0.10
		Global.PlanetType.FROZEN:
			d.vegetable = 0.01; d.mineral = 0.30; d.water = 0.55
			d.red = 0.80;       d.green   = 0.88; d.blue  = 0.96
		_:  # OCEANIC, TERRESTRIAL
			d.vegetable = 0.10; d.mineral = 0.70; d.water = 0.05
			d.red = 0.60;       d.green   = 0.40; d.blue  = 0.20
	d.tile_id    = PLANET_TERRAIN[planet_type]["dirt"]
	d.is_terrain = true
	return d

func _create_rocks_dna() -> Object:
	var d = dna_proto.instantiate()
	d.vegetable = 0.2;  d.mineral = 1.0;  d.water = 0.1
	d.red = 0.4;        d.green   = 0.4;  d.blue  = 0.4
	d.tile_id    = PLANET_TERRAIN[planet_type]["rocks"]
	d.is_terrain = true
	return d

# Generic biome tile for layer 1 / layer 2 (is_terrain = false).
# source_id: 0 = HexaL2.png (vegetation, coords row 0 only: (0-3, 0))
#            1 = HexaL2Rocky.png (mineral/rocky, coords (0-3, 0-3))
func _create_biome_dna(tilemap: TileMapLayer, coords: Vector2i, source_id: int,
					   veg: float, min_: float, wat: float,
					   r: float,   g:    float, b:   float,
					   energy: int = 20, coords_list: Array = []) -> Object:
	var d = dna_proto.instantiate()
	d.initial_energy = energy
	d.vegetable = veg;  d.mineral = min_; d.water = wat
	d.red = r;          d.green   = g;    d.blue  = b
	d.tile_map_layer = tilemap
	d.tile_id        = source_id
	d.tile_coords    = coords
	d.tile_coords_list = coords_list
	d.is_terrain     = false
	d.max_difference_threshold = 5
	return d

# Named helpers kept for readability (wrap _create_biome_dna)

func _create_flowers_dna(tilemap: TileMapLayer) -> Object:
	return _create_biome_dna(tilemap, Vector2i(0, 0), 0,
		1.0, 0.1, 0.0,   0.6, 0.8, 0.2)

func _create_mountains_dna() -> Object:
	return _create_biome_dna(tile_map_layer_1, Vector2i(1, 0), 1,
		0.0, 1.0, 0.3,   0.4, 0.4, 0.4)

func _create_flora1_dna(tilemap: TileMapLayer) -> Object:
	return _create_biome_dna(tilemap, Vector2i(2, 0), 0,
		1.0, 0.1, 0.4,   0.3, 0.8, 0.1)

func _create_flora2_dna() -> Object:
	return _create_biome_dna(tile_map_layer_1, Vector2i(3, 0), 0,
		1.0, 0.2, 0.6,   0.4, 0.8, 0.2, 10)

# ── NPC / Navigation ──────────────────────────────────────────────────────────

## Create a NavigationRegion2D that covers the full playable map area.
## This gives NPCs a valid navigation map without requiring tile-by-tile
## obstacle data.  Refine by adding navigation polygons to the TileSet in the
## editor; Godot will merge them automatically with this base region.
func _build_planet_nav_region() -> void:
	# Avoid adding a second region if the crew was already placed (planet revisit)
	if get_node_or_null("PlanetNavRegion"):
		return
	var min_w: float = (offset + 1)            * TILE_WORLD_SIZE
	var max_w: float = (offset + map_width - 1) * TILE_WORLD_SIZE
	var region  := NavigationRegion2D.new()
	region.name  = "PlanetNavRegion"
	var polygon := NavigationPolygon.new()
	polygon.vertices = PackedVector2Array([
		Vector2(min_w, min_w),
		Vector2(max_w, min_w),
		Vector2(max_w, max_w),
		Vector2(min_w, max_w),
	])
	polygon.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_polygon = polygon
	add_child(region)


## Show EVA suits and activate oxygen depletion on the planet surface.
func _equip_surface_gear() -> void:
	var suit: EvaSuit = player_node.player_composition.eva_suit
	suit.oxygen = Global.eva_oxygen
	suit.activate()
	player_node.player_composition.set_suit_mode(true)
	for npc: NPC in crew_npcs:
		npc.composition.set_suit_mode(true)


## Spawn the 6 crew NPCs around the landing position.
## Skipped if crew has already been placed (planet revisit).
func _spawn_crew(land_pos: Vector2) -> void:
	if not crew_npcs.is_empty():
		return
	for i in range(Global.crew.size()):
		var data: Dictionary = Global.crew[i]
		var npc: NPC         = NPC_SCENE.instantiate()
		npc.npc_id   = data.id
		npc.npc_name = data.name
		npc.role     = data.role
		npc.position = land_pos + NPC_LAND_OFFSETS[i]
		add_child(npc)
		crew_npcs.append(npc)
	player_node.set_team_crew(crew_npcs)


# Legacy aliases kept so any external references still compile
func create_water_dna() -> Object:              return _create_water_dna()
func create_dirt_dna() -> Object:               return _create_dirt_dna()
func create_rocks_dna() -> Object:              return _create_rocks_dna()
func create_flowers_dna(t: TileMapLayer):       return _create_flowers_dna(t)
func create_moutains_dna():                     return _create_mountains_dna()
func create_flora1_dna(t: TileMapLayer):        return _create_flora1_dna(t)
func create_flora2_dna():                       return _create_flora2_dna()


## Expanding pulse ring shown on the CanvasLayer when a scanner is activated.
## Expands from the screen centre (player is always centred) and fades out.
class _ScanRing extends Control:
	const LIFETIME:   float = 2.0
	const MAX_RADIUS: float = 240.0   # screen pixels

	var _elapsed: float = 0.0

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_elapsed += delta
		if _elapsed >= LIFETIME:
			queue_free()
		else:
			queue_redraw()

	func _draw() -> void:
		var t:      float = _elapsed / LIFETIME
		var alpha:  float = 1.0 - t
		var radius: float = t * MAX_RADIUS
		var center: Vector2 = get_viewport_rect().size * 0.5
		draw_arc(center, radius, 0.0, TAU, 64,
			Color(0.30, 0.80, 1.0, alpha * 0.85), 2.0)
		# Inner dot marks the scan origin
		draw_circle(center, 4.0, Color(0.30, 0.80, 1.0, alpha * 0.50))
