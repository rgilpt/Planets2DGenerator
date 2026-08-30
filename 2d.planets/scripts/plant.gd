class_name Plant
extends Node2D

## A single sown plant. Spawned on fertile ground (via a "seed" item), it
## grows through stages over time, can wither if the tile can't sustain it,
## and can be harvested by the player once mature.
##
## Species (growth time, harvest yield, nutrition, and — for a few — a
## poison gamble) are data-driven from data/plant_types.json, keyed by
## `plant_type`. Set plant_type BEFORE add_child(), same as other exported
## fields on this scene (see world.gd's _plant_seed() / spacecraft_base.gd's
## _on_item_placed_on_world() for the calling convention). Unrecognised or
## unset types fall back to the hardcoded defaults below so existing callers
## keep working unchanged.
##
## Terrain fertility comes from the base TileMapLayer's `terrain` id — the
## atlas layout groups tiles into 4-wide rows (see world.gd's BIOME
## DEFINITIONS comment): row 1 (terrain 4-7, green) and row 2 (terrain 8-11,
## light green/yellow) are vegetated ground; everything else (bare rock,
## sand, water) can't support a crop.

signal harvested(plant: Node2D)
signal withered(plant: Node2D)
signal poisoned(plant: Node2D)

## terrain id → base fertility (0-1). Rows 1 & 2 of the biome atlas.
const TERRAIN_FERTILITY := {
	4: 0.75, 5: 0.85, 6: 0.95, 7: 1.00,   # yellow-green → deep green
	8: 0.55, 9: 0.50, 10: 0.70, 11: 0.45, # light yellow / pale / light green / yellow
}

const PLANT_TYPES_PATH := "res://data/plant_types.json"

## Cached across all Plant instances — the JSON is read once per game session.
static var _plant_defs: Dictionary = {}
static var _plant_defs_loaded: bool = false

## Which species to grow — looked up in data/plant_types.json. Empty/unknown
## values keep the hardcoded fallback defaults below.
@export var plant_type: String = ""

## life_time is computed each frame as Global.play_time_seconds - _planted_at
## rather than accumulated locally — play_time_seconds is a continuous clock
## that keeps ticking regardless of which scene is loaded (see player.gd's
## _process), so growth naturally "catches up" after the node is destroyed
## and recreated (every spacecraft_base reload, e.g. a trip to the surface —
## see restore_state() and Global.hydroponics_plants) instead of resetting
## to zero. A negative value here means "not yet initialized"; _ready() sets
## it to the current play_time_seconds unless restore_state() already ran.
var _planted_at: float = -1.0
var _restore_dead: bool = false
var _restore_stage: int = 0

var life_time := 0.0
var life_stages := [3.0, 20.0, 30.0]
@onready var sprite_2d: Sprite2D = $Sprite2D

var dead_time := 0.0
var dead_stage := 5.0
var previous_stage := 0
var current_stage := 0

## Recomputed at each growth-stage transition from local planting density
## (see _crowding_survival()) — overcrowding a field lowers every plant's
## odds of surviving into the next stage, not just the newest one.
var survival_probability := 1.0

## Minimum spacing between two plants — a second seed sown closer than this
## to an existing one is rejected outright rather than silently overlapping
## it (which looked, from the outside, like planting just didn't work).
const MIN_SPACING := 5.0

## Radius within which neighbouring plants count as "crowding" for the
## survival-probability penalty. Deliberately much larger than MIN_SPACING —
## you can pack a field fairly densely, but a dense field is a riskier field.
const CROWDING_RADIUS := 24.0
const CROWDING_PENALTY_PER_NEIGHBOR := 0.08
const CROWDING_MIN_SURVIVAL := 0.15

## Ongoing per-second wither chance from an active hydroponics bay hull
## breach, at full (1.0) room damage. Applies every frame regardless of
## growth stage — unlike the stage-transition survival roll, this is what
## puts an already-mature plant (ready_harvest) at risk too, since it stops
## rolling survival checks once fully grown.
const BREACH_WITHER_CHANCE_PER_SECOND := 0.05

var is_dead := false
var ready_harvest := false

## Reward item id (from items.json) granted on successful harvest.
## Overridden by plant_type's "harvest" entry when recognised.
@export var harvest_item_id: String = "food_rations"
@export var harvest_quantity: int = 2

## Optional explicit world reference. Falls back to the current scene.
@export var world: Node2D

var _def: Dictionary = {}   # this instance's resolved plant_types.json entry
var _display_name: String = "PLANT"

var _tile_map: TileMapLayer = null
var _label: Label = null
var _label_canvas: CanvasLayer = null
var _tooltip_world_anchor: Vector2 = Vector2(0.0, -20.0)


## The sprite is a 32×32 image (see plant.tscn) — sized to sit naturally on
## a planet-surface 32px tile at scale 1.0. The hydroponics bay's soil grid
## is a completely different, much smaller scale (see hydroponics_soil.gd),
## so a full-size sprite there looks enormous. Scaled relative to a "normal"
## 32px reference tile, capped so it never scales up on an even smaller grid.
const SPRITE_SOURCE_PX := 32.0
const HYDROPONICS_SCALE_FACTOR := 1.5   # a bit larger than one soil tile

func _ready() -> void:
	add_to_group("Interactable")
	add_to_group("Plant")
	_load_plant_def()
	_tile_map = _find_tile_map()

	var is_restoring := _planted_at >= 0.0
	if not is_restoring:
		_planted_at = Global.play_time_seconds
		if _tile_map is HydroponicsSoil:
			_register_in_global()

	_apply_scale()
	_build_interact_area()
	_build_label()

	if _restore_dead:
		current_stage = _restore_stage
		previous_stage = _restore_stage
		_wither()


## Called by spacecraft_base.gd BEFORE add_child() to recreate a plant that
## survived a HydroponicsSoil reload (see Global.hydroponics_plants). Growth
## picks up automatically — life_time is computed from the restored
## planted_at against the current play_time_seconds, so time spent away is
## credited in full the moment this node processes its first frame.
func restore_state(entry: Dictionary) -> void:
	plant_type   = entry.get("plant_type", "")
	_planted_at  = float(entry.get("planted_at", Global.play_time_seconds))
	_restore_dead  = bool(entry.get("is_dead", false))
	_restore_stage = int(entry.get("stage", 0))


func _current_cell() -> Vector2i:
	if _tile_map != null:
		return _tile_map.local_to_map(position)
	return Vector2i.ZERO


## Adds this newly-planted hydroponics plant to Global.hydroponics_plants.
func _register_in_global() -> void:
	var cell := _current_cell()
	Global.hydroponics_plants.append({
		"cell_x": cell.x, "cell_y": cell.y,
		"plant_type": plant_type, "planted_at": _planted_at,
		"is_dead": false, "stage": current_stage,
	})


## Updates this plant's existing Global.hydroponics_plants entry — call
## whenever is_dead/current_stage changes so a later restore reflects it.
func _sync_to_global() -> void:
	var cell := _current_cell()
	for entry: Dictionary in Global.hydroponics_plants:
		if int(entry.get("cell_x", -9999)) == cell.x and int(entry.get("cell_y", -9999)) == cell.y:
			entry["is_dead"] = is_dead
			entry["stage"] = current_stage
			entry["plant_type"] = plant_type
			return


## Removes this plant's Global.hydroponics_plants entry — call before
## queue_free() on harvest or final decay, so it isn't incorrectly recreated
## next time the room reloads.
func _remove_from_global() -> void:
	var cell := _current_cell()
	for i in range(Global.hydroponics_plants.size()):
		var entry: Dictionary = Global.hydroponics_plants[i]
		if int(entry.get("cell_x", -9999)) == cell.x and int(entry.get("cell_y", -9999)) == cell.y:
			Global.hydroponics_plants.remove_at(i)
			return


func _apply_scale() -> void:
	if not (_tile_map is HydroponicsSoil):
		return
	var soil := _tile_map as HydroponicsSoil
	var tile_px: float = minf(soil.tile_width, soil.tile_height)
	var s: float = clampf((tile_px * HYDROPONICS_SCALE_FACTOR) / SPRITE_SOURCE_PX, 0.1, 1.0)
	sprite_2d.scale = Vector2(s, s)
	_tooltip_world_anchor *= s   # keep the label attached close to the smaller sprite


## Reads data/plant_types.json once (shared across every Plant instance, and
## any other script that needs species data — see get_def()).
static func _ensure_plant_defs_loaded() -> void:
	if _plant_defs_loaded:
		return
	_plant_defs_loaded = true
	var file := FileAccess.open(PLANT_TYPES_PATH, FileAccess.READ)
	if file != null:
		var json := JSON.new()
		if json.parse(file.get_as_text()) == OK:
			for entry: Dictionary in json.data.get("plants", []):
				_plant_defs[entry.get("id", "")] = entry
		file.close()


## Raw plant_types.json entry for a species id ({} if unrecognised). For
## code outside Plant that needs species data without spawning one — e.g.
## a Cooking Station reading nutrition values to price a recipe.
static func get_def(id: String) -> Dictionary:
	_ensure_plant_defs_loaded()
	return _plant_defs.get(id, {})


## Applies this instance's growth/harvest stats if plant_type matches an entry.
func _load_plant_def() -> void:
	_ensure_plant_defs_loaded()

	if plant_type.is_empty() or not _plant_defs.has(plant_type):
		_display_name = harvest_item_id.replace("_", " ").capitalize() \
			if not harvest_item_id.is_empty() else "PLANT"
		return

	_def = _plant_defs[plant_type]
	_display_name = _def.get("name", plant_type)

	var stages: Array = _def.get("growth_stages", [])
	if stages.size() == 3:
		life_stages = stages.duplicate()

	var harvest: Dictionary = _def.get("harvest", {})
	harvest_item_id = harvest.get("item_id", harvest_item_id)
	var qty_min: int = int(harvest.get("quantity_min", harvest_quantity))
	var qty_max: int = int(harvest.get("quantity_max", harvest_quantity))
	harvest_quantity = randi_range(qty_min, maxi(qty_min, qty_max))

	_apply_sprite()


## Loads the species' own sprite sheet (data/plant_types.json "sprite.file")
## if it names one other than the scene's default plant1.png. Expects the
## same 4×2 (32px, growth stages 0-3 / withered 4-7) layout as plant.tscn's
## Sprite2D — see hframes/vframes there. Falls back to whatever texture is
## already on the sprite (plant1.png, from the scene) if the field is
## missing, empty, or fails to load, so a bad/placeholder entry never
## results in a blank plant.
func _apply_sprite() -> void:
	var sprite_file: String = _def.get("sprite", {}).get("file", "")
	if sprite_file.is_empty() or sprite_file == "plant1.png":
		return
	var tex := load("res://assets/" + sprite_file) as Texture2D
	if tex == null:
		push_warning("Plant: could not load sprite '%s' for '%s' — using the default." \
			% [sprite_file, plant_type])
		return
	sprite_2d.texture = tex


## Picks a random common, already-discovered species — used by planting code
## when a seed item doesn't specify a "plant_type" (e.g. a generic seeds
## container holding an unspecified mix). Rare/undiscovered species (like
## nightshade_berry) are never picked this way; they need an explicit
## plant_type once discovery seeds exist for them.
static func random_starter_type() -> String:
	_ensure_plant_defs_loaded()

	var starters: Array = []
	for id in _plant_defs:
		if _plant_defs[id].get("discovered_by_default", false):
			starters.append(id)
	return starters[randi() % starters.size()] if not starters.is_empty() else "corn"


## True if a live (not dead/withered) Plant already sits within MIN_SPACING
## of world_pos. Planting code should call this before sowing a new seed —
## without it, a second seed planted right on top of an existing one just
## overlaps it invisibly, which looks identical to "planting did nothing".
static func too_close_to_existing(world_pos: Vector2, tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group("Plant"):
		var p := node as Plant
		if p == null or p.is_dead:
			continue
		if p.global_position.distance_to(world_pos) < MIN_SPACING:
			return true
	return false


## Counts live neighbours within CROWDING_RADIUS and converts that into a
## survival multiplier — more crowding, worse odds, for every plant in the
## crowd, not just the newest arrival.
func _crowding_survival() -> float:
	var neighbors := 0
	for node in get_tree().get_nodes_in_group("Plant"):
		var p := node as Plant
		if p == null or p == self or p.is_dead:
			continue
		if global_position.distance_to(p.global_position) <= CROWDING_RADIUS:
			neighbors += 1
	return clampf(1.0 - neighbors * CROWDING_PENALTY_PER_NEIGHBOR, CROWDING_MIN_SURVIVAL, 1.0)


func _physics_process(_delta: float) -> void:
	# Keep the screen-space tooltip positioned above the plant every frame.
	if _label_canvas == null or _label == null or not _label.visible:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var screen_pos: Vector2 = vp.get_canvas_transform() * to_global(_tooltip_world_anchor)
	_label_canvas.offset = screen_pos


func _find_tile_map() -> TileMapLayer:
	# Indoors (hydroponics bay) takes priority when present — it's a
	# dedicated, purpose-built layer rather than the planet's terrain grid.
	var hydro := get_tree().get_first_node_in_group("HydroponicsSoil")
	if hydro is TileMapLayer:
		return hydro
	var root: Node = (world as Node) if world != null else get_tree().get_current_scene()
	if root == null:
		return null
	var direct := root.get_node_or_null("TileMapLayer")
	if direct is TileMapLayer:
		return direct
	var nested := root.get_node_or_null("TileMap/TileMapLayer")
	if nested is TileMapLayer:
		return nested
	return null


func _process(delta: float) -> void:
	# Growth, decay and hazard timing all run on game time, not wall time —
	# time-warp (Global.time_scale, see spacecraft_base.gd's hydroponics
	# production/room-oxygen/repair ticks for the same pattern) speeds up
	# or slows down everything below accordingly.
	var game_delta: float = delta * Global.time_scale

	if _tile_map == null:
		_tile_map = _find_tile_map()
		if _tile_map == null:
			check_dead(game_delta)
			return

	if is_dead:
		check_dead(game_delta)
		return

	if _tile_map is HydroponicsSoil:
		_tick_breach_hazard(game_delta)
		if is_dead:
			return

	var tile_coordinate := _tile_map.local_to_map(position)
	var fertility := _fertility_for_hydroponics(tile_coordinate) \
		if _tile_map is HydroponicsSoil \
		else _fertility_for_terrain(_tile_map.get_cell_tile_data(tile_coordinate))
	if fertility <= 0.0:
		check_dead(game_delta)
		return

	# Species fussiness (data/plant_types.json "fertility_sensitivity"):
	# >1.0 makes an otherwise-fertile tile feel worse, <1.0 more forgiving.
	var sensitivity: float = _def.get("fertility_sensitivity", 1.0)
	if sensitivity > 0.0:
		fertility = clampf(fertility / sensitivity, 0.0, 1.0)

	# Computed from the planted_at anchor, not accumulated — see the
	# _planted_at doc comment. Mathematically identical to accumulating
	# game_delta every frame for a plant that's been alive continuously
	# (play_time_seconds itself accumulates delta*time_scale the same way),
	# but also correct after this node was destroyed and recreated.
	life_time = Global.play_time_seconds - _planted_at

	if life_time > life_stages[2]:
		sprite_2d.frame = 3
		current_stage = 3
		ready_harvest = true
	elif life_time > life_stages[1]:
		sprite_2d.frame = 2
		current_stage = 2
	elif life_time > life_stages[0]:
		sprite_2d.frame = 1
		current_stage = 1
	else:
		sprite_2d.frame = 0
		current_stage = 0

	if previous_stage != current_stage:
		survival_probability = _crowding_survival()
		var dice := randf()
		var effective_probability := (fertility * 0.5) + (survival_probability * 0.5)
		if dice > effective_probability:
			_wither()
		previous_stage = current_stage

	_process_label()


## Blends per-tile terrain fertility with the planet-wide fertility stat.
## Returns 0.0 when the tile can't support a plant at all (rock/sand/water).
func _fertility_for_terrain(tile: Variant) -> float:
	if tile == null:
		return 0.0
	var terrain: int = tile.terrain
	if not TERRAIN_FERTILITY.has(terrain):
		return 0.0
	var terrain_fertility: float = TERRAIN_FERTILITY[terrain]
	var planet_fertility: float = float(Global.current_planet_stats.get("fertility", 50)) / 100.0
	return clampf((terrain_fertility * 0.7) + (planet_fertility * 0.3), 0.0, 1.0)


## Hydroponics bay fertility: requires tilled soil, drops sharply without
## the water system running (ties the crop to open_water_control.gd), and is
## further cut by any active hull breach in the room (Global.room_damage) —
## a hole means vacuum/cold exposure, not just a leaky water system.
func _fertility_for_hydroponics(cell: Vector2i) -> float:
	var soil := _tile_map as HydroponicsSoil
	if soil.get_cell_atlas_coords(cell) != HydroponicsSoil.TILE_TILLED:
		return 0.0
	var base: float = 1.0 if (Global.water_active and Global.hydroponics_active) else 0.3
	var damage: float = Global.room_damage.get("hydroponics_bay", 0.0)
	return clampf(base * (1.0 - damage), 0.0, 1.0)


## Continuous hazard from an open hull breach, independent of growth-stage
## timing — see BREACH_WITHER_CHANCE_PER_SECOND.
func _tick_breach_hazard(delta: float) -> void:
	var damage: float = Global.room_damage.get("hydroponics_bay", 0.0)
	if damage <= 0.0:
		return
	if randf() < BREACH_WITHER_CHANCE_PER_SECOND * damage * delta:
		_wither()


func _wither() -> void:
	is_dead = true
	ready_harvest = false
	sprite_2d.frame = current_stage + 4
	if _label != null:
		_label.text = "%s WITHERED  [E]" % _display_name.to_upper()
		_label.add_theme_color_override("font_color", Color(1.00, 0.40, 0.30, 0.9))
	if _tile_map is HydroponicsSoil:
		_sync_to_global()
	withered.emit(self)


func check_dead(delta: float) -> void:
	dead_time += delta
	if dead_time > dead_stage:
		if _tile_map is HydroponicsSoil:
			_remove_from_global()
		queue_free()


# ── Interaction ───────────────────────────────────────────────────────────────

## Base interact radius, tuned for a full-size (32px-tile) surface plant.
## Scaled down by the same factor as the sprite for hydroponics-grown plants
## (see _apply_scale()) — at full size this radius would blanket most of a
## small tilled field, so the player's E-press always hit the first plant
## that grew there (which does nothing until it's ready to harvest) instead
## of ever reaching hand-item use for planting a second seed nearby.
const INTERACT_RADIUS := 14.0

func _build_interact_area() -> void:
	var area := Area2D.new()
	area.name = "InteractArea"
	area.add_to_group("Interactable")
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = INTERACT_RADIUS * sprite_2d.scale.x
	shape.shape = circle
	area.add_child(shape)
	area.mouse_entered.connect(func() -> void:
		if _label != null:
			_label.visible = true)
	area.mouse_exited.connect(func() -> void:
		if _label != null:
			_label.visible = false)
	add_child(area)


func _build_label() -> void:
	_label_canvas = CanvasLayer.new()
	_label_canvas.layer = 10
	_label_canvas.follow_viewport_enabled = false
	add_child(_label_canvas)

	_label = Label.new()
	_label.text = "%s — growing…" % _display_name.to_upper()
	_label.add_theme_font_size_override("font_size", Global.fs(9))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size = Vector2(90.0, 0.0)
	_label.position = Vector2(-45.0, -34.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(0.60, 0.95, 0.55, 0.9))
	_label.visible = false
	_label_canvas.add_child(_label)


func _process_label() -> void:
	if _label == null:
		return
	if is_dead:
		return  # withered text set once in _wither()
	var name_upper := _display_name.to_upper()
	_label.text = "%s — READY  [E]" % name_upper if ready_harvest else "%s — growing…" % name_upper


## Called by the player interaction system when [E] is pressed nearby.
func on_player_interact(player: CharacterBody2D) -> void:
	if is_dead:
		if _tile_map is HydroponicsSoil:
			_remove_from_global()
		queue_free()
		return
	if not ready_harvest:
		return
	_harvest(player)


func _harvest(player: CharacterBody2D) -> void:
	var inv: InventoryComponent = player.get_node_or_null("InventoryComponent") as InventoryComponent
	if inv != null:
		var db: Variant = Global.get_item(harvest_item_id)
		if db != null:
			var item: Dictionary = (db as Dictionary).duplicate()
			item["quantity"] = harvest_quantity
			inv.add_item(item)
	if player.skills != null:
		player.skills.add_xp(SkillComponent.BIOLOGY, 2.0)
		player.skills.add_xp(SkillComponent.STRENGTH, 2.0)
	_maybe_poison(player)
	if _tile_map is HydroponicsSoil:
		_remove_from_global()
	harvested.emit(self)
	queue_free()


## Dangerous species (data/plant_types.json "effects.dangerous") roll a
## poison chance on harvest — a gamble, not a guarantee. Still yields the
## crop either way; discovering it's dangerous is part of the discovery.
func _maybe_poison(player: CharacterBody2D) -> void:
	var effects: Dictionary = _def.get("effects", {})
	if not effects.get("dangerous", false):
		return
	if randf() >= float(effects.get("poison_chance", 0.0)):
		return
	var vitals: VitalsComponent = player.get("vitals")
	if vitals != null:
		vitals.take_damage(float(effects.get("poison_damage", 0.0)))
	print("[Plant] %s was poisonous!" % _display_name)
	poisoned.emit(self)
