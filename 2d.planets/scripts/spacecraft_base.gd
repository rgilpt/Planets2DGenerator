class_name SpacecraftBase
extends Node2D

## Base spacecraft with thrust-based movement and thruster particles.
## Loads interactable machines from res://data/interactables.json and instantiates Machine scenes.


## Parsed interactable data stored in memory.
## Each entry: {name, action, file, x_pos, y_pos, width, height, spacecraft_x_pos, spacecraft_y_pos}
var interactable_machines: Array = []

## Path to the interactables data file.
const INTERACTABLES_PATH := "res://data/interactables.json"

## Path to the Machine scene template.
const MACHINE_SCENE_PATH := "res://scenes/machine.tscn"

## The atlas texture shared by all machines (set after loading).
var atlas_texture: Texture2D

# Load the main image
var full_texture = load("res://assets/interactables.png")

## Array of instantiated Machine nodes placed on the spacecraft.
var machine_instances: Array = []
const MACHINE     = preload("uid://d7lam3n8p5q1")
const NPC_SCENE   = preload("res://scenes/npc.tscn")
const EatPanel    = preload("res://scripts/eat_panel.gd")

## Spawn positions for each crew member inside the ship (world-space, origin = ship centre).
const NPC_SHIP_POSITIONS: Array[Vector2] = [
	Vector2(-40.0, -15.0),  # lab area port
	Vector2(-40.0,  15.0),  # lab area starboard
	Vector2(  0.0, -20.0),  # science bay port
	Vector2(  0.0,  20.0),  # science bay starboard
	Vector2( 60.0, -15.0),  # nav/control port
	Vector2( 60.0,  15.0),  # nav/control starboard
]

## Walkable bounds of the ship interior used to bake the NavigationRegion2D.
## Adjust if the spacecraft sprite is larger or smaller.
const SHIP_NAV_MIN := Vector2(-130.0, -50.0)
const SHIP_NAV_MAX := Vector2( 160.0,  50.0)

var crew_npcs: Array[NPC] = []
@onready var machines:    Node2D             = $Machines
@onready var nav_region: NavigationRegion2D = $Navigation/NavigationRegion2D
@onready var _space_bg: Node2D = $BackgroundLayer/SpaceBackground
@onready var solar_navigator: CanvasLayer = $SolarNavigator
@onready var solar_system_viewer: Control = $SolarNavigator/Solar_system_viewer
@onready var control_room_layer: CanvasLayer = $ControlRoomLayer
@onready var control_room_panel: Control = $ControlRoomLayer/ControlRoomPanel
@onready var interstellar_navigator: CanvasLayer = $InterstellarNavigator
@onready var shuttle_manifest_layer: CanvasLayer = $ShuttleManifestLayer
@onready var shuttle_manifest_panel: Control = $ShuttleManifestLayer/ShuttleManifestPanel


var current_planet: int = -1
var current_planet_information: Dictionary = {}

var _storage_layer: CanvasLayer
var _storage_panel: ShipStoragePanel

var _briefing_layer: CanvasLayer
var _briefing_panel: MissionBriefingPanel

var _sleep_layer: CanvasLayer
var _sleep_panel: SleepPanel

var _eat_layer: CanvasLayer
var _eat_panel: EatPanel
var _eat_machine: Machine = null   # eating chair currently occupied by the player
var _sleep_machine: Machine = null # bed currently occupied by the player

var _warp_layer:   CanvasLayer
var _warp_lbl:     Label
var _warp_rate_lbl: Label

# ── Transit state ──────────────────────────────────────────────────────────────
var _in_transit:          bool    = false
var _transit_to_index:    int     = -1
var _transit_to_name:     String  = ""
var _transit_elapsed:     float   = 0.0
var _transit_duration:    float   = 0.0
var _transit_seconds_per_au: float = 60.0

# Planet-swap animation
var _transit_dest_texture:      Texture2D = null
var _transit_dest_planet_type:  int       = 0
var _transit_swapped:           bool      = false

var _transit_layer:    CanvasLayer = null
var _transit_dest_lbl: Label       = null
var _transit_eta_lbl:  Label       = null
var _transit_fill:     ColorRect   = null

var _tech_layer: CanvasLayer
var _tech_panel: TechTreePanel

## Seconds at 1× time scale to produce one food ration from hydroponics.
## Modified by the best cooking skill on board. Loaded from balance.json.
var HYDROPONICS_BASE_INTERVAL: float = 120.0
var _hydroponics_timer: float = 0.0

var _disaster_manager: DisasterManager = null

func _ready() -> void:
	_load_interactables()
	_create_machines()
	_refresh_current_planet()
	_space_bg.queue_redraw()
	_create_storage_ui()
	_create_briefing_ui()
	_create_sleep_ui()
	_create_eat_ui()
	_spawn_crew()
	call_deferred("_restore_player_vitals")
	_build_time_warp_hud()
	_create_tech_tree_ui()
	_start_disaster_manager()
	HYDROPONICS_BASE_INTERVAL    = Global.bget("hydroponics", "base_interval", HYDROPONICS_BASE_INTERVAL)
	_transit_seconds_per_au      = Global.bget("travel", "seconds_per_au",    _transit_seconds_per_au)
	solar_system_viewer.travel_requested.connect(_on_travel_requested)


func _start_disaster_manager() -> void:
	var players := get_tree().get_nodes_in_group("Player")
	var player  := players[0] if not players.is_empty() else null
	_disaster_manager = DisasterManager.new()
	_disaster_manager.setup_ship(self, player)
	add_child(_disaster_manager)
	_disaster_manager.camera_shake.connect(_on_disaster_camera_shake)


func _on_disaster_camera_shake(strength: float, duration: float) -> void:
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	var cam: Camera2D = players[0].get_node_or_null("Camera2D")
	if cam == null:
		return
	var tween  := create_tween()
	var origin := cam.offset
	var elapsed := 0.0
	var step    := 0.05
	while elapsed < minf(duration, 2.0):
		var s := strength * (1.0 - elapsed / duration) * 5.0
		tween.tween_property(cam, "offset",
			origin + Vector2(randf_range(-s, s), randf_range(-s, s)), step)
		elapsed += step
	tween.tween_property(cam, "offset", origin, step)


func _process(delta: float) -> void:
	_tick_hydroponics(delta)
	_tick_suit_o2_refill(delta)
	if _in_transit:
		_transit_elapsed = minf(_transit_elapsed + delta * Global.time_scale, _transit_duration)
		_update_transit_animation()
		_update_transit_hud()
		if _transit_elapsed >= _transit_duration:
			_complete_transit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_PERIOD:
			_change_warp(1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_COMMA:
			_change_warp(-1)
			get_viewport().set_input_as_handled()

func _create_storage_ui() -> void:
	_storage_layer = CanvasLayer.new()
	_storage_layer.visible = false
	add_child(_storage_layer)
	_storage_panel = ShipStoragePanel.new()
	_storage_layer.add_child(_storage_panel)
	_storage_panel.close_requested.connect(_on_storage_close)

func _refresh_current_planet() -> void:
	var generator = solar_system_viewer.solar_system_generator
	current_planet = generator.current_spaceship_planet_index
	current_planet_information = generator.planet_stats_list[current_planet]
	if current_planet >= 0 and current_planet < generator.planet_nodes.size():
		var pnode = generator.planet_nodes[current_planet]
		Global.planet_type = pnode.planet_type_enum
		if _space_bg != null:
			_space_bg.planet_texture = pnode.final_texture

func _physics_process(delta: float) -> void:
	pass


## Load and parse the interactables JSON file, storing data in memory.
func _load_interactables() -> void:
	var file := FileAccess.open(INTERACTABLES_PATH, FileAccess.READ)
	if file == null:
		var error := FileAccess.get_open_error()
		push_error("Failed to open %s: error %d" % [INTERACTABLES_PATH, error])
		return

	var text = file.get_as_text()
	file.close()

	var json_result = JSON.parse_string(text)
	if json_result == null:
		push_error("Failed to parse interactables JSON: ")
		return

	if not typeof(json_result) == TYPE_ARRAY:
		push_error("Interactables JSON root is not an array")
		return

	for entry: Variant in json_result:
		if typeof(entry) != TYPE_DICTIONARY:
			push_error("Invalid interactable entry: expected dictionary, got %s" % entry)
			continue

		interactable_machines.append(entry)

	print("Loaded %d interactable machine(s)." % interactable_machines.size())

func _create_machines():
	if interactable_machines.size() == 0:
		return
	# Create a new AtlasTexture resource
	

	for m in interactable_machines:
		var new_machine = MACHINE.instantiate()
		var sub_texture = AtlasTexture.new()
		sub_texture.atlas = full_texture
		
		# Define the part of the image to show (x, y, width, height)
		sub_texture.region = Rect2(m.x_pos, m.y_pos, m.width, m.height)
		
		
		
		machines.add_child(new_machine)
		machine_instances.append(new_machine)
		new_machine.x_pos = m.x_pos
		new_machine.y_pos = m.y_pos
		new_machine.width = m.width
		new_machine.height = m.height
		new_machine.setup_sprite(sub_texture)
		new_machine.action          = m.action
		new_machine.machine_type    = m.get("type", "")
		new_machine.machine_subtype = m.get("subtype", "")
		new_machine.machine_name    = m.name
		new_machine.actor_limit     = m.get("actor_limit", 1)
		#new_machine.setup_area()
		new_machine.set_area(m.area_width, m.area_height, m.area_x, m.area_y)
		new_machine.position = Vector2(m.spacecraft_x_pos, m.spacecraft_y_pos)
		
		
		
func open_interstellar_nav() -> void:
	interstellar_navigator.visible = true

func _on_interstellar_viewer_close() -> void:
	interstellar_navigator.visible = false

func show_solar_navigation():
	var generator = solar_system_viewer.solar_system_generator
	if generator.last_generated_seed != Global.system_seed:
		seed(Global.system_seed)
		generator.generate_solar_system()
	solar_navigator.visible = true

func _on_solar_viewer_close():
	solar_navigator.visible = false
	_refresh_current_planet()
	_space_bg.queue_redraw()


# ── Transit ────────────────────────────────────────────────────────────────────

func _on_travel_requested(from_au: float, to_au: float, to_index: int, to_name: String) -> void:
	_transit_to_index = to_index
	_transit_to_name  = to_name
	_transit_elapsed  = 0.0
	_transit_duration = abs(to_au - from_au) * _transit_seconds_per_au
	_transit_swapped  = false

	# Cache destination planet visuals for the mid-transit swap.
	var gen = solar_system_viewer.solar_system_generator
	var dest = gen.planet_nodes[to_index]
	_transit_dest_texture     = dest.final_texture
	_transit_dest_planet_type = int(dest.planet_type_enum)

	_in_transit = true
	_build_transit_hud()


func _update_transit_animation() -> void:
	var pct := _transit_elapsed / maxf(_transit_duration, 0.001)

	# At the halfway point swap the planet visuals once.
	if pct >= 0.5 and not _transit_swapped:
		_transit_swapped       = true
		Global.planet_type     = _transit_dest_planet_type
		_space_bg.planet_texture = _transit_dest_texture

	# First half: shrink 1→0.  Second half: grow 0→1.
	var scale: float = (1.0 - pct * 2.0) if pct < 0.5 else ((pct - 0.5) * 2.0)
	_space_bg.planet_scale = scale
	_space_bg.queue_redraw()


func _complete_transit() -> void:
	_in_transit = false
	_space_bg.planet_scale = 1.0
	var generator = solar_system_viewer.solar_system_generator
	generator.arrive_at(_transit_to_index)
	_refresh_current_planet()
	_space_bg.queue_redraw()
	if _transit_layer != null:
		_transit_layer.visible = false


func _build_transit_hud() -> void:
	if _transit_layer == null:
		_transit_layer = CanvasLayer.new()
		_transit_layer.layer = 9
		add_child(_transit_layer)

		var panel := PanelContainer.new()
		panel.anchor_left   = 0.0
		panel.anchor_right  = 1.0
		panel.anchor_top    = 0.0
		panel.anchor_bottom = 0.0
		panel.offset_top    = 0.0
		panel.offset_bottom = 44.0
		panel.mouse_filter  = Control.MOUSE_FILTER_IGNORE
		var sty := StyleBoxFlat.new()
		sty.bg_color = Color(0.02, 0.04, 0.10, 0.88)
		sty.border_color = Color(0.20, 0.55, 1.00, 0.60)
		sty.set_border_width_all(0)
		sty.border_width_bottom = 1
		panel.add_theme_stylebox_override("panel", sty)
		_transit_layer.add_child(panel)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 14)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		panel.add_child(hbox)

		var title := Label.new()
		title.text = "▶  IN TRANSIT"
		title.add_theme_font_size_override("font_size", 10)
		title.add_theme_color_override("font_color", Color(0.30, 0.75, 1.00))
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(title)

		_transit_dest_lbl = Label.new()
		_transit_dest_lbl.add_theme_font_size_override("font_size", 10)
		_transit_dest_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.95))
		_transit_dest_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(_transit_dest_lbl)

		# Progress bar background
		var bar_bg := Panel.new()
		bar_bg.custom_minimum_size = Vector2(160, 8)
		bar_bg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var bg_sty := StyleBoxFlat.new()
		bg_sty.bg_color = Color(0.08, 0.12, 0.20)
		bg_sty.set_corner_radius_all(3)
		bar_bg.add_theme_stylebox_override("panel", bg_sty)
		hbox.add_child(bar_bg)

		_transit_fill = ColorRect.new()
		_transit_fill.color = Color(0.20, 0.60, 1.00)
		_transit_fill.anchor_left   = 0.0
		_transit_fill.anchor_top    = 0.0
		_transit_fill.anchor_bottom = 1.0
		_transit_fill.anchor_right  = 0.0
		bar_bg.add_child(_transit_fill)

		_transit_eta_lbl = Label.new()
		_transit_eta_lbl.add_theme_font_size_override("font_size", 9)
		_transit_eta_lbl.add_theme_color_override("font_color", Color(0.55, 0.65, 0.75))
		_transit_eta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(_transit_eta_lbl)

	_transit_dest_lbl.text = "→  " + _transit_to_name
	_transit_layer.visible = true
	_update_transit_hud()


func _update_transit_hud() -> void:
	if _transit_layer == null or not _transit_layer.visible:
		return
	var pct = _transit_elapsed / max(_transit_duration, 0.001)
	if _transit_fill != null:
		_transit_fill.anchor_right = pct
	if _transit_eta_lbl != null:
		var real_remaining := (_transit_duration - _transit_elapsed) \
				/ maxf(Global.time_scale, 1.0)
		var mins := int(real_remaining) / 60
		var secs := int(real_remaining) % 60
		_transit_eta_lbl.text = "ETA  %dm %02ds" % [mins, secs]

func show_planet_information() -> void:
	_refresh_current_planet()
	print("[SpacecraftBase] show_planet_information → index=%d  type=%s" % [
		current_planet,
		current_planet_information.get("planet_type_name", "?")
	])
	control_room_panel.populate_stats(current_planet_information)
	control_room_layer.visible = true

func _on_control_room_close() -> void:
	control_room_layer.visible = false

func enter_shuttle() -> void:
	if _in_transit:
		return
	var type_name: String = current_planet_information.get("planet_type_name", "")
	var can_land: bool = type_name != "GAS GIANT"
	shuttle_manifest_panel.populate(can_land)
	shuttle_manifest_layer.visible = true

func _on_manifest_close() -> void:
	shuttle_manifest_layer.visible = false

func _on_manifest_board() -> void:
	shuttle_manifest_layer.visible = false
	# Save vitals before leaving so the surface scene can restore them.
	var players := get_tree().get_nodes_in_group("Player")
	if not players.is_empty():
		var v: VitalsComponent = players[0].get("vitals")
		if v != null:
			Global.player_vitals = v.serialize()
	get_tree().change_scene_to_file("res://scenes/world.tscn")

## Build a NavigationRegion2D that covers the walkable ship interior.
## Baked as a simple rectangle; refine in the editor if the layout changes.
func _create_ship_nav_region() -> void:
	var region  := NavigationRegion2D.new()
	var polygon := NavigationPolygon.new()
	var verts   := PackedVector2Array([
		SHIP_NAV_MIN,
		Vector2(SHIP_NAV_MAX.x, SHIP_NAV_MIN.y),
		SHIP_NAV_MAX,
		Vector2(SHIP_NAV_MIN.x, SHIP_NAV_MAX.y),
	])
	polygon.vertices = verts
	polygon.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	region.navigation_polygon = polygon
	add_child(region)


## Instantiate one NPC per crew entry and place them around the ship.
func _spawn_crew() -> void:
	for i in range(Global.crew.size()):
		var data: Dictionary = Global.crew[i]
		var npc: NPC         = NPC_SCENE.instantiate()
		npc.npc_id   = data.id
		npc.npc_name = data.name
		npc.role     = data.role
		#npc.position = NPC_SHIP_POSITIONS[i % NPC_SHIP_POSITIONS.size()]
		npc.position = Vector2()
		npc.get_node("AI/Secondary/FiniteStateMachine/FSMWork").spacecraft_main       = self
		npc.get_node("AI/Secondary/FiniteStateMachine/FSMEat").spacecraft_main      = self
		npc.get_node("AI/Secondary/FiniteStateMachine/FSMSleepInBed").spacecraft_main = self
		npc.get_node("AI/Secondary/FiniteStateMachine/FSMExplore").navigation_region = nav_region
		# Set navigation_region BEFORE add_child so MemoryLocations._ready() can
		# call divide_region_polygon() and build explored_areas immediately.
		npc.get_node("AI/MemoryLocations").navigation_region = nav_region
		add_child(npc)
		crew_npcs.append(npc)
		# Restore briefing orders that were set before leaving the surface
		var saved: Variant = Global.mission_tasks.get(npc.npc_id, null)
		if saved is Dictionary:
			npc.assign_tasks(saved)


func open_ship_storage() -> void:
	_storage_panel.populate()
	_storage_layer.visible = true

func _on_storage_close() -> void:
	_storage_layer.visible = false


func _create_briefing_ui() -> void:
	_briefing_layer = CanvasLayer.new()
	_briefing_layer.visible = false
	add_child(_briefing_layer)
	_briefing_panel = MissionBriefingPanel.new()
	_briefing_layer.add_child(_briefing_panel)
	_briefing_panel.tasks_confirmed.connect(_on_briefing_confirmed)
	_briefing_panel.close_requested.connect(_on_briefing_close)


func open_mission_briefing() -> void:
	_briefing_panel.populate()
	_briefing_layer.visible = true


func _on_briefing_close() -> void:
	_briefing_layer.visible = false


func _on_briefing_confirmed(assignments: Dictionary) -> void:
	Global.mission_tasks = assignments
	for npc: NPC in crew_npcs:
		var tasks: Variant = assignments.get(npc.npc_id, null)
		if tasks is Dictionary:
			npc.assign_tasks(tasks)
	_on_briefing_close()

## Returns true while any overlay panel (solar map, control room, etc.) is open.
## Used by the player to suppress camera zoom while a panel handles zoom itself.
func is_panel_open() -> bool:
	return solar_navigator.visible \
		or control_room_layer.visible \
		or interstellar_navigator.visible \
		or shuttle_manifest_layer.visible \
		or (_storage_layer   != null and _storage_layer.visible) \
		or (_briefing_layer  != null and _briefing_layer.visible) \
		or (_sleep_layer     != null and _sleep_layer.visible) \
		or (_eat_layer       != null and _eat_layer.visible) \
		or _in_transit


## Closes the topmost visible spacecraft panel.
## Returns true if a panel was closed, false if none were open.
## Called by the player when E is pressed while a panel is already open.
func close_active_panel() -> bool:
	if shuttle_manifest_layer.visible:
		_on_manifest_close()
		return true
	if solar_navigator.visible:
		_on_solar_viewer_close()
		return true
	if control_room_layer.visible:
		_on_control_room_close()
		return true
	if interstellar_navigator.visible:
		_on_interstellar_viewer_close()
		return true
	if _storage_layer != null and _storage_layer.visible:
		_on_storage_close()
		return true
	if _briefing_layer != null and _briefing_layer.visible:
		_on_briefing_close()
		return true
	if _sleep_layer != null and _sleep_layer.visible:
		return true   # consume E without closing — sleep cannot be interrupted
	if _eat_layer != null and _eat_layer.visible:
		return true   # consume E without closing — meal cannot be interrupted
	return false


func _create_sleep_ui() -> void:
	_sleep_layer = CanvasLayer.new()
	_sleep_layer.visible = false
	add_child(_sleep_layer)
	_sleep_panel = SleepPanel.new()
	_sleep_layer.add_child(_sleep_panel)
	_sleep_panel.sleep_finished.connect(func() -> void:
		_sleep_layer.visible = false
		_unlock_player_movement()
		if _sleep_machine != null:
			_sleep_machine.unregister_actor(_get_player())
			_sleep_machine = null
	)


func _create_eat_ui() -> void:
	_eat_layer = CanvasLayer.new()
	_eat_layer.layer = 7
	_eat_layer.visible = false
	add_child(_eat_layer)
	_eat_panel = EatPanel.new()
	_eat_layer.add_child(_eat_panel)
	_eat_panel.eat_finished.connect(func() -> void:
		_eat_layer.visible = false
		if _eat_machine != null:
			_eat_machine.unregister_actor(_get_player())
			_eat_machine = null
	)


## Convenience: returns the first node in the "Player" group, or null.
func _get_player() -> Node:
	var players := get_tree().get_nodes_in_group("Player")
	return players[0] if not players.is_empty() else null


## Food level at or above which eating is skipped in favour of a drink.
const DRINK_FOOD_THRESHOLD := 70.0

## Called when the player interacts with an EatingChair.
## Eats if hungry; otherwise has a non-alcoholic drink (mood only).
func eat_food() -> void:
	var player := _get_player()
	if player == null:
		return
	var vitals: VitalsComponent = player.get("vitals")
	if vitals == null:
		return

	# Find the nearest available eating chair and reserve it.
	var chair := get_nearest_machine("eat_food", player.global_position, true)
	if chair == null:
		return   # all chairs occupied
	if not chair.register_actor(player):
		return   # race condition — shouldn't happen but guard anyway
	_eat_machine = chair

	if vitals.food >= DRINK_FOOD_THRESHOLD:
		_have_drink_player(vitals)
		return

	if not _consume_food_ration():
		_have_drink_player(vitals)
		return

	var meal := _get_meal_values()
	_eat_layer.visible = true
	_eat_panel.start(vitals, meal.food, meal.mood, meal.label)


## Show the drink overlay for the player.
func _have_drink_player(vitals: VitalsComponent) -> void:
	var drink := _get_drink_values()
	_eat_layer.visible = true
	_eat_panel.start_drink(vitals, drink.mood, drink.label)


## Called by NPC AI when the NPC reaches an EatingChair.
## Eats if hungry; otherwise has a drink.  Triggers a social interaction either way.
func eat_food_npc(npc: NPC) -> void:
	if npc == null or npc.vitals == null:
		return

	if npc.vitals.food >= DRINK_FOOD_THRESHOLD:
		_have_drink_npc(npc)
		return

	if not _consume_food_ration():
		_have_drink_npc(npc)   # no rations — drink instead
		return

	var meal := _get_meal_values()
	npc.vitals.eat(meal.food, meal.mood)
	_trigger_npc_social(npc)


## Restore NPC mood via a non-alcoholic drink and fire a social interaction.
func _have_drink_npc(npc: NPC) -> void:
	var drink := _get_drink_values()
	npc.vitals.restore_mood(drink.mood)
	_trigger_npc_social(npc)


func _trigger_npc_social(npc: NPC) -> void:
	var social := npc.get_node_or_null("SocialComponent") as SocialComponent
	if social != null:
		social.force_social_talk()


## Returns drink values.  Torres's cooking skill gives a small bonus.
## { mood: float, label: String }
func _get_drink_values() -> Dictionary:
	var torres: NPC = null
	for n in crew_npcs:
		if n.role.to_lower().contains("medic") and n.npc_name.to_lower().contains("torres"):
			torres = n
			break
	if torres != null:
		return {
			"mood":  EatPanel.BASE_DRINK_MOOD + 5.0,
			"label": "Torres's special brew",
		}
	return {
		"mood":  EatPanel.BASE_DRINK_MOOD,
		"label": "Ship's Galley — Refreshment",
	}


## Returns meal quality based on Torres's cooking skill.
## { food: float, mood: float, label: String }
func _get_meal_values() -> Dictionary:
	var torres: NPC = null
	for n in crew_npcs:
		if n.role.to_lower().contains("medic") and n.npc_name.to_lower().contains("torres"):
			torres = n
			break

	if torres != null and torres.skills != null:
		var cooking: int = torres.skills.get_level(SkillComponent.COOKING)
		var quality := minf(float(cooking) / 5.0, 1.0)
		return {
			"food":  EatPanel.BASE_FOOD_RESTORE + EatPanel.TORRES_FOOD_BONUS * quality,
			"mood":  EatPanel.BASE_MOOD_RESTORE + EatPanel.TORRES_MOOD_BONUS * quality,
			"label": "Torres's cooking  (skill %d)" % cooking,
		}
	return {
		"food":  EatPanel.BASE_FOOD_RESTORE,
		"mood":  EatPanel.BASE_MOOD_RESTORE,
		"label": "Standard Galley Meal",
	}


## Remove one Food Rations unit from ship_storage.
## Returns true on success, false if storage is empty.
func _consume_food_ration() -> bool:
	for entry: Dictionary in Global.ship_storage:
		if entry.get("name", "") == "Food Rations":
			var qty: int = int(entry.get("quantity", 0))
			if qty <= 0:
				return false
			entry["quantity"] = qty - 1
			return true
	return false


func sleep_in_bed() -> void:
	var player := _get_player()
	if player == null:
		return
	var vitals: VitalsComponent = player.get("vitals")
	if vitals == null:
		return
	var bed := get_nearest_machine("sleep_in_bed", player.global_position, true)
	if bed == null:
		return   # all beds occupied
	if not bed.register_actor(player):
		return
	_sleep_machine = bed
	_lock_player_movement(player)
	_sleep_layer.visible = true
	_sleep_panel.start(vitals, 10.0, "Standard Bed")


func sleep_in_medical_bed() -> void:
	var player := _get_player()
	if player == null:
		return
	var vitals: VitalsComponent = player.get("vitals")
	if vitals == null:
		return
	var bed := get_nearest_machine("sleep_in_medical_bed", player.global_position, true)
	if bed == null:
		return   # medical bed occupied
	if not bed.register_actor(player):
		return
	_sleep_machine = bed
	var has_medic := crew_npcs.any(func(n: NPC) -> bool:
		return n.role.to_lower().contains("medic"))
	var hp_restore: float
	var label: String
	if has_medic:
		hp_restore = 40.0
		label      = "Medical Bed — Medic on duty"
	else:
		hp_restore = 20.0
		label      = "Medical Bed"
	_lock_player_movement(player)
	_sleep_layer.visible = true
	_sleep_panel.start(vitals, hp_restore, label)


func _lock_player_movement(player: Node) -> void:
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)


func _unlock_player_movement() -> void:
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	players[0].set_physics_process(true)


func _restore_player_vitals() -> void:
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	var p := players[0]
	if not Global.player_vitals.is_empty():
		var v: VitalsComponent = p.get("vitals")
		if v != null:
			v.deserialize(Global.player_vitals)
	var comp: PlayerComposition = p.get("player_composition")
	if comp == null:
		return
	var suit: EvaSuit = comp.get("eva_suit")
	if suit == null:
		return
	suit.deactivate()
	suit.oxygen = Global.eva_oxygen
	suit.oxygen_changed.emit(suit.get_pct())
	comp.set_suit_mode(false)


func refill_eva_oxygen() -> void:
	if Global.shuttle_o2 <= 0.0:
		print("[O2 Refill Station] Shuttle O2 tanks are empty!")
		return
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	var p := players[0]
	var comp = p.get("player_composition")
	var suit = comp.get("eva_suit") if comp != null else null
	if suit == null:
		return
	var needed: float = EvaSuit.MAX_OXYGEN - suit.oxygen
	if needed <= 0.0:
		print("[O2 Refill Station] EVA suit already full.")
		return
	var transferred: float = minf(needed, Global.shuttle_o2)
	suit.refill(transferred)
	Global.shuttle_o2 -= transferred
	Global.eva_oxygen = suit.oxygen
	print("[O2 Refill Station] +%.0f O2. Tank: %.0f / %.0f" % [
		transferred, Global.shuttle_o2, Global.MAX_SHUTTLE_O2])


func _create_tech_tree_ui() -> void:
	_tech_layer = CanvasLayer.new()
	_tech_layer.layer = 8
	_tech_layer.visible = false
	add_child(_tech_layer)
	_tech_panel = TechTreePanel.new()
	_tech_layer.add_child(_tech_panel)
	_tech_panel.close_requested.connect(func() -> void:
		_tech_layer.visible = false)


func open_science_analyser() -> void:
	_tech_panel.refresh()
	_tech_layer.visible = true

func open_electronics():
	print("[Electronics] Not yet implemented.")

func open_biotech():
	print("[Biotech] Not yet implemented.")

func open_quantum_lab():
	print("[Quantum Lab] Not yet implemented.")

func open_3d_printer():
	print("[3D Printer] Not yet implemented.")

func open_smelter():
	print("[Smelter] Not yet implemented.")


# ── Time Warp HUD ─────────────────────────────────────────────────────────────

func _build_time_warp_hud() -> void:
	_warp_layer = CanvasLayer.new()
	_warp_layer.layer = 10
	add_child(_warp_layer)

	var root := HBoxContainer.new()
	root.anchor_left   = 0.5
	root.anchor_right  = 0.5
	root.anchor_top    = 0.0
	root.anchor_bottom = 0.0
	root.offset_left   = -80.0
	root.offset_right  =  80.0
	root.offset_top    = 8.0
	root.offset_bottom = 36.0
	root.alignment     = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 8)
	_warp_layer.add_child(root)

	var btn_left := Button.new()
	btn_left.text = "<"
	btn_left.custom_minimum_size = Vector2(28, 28)
	btn_left.pressed.connect(func() -> void: _change_warp(-1))
	root.add_child(btn_left)

	_warp_lbl = Label.new()
	_warp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warp_lbl.custom_minimum_size  = Vector2(90, 0)
	root.add_child(_warp_lbl)

	var btn_right := Button.new()
	btn_right.text = ">"
	btn_right.custom_minimum_size = Vector2(28, 28)
	btn_right.pressed.connect(func() -> void: _change_warp(1))
	root.add_child(btn_right)

	_warp_rate_lbl = Label.new()
	_warp_rate_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_warp_rate_lbl.custom_minimum_size  = Vector2(60, 0)
	root.add_child(_warp_rate_lbl)

	_update_warp_hud()


func _change_warp(direction: int) -> void:
	var levels := Global.TIME_WARP_LEVELS
	var current_idx := levels.find(Global.time_scale)
	if current_idx == -1:
		current_idx = 0
	var new_idx := clampi(current_idx + direction, 0, levels.size() - 1)
	Global.time_scale = levels[new_idx]
	_update_warp_hud()


func _update_warp_hud() -> void:
	if _warp_lbl == null:
		return
	var scale := Global.time_scale
	if scale <= 1.0:
		_warp_lbl.text = "REAL TIME"
		_warp_lbl.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8, 1.0))
	else:
		_warp_lbl.text = "WARP × %d" % int(scale)
		var t := (log(scale) / log(100.0))   # 0 at 1×, 1 at 100×
		_warp_lbl.add_theme_color_override("font_color",
			Color(0.4 + 0.6 * t, 1.0 - 0.6 * t, 0.2, 1.0))
	_warp_rate_lbl.text = ""  # could show days/hr here later


# ── Hydroponics ───────────────────────────────────────────────────────────────

## Passively refill the player's EVA suit O2 while aboard, drawing from shuttle tanks.
## Rate: 5 units/sec → full tank in 20 s. Stops when suit is full or tanks are empty.
func _tick_suit_o2_refill(delta: float) -> void:
	if Global.shuttle_o2 <= 0.0:
		return
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	var comp: PlayerComposition = players[0].get("player_composition")
	if comp == null:
		return
	var suit: EvaSuit = comp.get("eva_suit")
	if suit == null or suit.oxygen >= EvaSuit.MAX_OXYGEN:
		return
	var refill_rate: float = Global.bget("oxygen", "ship_refill_rate", 5.0)
	var amount   := minf(refill_rate * delta, EvaSuit.MAX_OXYGEN - suit.oxygen)
	var consumed := minf(amount, Global.shuttle_o2)
	suit.oxygen      += consumed
	Global.shuttle_o2 -= consumed
	Global.eva_oxygen  = suit.oxygen
	suit.oxygen_changed.emit(suit.get_pct())


func _best_cooking_skill() -> int:
	var best := 1
	for npc: NPC in crew_npcs:
		if npc.skills == null:
			continue
		var lvl: int = npc.skills.get_level(SkillComponent.COOKING)
		if lvl > best:
			best = lvl
	return best


func _tick_hydroponics(delta: float) -> void:
	if not Global.hydroponics_active:
		return
	var interval := HYDROPONICS_BASE_INTERVAL * 5.0 / float(_best_cooking_skill())
	_hydroponics_timer += delta * Global.time_scale
	while _hydroponics_timer >= interval:
		_hydroponics_timer -= interval
		_produce_ration()


func _produce_ration() -> void:
	for entry: Dictionary in Global.ship_storage:
		if entry.get("name", "") == "Food Rations":
			entry["quantity"] = int(entry.get("quantity", 0)) + 1
			return
	Global.ship_storage.append({
		"name": "Food Rations", "category": "RESOURCES",
		"quantity": 1, "unit": "packs", "weight": 2,
		"container_type": "solid", "stackable": true
	})


func get_machine_position(action_name: String) -> Vector2:
	for machine in machine_instances:
		if machine.action == action_name:
			return machine.global_position
	return Vector2.ZERO
	
func get_machine(action_name: String):
	for machine in machine_instances:
		if machine.action == action_name:
			return machine
	for machine in machine_instances:
		if machine.machine_type == action_name:
			return machine
	return null


## Returns the nearest Machine whose action == action_name, or null.
## Pass only_available=true to skip machines already at actor capacity.
func get_nearest_machine(action_name: String, from_pos: Vector2,
		only_available: bool = false) -> Machine:
	var best: Machine = null
	var best_dist := INF
	for machine in machine_instances:
		if machine.action == action_name:
			if only_available and not machine.is_available():
				continue
			var d := from_pos.distance_to(machine.global_position)
			if d < best_dist:
				best_dist = d
				best      = machine
	return best


## Returns a random available Machine whose type == "work", or null.
## Skips machines already at actor capacity so NPCs don't crowd them.
func get_random_work_machine() -> Machine:
	var candidates: Array = []
	for machine in machine_instances:
		if machine.machine_type == "work" and machine.is_available():
			candidates.append(machine)
	if candidates.is_empty():
		return null
	return candidates[randi() % candidates.size()]


## Returns a random work Machine matching subtype, or null.
## Falls back to any work machine when no subtype match exists.
func get_random_work_machine_by_subtype(subtype: String) -> Machine:
	var candidates: Array = []
	for machine in machine_instances:
		if machine.machine_type == "work" and machine.machine_subtype == subtype:
			candidates.append(machine)
	if not candidates.is_empty():
		return candidates[randi() % candidates.size()]
	return get_random_work_machine()


## Returns a machine filtered by type and/or subtype.
## Leave type or subtype as "" to skip that filter.
## random=false → first match; random=true → random match.
## Returns null if no machine matches.
func get_interactable(type: String = "", subtype: String = "", random: bool = false) -> Machine:
	var candidates: Array = []
	for machine in machine_instances:
		if not type.is_empty() and machine.machine_type != type:
			continue
		if not subtype.is_empty() and machine.machine_subtype != subtype:
			continue
		candidates.append(machine)
	if candidates.is_empty():
		return null
	if random:
		return candidates[randi() % candidates.size()]
	return candidates[0]
