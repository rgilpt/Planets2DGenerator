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
const SCIENCE_ELEMENT = preload("uid://dw2abcpvva5gu")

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

var _science_layer: CanvasLayer = null
var _science_panel: LabPanel    = null
var _biotech_layer: CanvasLayer = null
var _biotech_panel: LabPanel    = null
var _research_layer: CanvasLayer = null
var _research_panel: ResearchPanel = null

var _sleep_layer: CanvasLayer
var _sleep_panel: SleepPanel

var _eat_layer: CanvasLayer
var _eat_panel: EatPanel
var _eat_machine: Machine = null   # eating chair currently occupied by the player
var _sleep_machine: Machine = null # bed currently occupied by the player

var _cryo_layer:   CanvasLayer = null
var _cryo_machine: Machine     = null

var _oc_layer: CanvasLayer          = null
var _oc_panel: OfficerComputerPanel = null

var _eva_panel_layer: CanvasLayer = null

## Active repair assignments: room_id → NPC currently repairing it.
var _repair_tasks: Dictionary = {}

## Spawned hazard Hole machines: room_id → Machine node.
var _room_holes: Dictionary = {}

## Player repair state — tracks which room the player is fixing and their last position.
var _player_repair_room: String = ""
var _player_repair_last_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _player_repair_notified: bool = false

## For pulsing damage indicators drawn in world space.
var _dmg_pulse: float = 0.0

@onready var music_control: Timer = $MusicControl

const _ROOM_OXYGEN_SHADER := preload("res://scenes/shaders/room_oxygen.gdshader")

## World-space bounding boxes of each room (matches spacecraft_rooms.json bounds).
## Rect2(x_min, y_min, width, height).
var ROOM_BOUNDS: Dictionary = {
	"bridge":                 Rect2( 88, -25,  42,  50),
	"briefing_room":          Rect2( 60, -18,  28,  36),
	"crew_quarters":          Rect2( 62, -50,  33, 100),
	"cryogenics_bay_forward": Rect2( 44, -60,  26, 110),
	"medical_bay":            Rect2( 28, -55,  30,  47),
	"galley":                 Rect2( 28,   8,  30,  42),
	"science_bay":            Rect2(-15, -38,  59,  83),  # covers old science_bay + quantum_lab (y -38..45)
	"corridor_bay":           Rect2(-46, -38,  32,  76),
	"supply_bay":             Rect2(-72, -55,  36,  50),
	"shuttle_bay":            Rect2(-95, -25,  40,  50),
	"cryogenics_bay_aft":     Rect2(-110, -65, 38, 120),
}

## Oxygen drain/refill/hazard constants.
const ROOM_O2_MAX         := 100.0
const ROOM_O2_DRAIN_RATE  := 4.0    # units/sec × room_damage (full breach drains in ~25 s)
const ROOM_O2_REFILL_RATE := 1.5    # units/sec from life support once repaired
const ROOM_O2_SUIT_THR    := 50.0   # NPCs auto-equip EVA suit below this level
const ROOM_O2_HAZARD_THR  := 30.0   # below this, unprotected actors take damage
const ROOM_O2_HAZARD_RATE := 5.0    # max health/sec drained at 0% O2

## Polygon2D nodes overlaid on each room for the desaturation effect.
var _room_o2_polys: Dictionary = {}

## Child Node2D at z_index=60 that draws repair-percentage labels above the shader.
var _dmg_text_overlay: Node2D = null

## World-space centers of each room (matches spacecraft_rooms.json approximate_center).
var ROOM_CENTERS: Dictionary = {
	"bridge":          Vector2( 105,   0),
	"briefing_room":   Vector2(  75,   0),
	"crew_quarters":   Vector2(  78,   0),
	"medical_bay":     Vector2(  42, -30),
	"galley":          Vector2(  40,  26),
	"science_bay":     Vector2(  15,   0),  # center of combined science + quantum area
	"corridor_bay":    Vector2( -30,   0),
	"supply_bay":      Vector2( -52, -30),
	"shuttle_bay":     Vector2( -75,   0),
	"hydroponics_bay": Vector2( -10,   0),
}

var _pre_sleep_time_scale: float = 1.0

var _warp_layer:    CanvasLayer
var _warp_lbl:      Label
var _warp_rate_lbl: Label
var _cryo_order_btn: Button
var _damage_btn:    Button = null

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

# Inter-system jump animation
const JUMP_ANIM_DURATION := 2.0
var _jump_anim_active:    bool      = false
var _jump_anim_elapsed:   float     = 0.0
var _jump_new_texture:    Texture2D = null
var _jump_new_planet_type: int      = 0
var _jump_swapped:        bool      = false
var _last_system_seed:    int       = -1   # seed-change detection triggers animation

var _tech_layer: CanvasLayer
var _tech_panel: TechTreePanel

## Seconds at 1× time scale to produce one food ration from hydroponics.
## Modified by the best cooking skill on board. Loaded from balance.json.
var HYDROPONICS_BASE_INTERVAL: float = 120.0
var _hydroponics_timer: float = 0.0

## Seconds at 1× time scale for one worker to complete a research cycle.
## Full config (tiers, reports, xp) loaded from balance.json.
var PLANET_INFO_GENERATION_TIME: float = 600.0
var _planet_info_config: Dictionary = {}
var _planet_info_timer: float = 0.0

## Officer Computer — surface mission system.
var _officer_cfg:    Dictionary = {}
var _active_missions: Array = []

var _disaster_manager: DisasterManager = null
@onready var audio_stream_player_2d: AudioStreamPlayer2D = $AudioStreamPlayer2D
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	Global.shuttle_on_board = true   # shuttle docked when spacecraft scene loads
	_load_interactables()
	_create_machines()
	_refresh_current_planet()
	_space_bg.queue_redraw()
	_create_storage_ui()
	_create_briefing_ui()
	_create_sleep_ui()
	_create_eat_ui()
	_create_cryo_ui()
	_spawn_crew()
	call_deferred("_restore_player_vitals")
	_build_time_warp_hud()
	_create_tech_tree_ui()
	_create_oc_ui()
	_start_disaster_manager()
	_setup_room_oxygen_visuals()
	HYDROPONICS_BASE_INTERVAL    = Global.bget("hydroponics", "base_interval", HYDROPONICS_BASE_INTERVAL)
	_transit_seconds_per_au      = Global.bget("travel", "seconds_per_au",    _transit_seconds_per_au)
	_planet_info_config         = Global.balance.get("planet_information_computer", {})
	PLANET_INFO_GENERATION_TIME = float(_planet_info_config.get("generation_time", PLANET_INFO_GENERATION_TIME))
	_officer_cfg                = Global.balance.get("officer_computer", {})
	solar_system_viewer.travel_requested.connect(_on_travel_requested)
	_last_system_seed = Global.system_seed
	
	randomize()
	audio_stream_player_2d.play()
	#var sci_paper:SciencePaper2D = SCIENCE_ELEMENT.instantiate()
	#self.add_child(sci_paper)
	##await get_tree().process_frame
	#sci_paper.create_tier_science_type_value(3,3,false)
	#sci_paper.scale = Vector2(.3, .3)
	#sci_paper.rotate(randf_range(0,2*PI))
	
	animated_sprite_2d.play("water_on")


func _start_disaster_manager() -> void:
	var players := get_tree().get_nodes_in_group("Player")
	var player  := players[0] if not players.is_empty() else null
	_disaster_manager = DisasterManager.new()
	_disaster_manager.setup_ship(self, player)
	add_child(_disaster_manager)
	_disaster_manager.camera_shake.connect(_on_disaster_camera_shake)
	_disaster_manager.room_damaged.connect(_on_room_damaged)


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
	_tick_repairs(delta)
	_tick_player_repair(delta)
	_tick_planet_info_computer(delta)
	_tick_missions(delta)
	_tick_room_oxygen(delta)
	_check_room_oxygen_hazard(delta)
	if not Global.room_damage.is_empty() or not Global.room_oxygen.is_empty():
		_dmg_pulse = fmod(_dmg_pulse + delta * 3.5, TAU)
		queue_redraw()
		if _dmg_text_overlay != null:
			_dmg_text_overlay.queue_redraw()
	if _in_transit:
		_transit_elapsed = minf(_transit_elapsed + delta * Global.time_scale, _transit_duration)
		_update_transit_animation()
		_update_transit_hud()
		if _transit_elapsed >= _transit_duration:
			_complete_transit()
	# Detect any solar-system change (jump, interstellar, etc.) and play animation.
	if Global.system_seed != _last_system_seed and _last_system_seed >= 0:
		_last_system_seed = Global.system_seed
		if not _jump_anim_active and not _in_transit:
			_on_system_jumped()
	elif Global.system_seed != _last_system_seed:
		_last_system_seed = Global.system_seed
	if _jump_anim_active:
		_jump_anim_elapsed += delta
		_tick_jump_animation()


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
		if m.get("initial", "false") != "true":
			continue
		var new_machine = MACHINE.instantiate()
		var sub_texture = AtlasTexture.new()
		sub_texture.atlas = full_texture
		
		# Define the part of the image to show (x, y, width, height)
		sub_texture.region = Rect2(m.x_pos, m.y_pos, m.width, m.height)
		
		
		
		add_child(new_machine)
		machine_instances.append(new_machine)
		new_machine.x_pos = m.x_pos
		new_machine.y_pos = m.y_pos
		new_machine.width = m.width
		new_machine.height = m.height
		new_machine.offset_x = m.get("offset_x", 0) 
		new_machine.offset_y = m.get("offset_y", 0) 
		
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
	if _in_transit:
		return
	interstellar_navigator.visible = true

func _on_interstellar_viewer_close() -> void:
	interstellar_navigator.visible = false

func show_solar_navigation():
	if _in_transit:
		return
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
	solar_navigator.visible        = false
	interstellar_navigator.visible = false
	_build_transit_hud()


## Fraction of journey where the departure planet has fully vanished.
const TRANSIT_DEPART_END   := 0.35
## Fraction of journey where the destination planet begins appearing.
const TRANSIT_ARRIVE_START := 0.65

func _update_transit_animation() -> void:
	var pct := _transit_elapsed / maxf(_transit_duration, 0.001)

	# Swap planet visuals at the midpoint of the dead-space window.
	if pct >= 0.5 and not _transit_swapped:
		_transit_swapped         = true
		Global.planet_type       = _transit_dest_planet_type
		_space_bg.planet_texture = _transit_dest_texture

	# Phase 1: shrink departure planet 1→0
	# Phase 2: empty space (no planet visible)
	# Phase 3: grow destination planet 0→1
	var scale: float
	if pct < TRANSIT_DEPART_END:
		scale = 1.0 - pct / TRANSIT_DEPART_END
	elif pct < TRANSIT_ARRIVE_START:
		scale = 0.0
	else:
		scale = (pct - TRANSIT_ARRIVE_START) / (1.0 - TRANSIT_ARRIVE_START)
	_space_bg.planet_scale = scale
	_space_bg.queue_redraw()


func is_in_transit() -> bool:
	return _in_transit


func _complete_transit() -> void:
	_in_transit = false
	_space_bg.planet_scale = 1.0
	# Reset time warp to real time on arrival.
	Global.time_scale = 1.0
	_update_warp_hud()
	# Wake player from cryogenics and apply mood bonus.
	if _cryo_layer != null and _cryo_layer.visible:
		_cryo_layer.visible = false
		var player := _get_player()
		if player != null:
			var vitals: VitalsComponent = player.get("vitals")
			if vitals != null:
				vitals.restore_mood(randf_range(
					Global.bget("mood", "cryo_wake_player_min", 20.0),
					Global.bget("mood", "cryo_wake_player_max", 40.0)))
				vitals.in_cryogenics = false
		if _cryo_machine != null:
			_cryo_machine.unregister_actor(player)
			_cryo_machine = null
		_unlock_player_movement()
	var generator = solar_system_viewer.solar_system_generator
	generator.arrive_at(_transit_to_index)
	_refresh_current_planet()
	_space_bg.queue_redraw()
	if _transit_layer != null:
		_transit_layer.visible = false


func _on_system_jumped() -> void:
	var generator = solar_system_viewer.solar_system_generator
	# Force-generate the new solar system now so the background shows the
	# correct arrival planet instead of a planet from the previous system.
	if generator.last_generated_seed != Global.system_seed:
		seed(Global.system_seed)
		generator.generate_solar_system()
	var pidx: int = generator.current_spaceship_planet_index
	if pidx >= 0 and pidx < generator.planet_nodes.size():
		var pnode = generator.planet_nodes[pidx]
		_jump_new_texture     = pnode.final_texture
		_jump_new_planet_type = int(pnode.planet_type_enum)
	else:
		_jump_new_texture     = null
		_jump_new_planet_type = 0
	_jump_anim_elapsed = 0.0
	_jump_swapped      = false
	_jump_anim_active  = true


func _tick_jump_animation() -> void:
	# Timeline (total JUMP_ANIM_DURATION seconds):
	#   0.00 → 0.45  streaks build + planet shrinks
	#   0.45 → 0.55  full-flash peak (texture swap hidden here)
	#   0.55 → 0.75  streaks/flash fade, new star field revealed
	#   0.75 → 1.00  new planet grows in fast
	const STREAK_PEAK   := 0.45
	const FLASH_END     := 0.55
	const PLANET_START  := 0.75

	var pct := _jump_anim_elapsed / JUMP_ANIM_DURATION
	if pct >= 1.0:
		_jump_anim_active      = false
		_space_bg.planet_scale = 1.0
		_space_bg.star_flash_t = 0.0
		_refresh_current_planet()
		_space_bg.queue_redraw()
		return

	# Swap planet texture while the flash is at its brightest.
	if pct >= 0.5 and not _jump_swapped:
		_jump_swapped = true
		Global.planet_type = _jump_new_planet_type
		if _jump_new_texture != null:
			_space_bg.planet_texture = _jump_new_texture

	# Star flash (streaks + overlay)
	var flash_t: float
	if pct < STREAK_PEAK:
		flash_t = pct / STREAK_PEAK
	elif pct < FLASH_END:
		flash_t = 1.0
	else:
		flash_t = 1.0 - (pct - FLASH_END) / (PLANET_START - FLASH_END)
	_space_bg.star_flash_t = clampf(flash_t, 0.0, 1.0)

	# Planet scale
	var planet_s: float
	if pct < STREAK_PEAK:
		planet_s = 1.0 - pct / STREAK_PEAK
	elif pct < PLANET_START:
		planet_s = 0.0
	else:
		planet_s = (pct - PLANET_START) / (1.0 - PLANET_START)
	_space_bg.planet_scale = planet_s

	_space_bg.queue_redraw()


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
		title.add_theme_font_size_override("font_size", Global.fs(10))
		title.add_theme_color_override("font_color", Color(0.30, 0.75, 1.00))
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(title)

		_transit_dest_lbl = Label.new()
		_transit_dest_lbl.add_theme_font_size_override("font_size", Global.fs(10))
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
		_transit_eta_lbl.add_theme_font_size_override("font_size", Global.fs(9))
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

func _notify_transit_blocked() -> void:
	if _disaster_manager != null:
		_disaster_manager._show_alert(
			"Cannot perform this action while in transit.",
			Color(0.90, 0.65, 0.10))


func enter_shuttle() -> void:
	if _in_transit:
		_notify_transit_blocked()
		return
	var type_name: String = current_planet_information.get("planet_type_name", "")
	var can_land: bool = type_name != "GAS GIANT"
	shuttle_manifest_panel.populate(can_land)
	shuttle_manifest_layer.visible = true

func _on_manifest_close() -> void:
	shuttle_manifest_layer.visible = false

func _on_manifest_board() -> void:
	shuttle_manifest_layer.visible = false
	# Return any papers left on the research board to the player's hand.
	if _research_panel != null:
		_research_panel.save_board_to_hand()
	# Save vitals before leaving so the surface scene can restore them.
	var players := get_tree().get_nodes_in_group("Player")
	if not players.is_empty():
		var v: VitalsComponent = players[0].get("vitals")
		if v != null:
			Global.player_vitals = v.serialize()
	Global.shuttle_on_board = false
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
	if _in_transit:
		_notify_transit_blocked()
		return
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
		or (_storage_layer        != null and _storage_layer.visible) \
		or (_briefing_layer       != null and _briefing_layer.visible) \
		or (_oc_layer             != null and _oc_layer.visible) \
		or (_science_layer        != null and _science_layer.visible) \
		or (_biotech_layer        != null and _biotech_layer.visible) \
		or (_tech_layer           != null and _tech_layer.visible) \
		or (_research_layer       != null and _research_layer.visible) \
		or (_sleep_layer          != null and _sleep_layer.visible) \
		or (_eat_layer            != null and _eat_layer.visible) \
		or (_cryo_layer           != null and _cryo_layer.visible) \
		or (_eva_panel_layer      != null and _eva_panel_layer.visible) \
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
	if _oc_layer != null and _oc_layer.visible:
		_oc_layer.visible = false
		_unlock_player_movement()
		return true
	if _research_layer != null and _research_layer.visible:
		_research_layer.visible = false
		_unlock_player_movement()
		return true
	if _eva_panel_layer != null and _eva_panel_layer.visible:
		_close_eva_panel()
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
		var was_cryo := _sleep_machine != null and _sleep_machine.action == "enter_cryogenics"
		if _sleep_machine != null:
			_sleep_machine.unregister_actor(_get_player())
			_sleep_machine = null
		Global.time_scale = _pre_sleep_time_scale
		_update_warp_hud()
		if was_cryo:
			var p := _get_player()
			if p != null:
				var v: VitalsComponent = p.get("vitals")
				if v != null:
					v.restore_mood(-randf_range(
						Global.bget("mood", "disaster_cryo_penalty_min", 20.0),
						Global.bget("mood", "disaster_cryo_penalty_max", 40.0)))
					v.in_cryogenics = false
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


## Returns the crew member with the highest cooking skill, or null if none have any.
func _get_best_cook() -> NPC:
	var best: NPC  = null
	var best_level: int = 0
	for n in crew_npcs:
		if n.skills == null:
			continue
		var lvl: int = n.skills.get_level(SkillComponent.COOKING)
		if lvl > best_level:
			best_level = lvl
			best = n
	return best


## Returns drink values scaled by the best cook's cooking skill.
## { mood: float, label: String }
func _get_drink_values() -> Dictionary:
	var cook: NPC = _get_best_cook()
	if cook != null:
		var cooking: int = cook.skills.get_level(SkillComponent.COOKING)
		var quality := minf(float(cooking) / 5.0, 1.0)
		return {
			"mood":  Global.bget("mood", "drink_mood_restore", 12.0) + Global.bget("mood", "drink_specialist_bonus", 5.0) * quality,
			"label": "%s's special brew" % cook.npc_name,
		}
	return {
		"mood":  Global.bget("mood", "drink_mood_restore", 12.0),
		"label": "Ship's Galley — Refreshment",
	}


## Returns meal values scaled by the best cook's cooking skill.
## { food: float, mood: float, label: String }
func _get_meal_values() -> Dictionary:
	var cook: NPC = _get_best_cook()
	if cook != null:
		var cooking: int = cook.skills.get_level(SkillComponent.COOKING)
		var quality := minf(float(cooking) / 5.0, 1.0)
		return {
			"food":  EatPanel.BASE_FOOD_RESTORE + EatPanel.TORRES_FOOD_BONUS * quality,
			"mood":  Global.bget("mood", "eat_mood_restore", 5.0) + Global.bget("mood", "chef_quality_bonus", 8.0) * quality,
			"label": "%s's cooking  (skill %d)" % [cook.npc_name, cooking],
		}
	return {
		"food":  EatPanel.BASE_FOOD_RESTORE,
		"mood":  Global.bget("mood", "eat_mood_restore", 5.0),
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
	_pre_sleep_time_scale = Global.time_scale
	Global.time_scale = 10.0
	_update_warp_hud()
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
	_pre_sleep_time_scale = Global.time_scale
	Global.time_scale = 10.0
	_update_warp_hud()
	_sleep_layer.visible = true
	_sleep_panel.start(vitals, hp_restore, label)


func enter_cryogenics() -> void:
	if _cryo_layer != null and _cryo_layer.visible:
		return  # already in transit cryo
	var player := _get_player()
	if player == null:
		return
	var pod := get_nearest_machine("enter_cryogenics", player.global_position, true)
	if pod == null:
		return
	if not pod.register_actor(player):
		return
	_lock_player_movement(player)
	var player_vitals: VitalsComponent = player.get("vitals")
	if _in_transit:
		# Transit: max warp, custom overlay — mood bonus applied on arrival.
		_cryo_machine = pod
		Global.time_scale = Global.TIME_WARP_LEVELS.max()
		_update_warp_hud()
		_cryo_layer.visible = true
		if player_vitals != null:
			player_vitals.in_cryogenics = true
	else:
		# Not in transit: behaves like sleep (×10 warp, restores vitals)
		# but applies a negative mood on wake via the sleep_finished callback.
		_sleep_machine = pod
		_pre_sleep_time_scale = Global.time_scale
		Global.time_scale = 10.0
		_update_warp_hud()
		_sleep_layer.visible = true
		_sleep_panel.start(player_vitals, 15.0, "Cryogenics Pod")
		if player_vitals != null:
			player_vitals.in_cryogenics = true


func _create_cryo_ui() -> void:
	_cryo_layer = CanvasLayer.new()
	_cryo_layer.layer   = 10
	_cryo_layer.visible = false
	add_child(_cryo_layer)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.00, 0.02, 0.08, 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_cryo_layer.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cryo_layer.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(340, 0)
	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.02, 0.05, 0.12, 0.97)
	sty.border_color = Color(0.20, 0.60, 1.00, 0.50)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", sty)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   24)
	margin.add_theme_constant_override("margin_right",  24)
	margin.add_theme_constant_override("margin_top",    20)
	margin.add_theme_constant_override("margin_bottom", 20)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "CRYOGENICS ACTIVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(14))
	title.add_theme_color_override("font_color", Color(0.40, 0.80, 1.00))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text = "Vital functions suspended  —  time warp engaged"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", Global.fs(9))
	sub.add_theme_color_override("font_color", Color(0.30, 0.50, 0.65))
	vbox.add_child(sub)

	var sep := ColorRect.new()
	sep.color = Color(0.20, 0.60, 1.00, 0.20)
	sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep)

	var wake := Label.new()
	wake.text = "You will wake on arrival."
	wake.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wake.add_theme_font_size_override("font_size", Global.fs(10))
	wake.add_theme_color_override("font_color", Color(0.65, 0.82, 0.95))
	vbox.add_child(wake)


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


## ── Room oxygen system ───────────────────────────────────────────────────────

func _setup_room_oxygen_visuals() -> void:
	# Overlay node for repair % labels — must sit above the oxygen shader polys (z=50).
	_dmg_text_overlay = Node2D.new()
	_dmg_text_overlay.z_as_relative = false
	_dmg_text_overlay.z_index       = 60
	_dmg_text_overlay.set_script(
		load("res://scripts/damage_text_overlay.gd"))
	add_child(_dmg_text_overlay)

	for room_id: String in ROOM_BOUNDS:
		var b: Rect2 = ROOM_BOUNDS[room_id]
		var poly := Polygon2D.new()
		poly.polygon = PackedVector2Array([
			b.position,
			Vector2(b.end.x, b.position.y),
			b.end,
			Vector2(b.position.x, b.end.y),
		])
		var mat := ShaderMaterial.new()
		mat.shader = _ROOM_OXYGEN_SHADER
		mat.set_shader_parameter("oxygen_level", 1.0)
		poly.material = mat
		poly.z_as_relative = false
		poly.z_index = 50   # render after ship interior and characters
		poly.visible = false
		add_child(poly)
		_room_o2_polys[room_id] = poly


func _tick_room_oxygen(delta: float) -> void:
	# Drain oxygen in rooms with active hull damage.
	for room_id: String in Global.room_damage:
		var damage: float = Global.room_damage.get(room_id, 0.0)
		if damage <= 0.0:
			continue
		var current: float = Global.room_oxygen.get(room_id, ROOM_O2_MAX)
		if current <= 0.0:
			continue
		var next := maxf(0.0, current - ROOM_O2_DRAIN_RATE * damage * delta * Global.time_scale)
		Global.room_oxygen[room_id] = next
		_update_room_o2_visual(room_id, next)

	# Refill oxygen in rooms that have been fully repaired.
	var to_clear: Array[String] = []
	for room_id: String in Global.room_oxygen:
		if Global.room_damage.has(room_id):
			continue   # still breached — handled above
		var current: float = Global.room_oxygen[room_id]
		var next := minf(ROOM_O2_MAX, current + ROOM_O2_REFILL_RATE * delta * Global.time_scale)
		Global.room_oxygen[room_id] = next
		_update_room_o2_visual(room_id, next)
		if next >= ROOM_O2_MAX:
			to_clear.append(room_id)

	for room_id: String in to_clear:
		Global.room_oxygen.erase(room_id)
		_update_room_o2_visual(room_id, ROOM_O2_MAX)


func _update_room_o2_visual(room_id: String, oxygen: float) -> void:
	var poly: Polygon2D = _room_o2_polys.get(room_id)
	if poly == null:
		return
	var pct := oxygen / ROOM_O2_MAX
	# Only show the overlay when aboard (not during surface missions).
	poly.visible = pct < 0.999 and not Global.player_on_surface
	if poly.material is ShaderMaterial:
		(poly.material as ShaderMaterial).set_shader_parameter("oxygen_level", pct)


## Immediately restores a room's oxygen to max and hides the desaturation overlay.
## Called when the hull breach is sealed (repair complete).
func _restore_room_oxygen(room_id: String) -> void:
	Global.room_oxygen.erase(room_id)
	_update_room_o2_visual(room_id, ROOM_O2_MAX)


func _check_room_oxygen_hazard(delta: float) -> void:
	if Global.room_oxygen.is_empty():
		return

	# Player — damage if in a low-O2 room without EVA suit active.
	for p: Node in get_tree().get_nodes_in_group("Player"):
		var room := _room_of(p as Node2D)
		if room == "":
			continue
		var o2 = Global.room_oxygen.get(room, ROOM_O2_MAX)
		if o2 >= ROOM_O2_HAZARD_THR:
			continue
		var comp: PlayerComposition = p.get("player_composition")
		if comp != null and comp.eva_suit.active:
			continue
		var intensity = 1.0 - (o2 / ROOM_O2_HAZARD_THR)
		var v: VitalsComponent = p.get("vitals")
		if v != null:
			v.take_damage(ROOM_O2_HAZARD_RATE * intensity * delta)

	# NPCs — auto-equip/remove EVA suit; damage if unprotected in hazard zone.
	for npc: NPC in crew_npcs:
		var room := _room_of(npc)
		var o2 = Global.room_oxygen.get(room, ROOM_O2_MAX) if room != "" else ROOM_O2_MAX
		var comp: PlayerComposition = npc.composition
		if comp == null:
			continue
		var suited: bool = comp.eva_suit.visible
		if o2 < ROOM_O2_SUIT_THR and not suited:
			comp.set_suit_mode(true)
		elif o2 >= ROOM_O2_SUIT_THR and suited and not Global.player_on_surface:
			comp.set_suit_mode(false)
		if o2 < ROOM_O2_HAZARD_THR and not comp.eva_suit.visible:
			var intensity = 1.0 - (o2 / ROOM_O2_HAZARD_THR)
			if npc.vitals != null:
				npc.vitals.take_damage(ROOM_O2_HAZARD_RATE * intensity * delta)


## Returns the room_id the actor is currently standing in, or "" if none.
## Uses ROOM_BOUNDS (exact polygon) when available; for rooms without bounds,
## falls back to a 35 px radius around the room's ROOM_CENTERS entry.
func _room_of(actor: Node2D) -> String:
	var pos := actor.global_position
	for room_id: String in ROOM_BOUNDS:
		if ROOM_BOUNDS[room_id].has_point(pos):
			return room_id
	# Fallback for planned / unbounded rooms (e.g. hydroponics_bay).
	var best_dist := 35.0
	var best_room := ""
	for room_id: String in ROOM_CENTERS:
		if ROOM_BOUNDS.has(room_id):
			continue   # already handled above
		var d := pos.distance_to(ROOM_CENTERS[room_id])
		if d < best_dist:
			best_dist = d
			best_room = room_id
	return best_room


## ── EVA Station ──────────────────────────────────────────────────────────────

var _eva_changing: bool = false
var _eva_change_layer: CanvasLayer = null

const EVA_CHANGE_DURATION := 3.0


## Called by EVA Station interactable — shows a two-button panel.
func open_eva_station_panel() -> void:
	if _eva_panel_layer != null:
		_close_eva_panel()
		return
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	var player := players[0]
	var comp: PlayerComposition = player.get("player_composition")
	if comp == null:
		return

	_eva_panel_layer = CanvasLayer.new()
	_eva_panel_layer.layer = 10
	add_child(_eva_panel_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_eva_panel_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "EVA STATION"
	title.add_theme_font_size_override("font_size", Global.fs(14))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var change_btn := Button.new()
	change_btn.text = "Change Apparel"
	change_btn.custom_minimum_size = Vector2(180, 0)
	change_btn.pressed.connect(func() -> void:
		_close_eva_panel()
		toggle_eva_suit())
	vbox.add_child(change_btn)

	var refill_btn := Button.new()
	refill_btn.text = "Refill Oxygen"
	refill_btn.custom_minimum_size = Vector2(180, 0)
	refill_btn.disabled = not comp.eva_suit.active
	refill_btn.pressed.connect(func() -> void:
		_close_eva_panel()
		refill_eva_oxygen())
	vbox.add_child(refill_btn)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(180, 0)
	close_btn.pressed.connect(_close_eva_panel)
	vbox.add_child(close_btn)


func _close_eva_panel() -> void:
	if _eva_panel_layer != null:
		_eva_panel_layer.queue_free()
		_eva_panel_layer = null


## Locks the player, shows a progress HUD, then toggles the suit state for
## the player (O2 activation + visuals) and all crew NPCs (visuals only).
func toggle_eva_suit() -> void:
	if _eva_changing:
		return
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	_eva_changing = true
	var player := players[0]
	player.set_physics_process(false)
	_show_eva_change_hud()
	get_tree().create_timer(EVA_CHANGE_DURATION).timeout.connect(
		_finish_eva_suit_change.bind(player))


func _show_eva_change_hud() -> void:
	if _eva_change_layer != null:
		_eva_change_layer.queue_free()
	_eva_change_layer = CanvasLayer.new()
	_eva_change_layer.layer = 10
	add_child(_eva_change_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_eva_change_layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "Changing suit..."
	lbl.add_theme_font_size_override("font_size", Global.fs(14))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(lbl)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = EVA_CHANGE_DURATION
	bar.value = 0.0
	bar.custom_minimum_size = Vector2(220, 20)
	bar.show_percentage = false
	vbox.add_child(bar)

	var tween := create_tween()
	tween.tween_property(bar, "value", EVA_CHANGE_DURATION, EVA_CHANGE_DURATION)


func _finish_eva_suit_change(player: Node) -> void:
	_eva_changing = false
	player.set_physics_process(true)

	if _eva_change_layer != null:
		_eva_change_layer.queue_free()
		_eva_change_layer = null

	var comp: PlayerComposition = player.get("player_composition")
	if comp == null:
		return
	var suit: EvaSuit = comp.eva_suit
	var putting_on := not suit.active
	if putting_on:
		suit.activate()
		comp.set_suit_mode(true)
	else:
		suit.deactivate()
		comp.set_suit_mode(false)

	# Mirror visual change on all crew NPCs.
	for npc: Node in get_tree().get_nodes_in_group("NPC"):
		var npc_comp: PlayerComposition = npc.get("composition")
		if npc_comp == null:
			continue
		npc_comp.set_suit_mode(putting_on)


func _create_tech_tree_ui() -> void:
	_tech_layer = CanvasLayer.new()
	_tech_layer.layer = 8
	_tech_layer.visible = false
	add_child(_tech_layer)
	_tech_panel = TechTreePanel.new()
	_tech_layer.add_child(_tech_panel)
	_tech_panel.close_requested.connect(func() -> void:
		_tech_layer.visible = false)

	_research_layer = CanvasLayer.new()
	_research_layer.layer = 8
	_research_layer.visible = false
	add_child(_research_layer)
	_research_panel = ResearchPanel.new()
	_research_layer.add_child(_research_panel)
	_research_panel.close_requested.connect(func() -> void:
		_research_layer.visible = false
		_unlock_player_movement())
	_research_panel.tech_discovered.connect(func(tid: String) -> void:
		if _disaster_manager != null:
			var tname := tid.replace("_", " ").capitalize()
			_disaster_manager._show_alert("Research complete: %s" % tname, Color(0.25, 1.0, 0.45)))


func open_research_panel() -> void:
	_research_panel.refresh()
	_research_layer.visible = true
	var p := _get_player()
	if p != null:
		_lock_player_movement(p)


func flush_research_to_global() -> void:
	if _research_panel != null:
		_research_panel.save_board_to_hand()


func open_science_analyser() -> void:
	if _science_layer == null:
		_science_layer = CanvasLayer.new()
		_science_layer.layer = 8
		add_child(_science_layer)
		_science_panel = LabPanel.new()
		_science_panel.lab_name = "Science Analyser"
		_science_panel.report_types = [
			{ "id": "geological_report",    "name": "Geological Report",    "skill": "science", "xp": 8,  "value": 350,
			  "consumes": ["mineral_sample"],
			  "short_desc": "Mineral composition, tectonic stress maps and isotope ratios." },
			{ "id": "thermodynamic_report", "name": "Thermodynamic Report", "skill": "science", "xp": 6,  "value": 300,
			  "consumes": ["mineral_sample", "atmospheric_sample"],
			  "short_desc": "Thermal gradients, heat-flux profiles and phase-transition data." },
		]
		_science_panel.extra_buttons = [
			{ "label": "Research Papers",
			  "callback": func() -> void: _science_layer.visible = false; open_research_panel() },
			{ "label": "Tech Tree",
			  "callback": func() -> void: _science_layer.visible = false; _tech_panel.refresh(); _tech_layer.visible = true },
		]
		_science_panel.close_requested.connect(func() -> void: _science_layer.visible = false)
		_science_layer.add_child(_science_panel)
	_science_panel.populate()
	_science_layer.visible = true


func open_electronics():
	print("[Electronics] Not yet implemented.")


func open_biotech() -> void:
	if _biotech_layer == null:
		_biotech_layer = CanvasLayer.new()
		_biotech_layer.layer = 8
		add_child(_biotech_layer)
		_biotech_panel = LabPanel.new()
		_biotech_panel.lab_name = "Biotech Lab"
		_biotech_panel.report_types = [
			{ "id": "flora_report",          "name": "Flora Report",           "skill": "biology", "xp": 9,  "value": 420,
			  "consumes": ["atmospheric_sample"],
			  "short_desc": "Plant-form organism biochemistry, photosynthesis pathways and cell structure." },
			{ "id": "fauna_report",          "name": "Fauna Report",           "skill": "biology", "xp": 10, "value": 480,
			  "consumes": ["atmospheric_sample"],
			  "short_desc": "Biological traces, shed material and neural complexity markers from fauna." },
			{ "id": "virus_bacteria_report", "name": "Virus & Bacteria Report","skill": "biology", "xp": 12, "value": 560,
			  "consumes": ["atmospheric_sample"],
			  "short_desc": "Microbial and viral catalogue with pathogenicity and host-compatibility assessment." },
		]
		_biotech_panel.close_requested.connect(func() -> void: _biotech_layer.visible = false)
		_biotech_layer.add_child(_biotech_panel)
	_biotech_panel.populate()
	_biotech_layer.visible = true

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

	# ── CRYO ORDER toggle ─────────────────────────────────────────────────
	var cryo_sep := VSeparator.new()
	cryo_sep.custom_minimum_size = Vector2(8, 0)
	root.add_child(cryo_sep)

	_cryo_order_btn = Button.new()
	_cryo_order_btn.toggle_mode         = true
	_cryo_order_btn.button_pressed      = Global.go_to_cryogenics
	_cryo_order_btn.custom_minimum_size = Vector2(100, 28)
	_cryo_order_btn.add_theme_font_size_override("font_size", Global.fs(10))
	_cryo_order_btn.toggled.connect(_on_cryo_order_toggled)
	root.add_child(_cryo_order_btn)
	_update_cryo_btn()

	# ── DAMAGE CONTROL button ─────────────────────────────────────────────
	var dmg_sep := VSeparator.new()
	dmg_sep.custom_minimum_size = Vector2(8, 0)
	root.add_child(dmg_sep)

	_damage_btn = Button.new()
	_damage_btn.custom_minimum_size = Vector2(110, 28)
	_damage_btn.add_theme_font_size_override("font_size", Global.fs(10))
	_damage_btn.pressed.connect(open_damage_report)
	root.add_child(_damage_btn)
	_update_damage_btn()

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
		_warp_lbl.text = "WARP x%d" % int(scale)
		var t := (log(scale) / log(100.0))   # 0 at 1×, 1 at 100×
		_warp_lbl.add_theme_color_override("font_color",
			Color(0.4 + 0.6 * t, 1.0 - 0.6 * t, 0.2, 1.0))
	_warp_rate_lbl.text = ""  # could show days/hr here later


func _on_cryo_order_toggled(pressed: bool) -> void:
	Global.go_to_cryogenics = pressed
	_update_cryo_btn()


func _update_cryo_btn() -> void:
	if _cryo_order_btn == null:
		return
	if Global.go_to_cryogenics:
		_cryo_order_btn.text = "CRYO  ON"
		_cryo_order_btn.add_theme_color_override("font_color", Color(0.40, 0.90, 1.00))
	else:
		_cryo_order_btn.text = "CRYO  OFF"
		_cryo_order_btn.add_theme_color_override("font_color", Color(0.50, 0.55, 0.60))


func _update_damage_btn() -> void:
	if _damage_btn == null:
		return
	var damaged_count := 0
	for rid: String in Global.room_damage:
		if Global.room_damage[rid] > 0.0:
			damaged_count += 1
	if damaged_count > 0:
		_damage_btn.text = "!! DAMAGE (%d)" % damaged_count
		_damage_btn.add_theme_color_override("font_color", Color(1.00, 0.45, 0.10))
	else:
		_damage_btn.text = "HULL  OK"
		_damage_btn.add_theme_color_override("font_color", Color(0.30, 0.70, 0.35))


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
	if suit == null or suit.active or suit.oxygen >= EvaSuit.MAX_OXYGEN:
		return
	var refill_rate: float = Global.bget("oxygen", "ship_refill_rate", 5.0)
	var amount   := minf(refill_rate * delta * Global.time_scale, EvaSuit.MAX_OXYGEN - suit.oxygen)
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
	var hydro_damage = Global.room_damage.get("hydroponics_bay", 0.0)
	if hydro_damage >= 0.9:
		return   # bay too damaged — food production halted
	var interval := HYDROPONICS_BASE_INTERVAL * 5.0 / float(_best_cooking_skill())
	# Reduce output proportionally when partially damaged.
	if hydro_damage > 0.0:
		interval /= (1.0 - hydro_damage * 0.8)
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


func _tick_planet_info_computer(delta: float) -> void:
	var machine = get_machine("show_planet_information")
	if machine == null:
		return
	var worker := _npc_near(machine.global_position, 25.0)
	if worker == null:
		return
	_planet_info_timer += delta * Global.time_scale
	if _planet_info_timer >= PLANET_INFO_GENERATION_TIME:
		_planet_info_timer -= PLANET_INFO_GENERATION_TIME
		_produce_planet_info_reports(worker)


func _produce_planet_info_reports(worker: NPC) -> void:
	var planet_type: String = current_planet_information.get("planet_type_name", "UNKNOWN")
	var reports: Array = _planet_info_config.get("reports", [])
	var names_produced: Array[String] = []

	for rpt: Dictionary in reports:
		var tier_id: int = _roll_planet_info_tier(worker)
		var tier_label: String = "T%d" % tier_id
		var values: Array = rpt.get("values", [200, 350, 550])
		var value: int = int(values[clampi(tier_id - 1, 0, values.size() - 1)])
		var report_name: String = "%s [%s]" % [rpt.get("name", "Report"), tier_label]

		# Stack with existing entry for same id + planet_type + tier.
		var stacked := false
		for existing: Dictionary in Global.ship_storage:
			if existing.get("id", "") == rpt.get("id", "") \
			and existing.get("planet_type", "") == planet_type \
			and existing.get("tier", 0) == tier_id:
				existing["quantity"] = int(existing.get("quantity", 0)) + 1
				stacked = true
				break
		if not stacked:
			Global.ship_storage.append({
				"id":            rpt.get("id", "report"),
				"name":          report_name,
				"category":      "RESOURCES",
				"quantity":      1,
				"unit":          "reports",
				"weight":        1,
				"value":         value,
				"container_type":"solid",
				"stackable":     true,
				"planet_type":   planet_type,
				"tier":          tier_id,
			})

		_award_planet_info_xp(worker, rpt.get("xp", {}))
		names_produced.append(report_name)

	if not names_produced.is_empty() and _disaster_manager != null:
		_disaster_manager._show_alert(
			"Reports complete: %s" % "  |  ".join(names_produced),
			Color(0.20, 0.90, 0.90))


## Rolls a tier id (1–3) using 30 % random + 70 % worker skill.
func _roll_planet_info_tier(worker: NPC) -> int:
	var wt: Dictionary   = _planet_info_config.get("tier_weights", {})
	var skill_cap: float = float(_planet_info_config.get("skill_cap", 10))

	var rand_score: float = randf() * float(wt.get("random", 0.30))

	var bio_lv: int = 1
	var sci_lv: int = 1
	var eng_lv: int = 1
	if is_instance_valid(worker) and worker.get("skills") != null:
		bio_lv = worker.skills.get_level(SkillComponent.BIOLOGY)
		sci_lv = worker.skills.get_level(SkillComponent.SCIENCE)
		eng_lv = worker.skills.get_level(SkillComponent.ENGINEERING)
	var skill_norm: float  = (bio_lv + sci_lv + eng_lv) / (3.0 * skill_cap)
	var skill_score: float = clampf(skill_norm, 0.0, 1.0) * float(wt.get("skills", 0.70))

	var total: float = minf(rand_score + skill_score, 1.0)

	var tiers: Array = _planet_info_config.get("tiers", [])
	for t: Dictionary in tiers:
		if total >= float(t.get("score_min", 0.0)) and total < float(t.get("score_max", 1.01)):
			return int(t.get("id", 1))
	return 1


func _award_planet_info_xp(worker: NPC, xp_map: Dictionary) -> void:
	if not is_instance_valid(worker) or worker.get("skills") == null:
		return
	var skill_map: Dictionary = {
		"biology":     SkillComponent.BIOLOGY,
		"science":     SkillComponent.SCIENCE,
		"navigation":  SkillComponent.NAVIGATION,
		"engineering": SkillComponent.ENGINEERING,
	}
	for skill_key: String in xp_map:
		if skill_map.has(skill_key):
			worker.skills.add_xp(skill_map[skill_key], int(xp_map[skill_key]))


# ── Officer Computer — surface missions ───────────────────────────────────────

func open_officer_computer() -> void:
	if _in_transit:
		_notify_transit_blocked()
		return
	_oc_panel.populate_missions(crew_npcs, _active_missions)
	_oc_panel.open_tab(1)
	_oc_layer.visible = true
	var p := _get_player()
	if p != null:
		_lock_player_movement(p)


func _launch_mission(selected_crew: Array) -> void:
	if selected_crew.is_empty():
		return
	if _in_transit:
		_notify_transit_blocked()
		return
	var dur_min: float = float(_officer_cfg.get("mission_duration_min", 300.0))
	var dur_max: float = float(_officer_cfg.get("mission_duration_max", 900.0))
	var duration: float = randf_range(dur_min, dur_max)

	var names: Array[String] = []
	for npc in selected_crew:
		if not is_instance_valid(npc):
			continue
		var fsm = npc.ai.get("finite_state_machine") if npc.ai != null else null
		if fsm != null:
			fsm.is_on = false
		npc.visible = false
		names.append(npc.npc_name)

	_active_missions.append({
		"crew":     selected_crew.duplicate(),
		"timer":    duration,
		"duration": duration,
	})

	var shuttle = get_machine("enter_shuttle")
	if shuttle != null:
		shuttle.visible = false
		shuttle.area.monitoring   = false
		shuttle.area.monitorable  = false
	Global.shuttle_on_board = false

	if _oc_panel != null:
		_oc_panel.populate_missions(crew_npcs, _active_missions)

	if _disaster_manager != null:
		_disaster_manager._show_alert(
			"Mission launched — %s" % ", ".join(names),
			Color(0.20, 0.90, 0.90))


func _tick_missions(delta: float) -> void:
	for i: int in range(_active_missions.size() - 1, -1, -1):
		var mission: Dictionary = _active_missions[i]
		mission["timer"] = float(mission["timer"]) - delta * Global.time_scale
		if float(mission["timer"]) <= 0.0:
			_active_missions.remove_at(i)
			_complete_mission(mission)


func _complete_mission(mission: Dictionary) -> void:
	var crew: Array = mission.get("crew", [])
	var planet_type: String = current_planet_information.get("planet_type_name", "UNKNOWN")

	# Shuttle returns first.
	var shuttle = get_machine("enter_shuttle")
	if shuttle != null:
		shuttle.visible = true
		shuttle.area.monitoring  = true
		shuttle.area.monitorable = true
	if _active_missions.is_empty():
		Global.shuttle_on_board = true

	# Return each NPC to the shuttle bay area and unfreeze their AI.
	var return_pos: Vector2 = _mission_return_pos()
	var names: Array[String] = []
	for npc in crew:
		if not is_instance_valid(npc):
			continue
		npc.global_position = return_pos + Vector2(randf_range(-12.0, 12.0), randf_range(-8.0, 8.0))
		npc.visible = true
		var fsm = npc.ai.get("finite_state_machine") if npc.ai != null else null
		if fsm != null:
			fsm.is_on = true
		names.append(npc.npc_name)

	# ── Roll outcomes ─────────────────────────────────────────────────────────
	var bad_events: Array[String] = []

	# Health issues — each crew member rolls independently.
	var hp_chance: float = float(_officer_cfg.get("health_issue_chance", 0.35))
	var hp_min:    float = float(_officer_cfg.get("health_damage_min",   15.0))
	var hp_max:    float = float(_officer_cfg.get("health_damage_max",   45.0))
	for npc in crew:
		if not is_instance_valid(npc):
			continue
		if randf() < hp_chance:
			var dmg: float = randf_range(hp_min, hp_max)
			var v: VitalsComponent = npc.get("vitals")
			if v != null:
				v.take_damage(dmg)
			bad_events.append("%s injured (−%.0f hp)" % [npc.npc_name, dmg])

	# Shuttle / shuttle-bay damage.
	var sd_chance: float = float(_officer_cfg.get("shuttle_damage_chance", 0.20))
	if randf() < sd_chance:
		var sd_min: float = float(_officer_cfg.get("shuttle_damage_min", 0.10))
		var sd_max: float = float(_officer_cfg.get("shuttle_damage_max", 0.25))
		var sd_amt: float = randf_range(sd_min, sd_max)
		Global.room_damage["shuttle_bay"] = minf(
			Global.room_damage.get("shuttle_bay", 0.0) + sd_amt, 1.0)
		_update_damage_btn()
		bad_events.append("Shuttle bay damaged (%.0f%%)" % (Global.room_damage["shuttle_bay"] * 100.0))

	# ── Resources gathered ────────────────────────────────────────────────────
	var minerals: int = crew.size() * int(_officer_cfg.get("mineral_samples_per_crew", 1))
	if minerals > 0:
		var found := false
		for entry: Dictionary in Global.shuttle_inventory:
			if entry.get("id", "") == "mineral_sample" and entry.get("planet_type", "") == planet_type:
				entry["quantity"] = int(entry.get("quantity", 0)) + minerals
				found = true
				break
		if not found:
			Global.shuttle_inventory.append({
				"id": "mineral_sample", "name": "Mineral Sample",
				"category": "RESOURCES", "quantity": minerals, "unit": "units",
				"weight": 2, "value": 80, "container_type": "solid",
				"stackable": true, "planet_type": planet_type,
			})

	if randf() < float(_officer_cfg.get("atmo_sample_chance", 0.50)):
		Global.shuttle_inventory.append({
			"id": "atmospheric_sample", "name": "Atmo Sample [T1]",
			"category": "RESOURCES", "quantity": 1, "unit": "canisters",
			"weight": 1, "value": 90, "container_type": "gas",
			"stackable": false, "tier": 1, "tier_name": "Standard",
			"planet_type": planet_type,
		})

	# ── Alert ─────────────────────────────────────────────────────────────────
	if _disaster_manager != null:
		var msg := "Team returned: %s" % ", ".join(names)
		if not bad_events.is_empty():
			msg += " — " + "  |  ".join(bad_events)
			_disaster_manager._show_alert(msg, Color(1.00, 0.60, 0.15))
		else:
			_disaster_manager._show_alert(msg, Color(0.20, 0.90, 0.90))

	# Refresh panel if still open.
	if _oc_panel != null:
		_oc_panel.populate_missions(crew_npcs, _active_missions)


func _mission_return_pos() -> Vector2:
	var m = get_machine("enter_shuttle")
	if m != null:
		return m.global_position
	return Vector2.ZERO


## Returns the first crew NPC within max_dist of pos, or null.
func _npc_near(pos: Vector2, max_dist: float) -> NPC:
	for npc: NPC in crew_npcs:
		if is_instance_valid(npc) and npc.global_position.distance_to(pos) <= max_dist:
			return npc
	return null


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


# ── Officer Computer UI (combined Damage Control + Mission Control) ────────────

func _create_oc_ui() -> void:
	_oc_layer = CanvasLayer.new()
	_oc_layer.layer = 8
	_oc_layer.visible = false
	add_child(_oc_layer)
	_oc_panel = OfficerComputerPanel.new()
	_oc_layer.add_child(_oc_panel)
	_oc_panel.close_requested.connect(func() -> void:
		_oc_layer.visible = false
		_unlock_player_movement())
	_oc_panel.repair_requested.connect(_on_repair_requested)
	_oc_panel.mission_requested.connect(_launch_mission)


func open_damage_report() -> void:
	_oc_panel.refresh_damage(_repair_tasks)
	_oc_panel.open_tab(0)
	_oc_layer.visible = true
	var p := _get_player()
	if p != null:
		_lock_player_movement(p)


func _on_room_damaged(room_id: String, _hp: float) -> void:
	_spawn_hole(room_id)
	if _oc_layer != null and _oc_layer.visible:
		_oc_panel.refresh_damage(_repair_tasks)
	_update_damage_btn()
	queue_redraw()


# ── Hole hazard management ────────────────────────────────────────────────────

## Spawn a Hole machine at the center of the damaged room (once per room).
func _spawn_hole(room_id: String) -> void:
	if _room_holes.has(room_id):
		return
	if not ROOM_CENTERS.has(room_id):
		return
	var hole_data: Dictionary = {}
	for m in interactable_machines:
		if m.get("name", "") == "Hole":
			hole_data = m
			break
	if hole_data.is_empty():
		return
	var new_machine: Machine = MACHINE.instantiate()
	var sub_texture := AtlasTexture.new()
	sub_texture.atlas  = full_texture
	sub_texture.region = Rect2(hole_data.x_pos, hole_data.y_pos, hole_data.width, hole_data.height)
	add_child(new_machine)
	new_machine.x_pos        = hole_data.x_pos
	new_machine.y_pos        = hole_data.y_pos
	new_machine.width        = hole_data.width
	new_machine.height       = hole_data.height
	new_machine.offset_x     = hole_data.get("offset_x", 0)
	new_machine.offset_y     = hole_data.get("offset_y", 0)
	new_machine.setup_sprite(sub_texture)
	new_machine.action       = hole_data.action
	new_machine.machine_type = hole_data.get("type", "hazard")
	new_machine.machine_name = hole_data.name
	new_machine.actor_limit  = hole_data.get("actor_limit", 4)
	new_machine.set_area(hole_data.area_width, hole_data.area_height,
		hole_data.area_x, hole_data.area_y)
	new_machine.position = ROOM_CENTERS[room_id]
	_room_holes[room_id] = new_machine


## Remove the hole machine for a room that has been fully repaired.
func _remove_hole(room_id: String) -> void:
	if not _room_holes.has(room_id):
		return
	var hole: Machine = _room_holes[room_id]
	if is_instance_valid(hole):
		hole.queue_free()
	_room_holes.erase(room_id)


## Called when the player interacts with a Hole machine.
## Sets the player-repair target so the existing repair tick takes over.
func fix_hole() -> void:
	var player := _get_player()
	if player == null:
		return
	var room_id := _room_of(player as Node2D)
	if room_id.is_empty() or not _room_holes.has(room_id):
		return
	if not Global.room_damage.has(room_id):
		return
	_player_repair_room     = room_id
	_player_repair_notified = true
	var rname = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
		room_id, room_id.replace("_", " ").capitalize())
	if _disaster_manager != null:
		_disaster_manager._show_alert(
			"Repairing %s — stay in place." % rname, Color(0.20, 0.75, 1.00))


# ── Engineer repair system ────────────────────────────────────────────────────

## Called from OfficerComputerPanel when the player presses "Assign Engineer".
func _on_repair_requested(room_id: String) -> void:
	if _repair_tasks.has(room_id) and is_instance_valid(_repair_tasks[room_id]):
		return   # already being repaired

	var eng := _find_idle_engineer()
	if eng == null:
		if _oc_panel != null:
			_oc_panel.refresh_damage(_repair_tasks)
		return

	# Freeze the FSM so the engineer doesn't wander off to eat or work.
	var fsm = eng.ai.get("finite_state_machine") if eng.ai != null else null
	if fsm != null:
		fsm.is_on = false

	var dest: Vector2 = ROOM_CENTERS.get(room_id, Vector2.ZERO)
	eng.move_to(dest)
	_repair_tasks[room_id] = eng

	if _oc_panel != null:
		_oc_panel.refresh_damage(_repair_tasks)


## Find the crew NPC with the highest engineering skill who is not already repairing.
func _find_idle_engineer() -> NPC:
	var busy_npcs: Array = _repair_tasks.values()
	var best:  NPC   = null
	var best_lvl: int = -1
	for npc: NPC in crew_npcs:
		if not is_instance_valid(npc):
			continue
		if busy_npcs.has(npc):
			continue
		var lvl: int = npc.skills.get_level(SkillComponent.ENGINEERING) \
			if npc.skills != null else 0
		if lvl > best_lvl:
			best_lvl = lvl
			best     = npc
	return best


## Tick all active repair tasks. Engineers must be inside the damaged room to repair it.
func _tick_repairs(delta: float) -> void:
	if _repair_tasks.is_empty():
		return

	var completed: Array[String] = []

	for room_id: String in _repair_tasks:
		var npc: NPC = _repair_tasks[room_id]
		if not is_instance_valid(npc):
			completed.append(room_id)
			continue

		if _room_of(npc) != room_id:
			continue   # still walking there

		# Engineer is on-site — reduce damage proportional to engineering skill.
		var eng_lvl: int = npc.skills.get_level(SkillComponent.ENGINEERING) \
			if npc.skills != null else 1
		var rate := 0.008 + eng_lvl * 0.003   # ~0.011 @ lvl 1, ~0.038 @ lvl 10
		var prev = Global.room_damage.get(room_id, 0.0)
		var next := maxf(0.0, prev - rate * delta)
		if next <= 0.0:
			Global.room_damage.erase(room_id)
			completed.append(room_id)
			_complete_repair(npc, room_id)
		else:
			Global.room_damage[room_id] = next

	for room_id: String in completed:
		_repair_tasks.erase(room_id)

	if not completed.is_empty():
		if _oc_panel != null and _oc_layer != null and _oc_layer.visible:
			_oc_panel.refresh_damage(_repair_tasks)
		queue_redraw()


func _complete_repair(npc: NPC, room_id: String) -> void:
	_remove_hole(room_id)
	_restore_room_oxygen(room_id)
	# Thaw the NPC's FSM so they go back to normal duties.
	var fsm = npc.ai.get("finite_state_machine") if npc.ai != null else null
	if fsm != null:
		fsm.is_on = true

	var room_name: String = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
		room_id, room_id.replace("_", " ").capitalize())
	if _disaster_manager != null:
		_disaster_manager._show_alert(
			"%s — Repairs complete." % room_name, Color(0.20, 1.00, 0.40))
	_update_damage_btn()


## Player stands still in a damaged room → repairs it. Moving interrupts the repair.
func _tick_player_repair(delta: float) -> void:
	if Global.room_damage.is_empty():
		_player_repair_room = ""
		_player_repair_notified = false
		return

	var player := _get_player()
	if player == null:
		return

	var player_pos: Vector2 = player.global_position
	var moved: bool = player_pos.distance_to(_player_repair_last_pos) > 0.5
	_player_repair_last_pos = player_pos

	# Which damaged room is the player standing in?
	var in_room := _room_of(player as Node2D)
	if not Global.room_damage.has(in_room) or Global.room_damage.get(in_room, 0.0) <= 0.0:
		in_room = ""

	# Stop repairing if player moved or left the damaged room
	if moved or in_room.is_empty():
		if not _player_repair_room.is_empty() and moved:
			var rname = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
				_player_repair_room, _player_repair_room.replace("_", " ").capitalize())
			if _disaster_manager != null:
				_disaster_manager._show_alert(
					"Repair interrupted — %s." % rname, Color(1.0, 0.65, 0.20))
		_player_repair_room = ""
		_player_repair_notified = false
		return

	# Switched to a different damaged room
	if _player_repair_room != in_room:
		_player_repair_room = in_room
		_player_repair_notified = false

	# Notify player once when they start repairing
	if not _player_repair_notified:
		_player_repair_notified = true
		var rname = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
			in_room, in_room.replace("_", " ").capitalize())
		if _disaster_manager != null:
			_disaster_manager._show_alert(
				"Repairing %s — stay in place." % rname, Color(0.20, 0.75, 1.00))

	# Repair rate scales with engineering skill (inverse time relationship)
	var player_skills = player.get("skills")
	var eng_lvl: int = player_skills.get_level(SkillComponent.ENGINEERING) \
		if player_skills != null else 1
	var rate: float = 0.005 + eng_lvl * 0.002  # 0.007/s at lvl 1 → 0.025/s at lvl 10
	var prev: float = Global.room_damage.get(in_room, 0.0)
	var next: float = maxf(0.0, prev - rate * delta * Global.time_scale)

	if next <= 0.0:
		Global.room_damage.erase(in_room)
		_remove_hole(in_room)
		_restore_room_oxygen(in_room)
		var rname = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
			in_room, in_room.replace("_", " ").capitalize())
		if _disaster_manager != null:
			_disaster_manager._show_alert(
				"%s — Repairs complete." % rname, Color(0.20, 1.00, 0.40))
		if player_skills != null:
			player_skills.add_xp(SkillComponent.ENGINEERING, 5)
		_player_repair_room = ""
		_player_repair_notified = false
		_update_damage_btn()
		queue_redraw()
	else:
		Global.room_damage[in_room] = next


# ── Hull damage indicators (world-space draw) ─────────────────────────────────

func _draw() -> void:
	if Global.room_damage.is_empty():
		return
	var pulse := 0.5 + 0.5 * sin(_dmg_pulse)
	for room_id: String in Global.room_damage:
		var hp: float = Global.room_damage.get(room_id, 0.0)
		if hp <= 0.0:
			continue
		var pos: Vector2 = ROOM_CENTERS.get(room_id, Vector2.ZERO)
		if pos == Vector2.ZERO:
			continue
		var r := 3.5 + hp * 2.5
		# Pulsing red core
		draw_circle(pos, r, Color(1.0, 0.15, 0.05, (0.55 + 0.35 * pulse) * hp))
		# Orange halo ring
		draw_arc(pos, r + 2.5, 0.0, TAU, 14,
			Color(1.0, 0.50, 0.10, 0.55 * pulse * hp), 1.5)
		# Repairing indicator — draw a small green dot alongside
		if _repair_tasks.has(room_id) and is_instance_valid(_repair_tasks[room_id]):
			draw_circle(pos + Vector2(r + 4.0, 0.0), 2.0,
				Color(0.20, 1.00, 0.40, 0.85))


func _on_music_control_timeout() -> void:
	
	
	audio_stream_player_2d.stream = load("res://assets/music/planet_surface.ogg")
	audio_stream_player_2d.play()
	music_control.wait_time = 80 + randf_range(10, 80)
	music_control.start()
	
	
