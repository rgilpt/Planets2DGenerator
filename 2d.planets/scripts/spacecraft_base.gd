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
var _cooking_layer: CanvasLayer = null
var _cooking_panel: LabPanel    = null
var _printer_layer: CanvasLayer = null
var _printer_panel: LabPanel    = null
var _smelter_layer: CanvasLayer = null
var _smelter_panel: LabPanel    = null
var _electronics_layer: CanvasLayer = null
var _electronics_panel: LabPanel    = null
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

var _water_layer: CanvasLayer       = null
var _water_overlay: OpenWaterOverlay = null

var _room_labels: RoomLabels = null

var _hydroponics_soil: HydroponicsSoil = null
const _PLANT_SCENE := preload("res://scenes/plant.tscn")

## Harvested crop item id → the seed item saved from it (see items.json —
## "Corn Seeds" etc. each bake in a "plant_type" field matching the id here).
const CROP_TO_SEED := {
	"corn":             "corn_seeds",
	"carrot":           "carrot_seeds",
	"cabbage":          "cabbage_seeds",
	"potato":           "potato_seeds",
	"nightshade_berry": "nightshade_berry_seeds",
}

## Maps a surveyed ore's display name (data/planet_resources.json) to one of
## the 3D Printer's registered raw-ore items (items.json's "Raw ores"
## section) — several survey entries across different planet types describe
## the same underlying material under different names. Anything not listed
## here still falls back to a generic "Ore Sample" trade good — see
## _grant_mission_reward()'s "ore" case.
const ORE_SURVEY_TO_ITEM := {
	"Iron Ore":              "iron_ore",
	"Iron Oxide":            "iron_ore",
	"Magnetite":             "iron_ore",
	"Hematite":              "iron_ore",
	"Frozen Iron Dust":      "iron_ore",
	"Iron-Nickel Fragments": "iron_ore",
	"Copper Ore":            "copper_ore",
	"Copper Veins":          "copper_ore",
	"Titanium Deposits":     "titanium_ore",
	"Silica Sand":           "silica_sand",
}

var _eva_panel_layer: CanvasLayer = null

## Distance from interactable before overlay auto-closes
const INTERACTABLE_MAX_DISTANCE = 50.0
var _player_ref: Node = null

## Track the currently active interactable and its overlay
var _active_interactable_pos: Vector2 = Vector2.ZERO
var _has_active_overlay: bool = false

## Active repair assignments: room_id → NPC currently repairing it.
var _repair_tasks: Dictionary = {}

## Repair Kit health spent so far on the current job, per active engineer
## task (room_id → float). Mirrors _player_repair_kit_spent below — see
## _consume_repair_kit().
var _repair_kit_spent: Dictionary = {}

## Spawned hazard Hole machines: room_id → Machine node.
var _room_holes: Dictionary = {}

## Player repair state — tracks which room the player is fixing and their last position.
var _player_repair_room: String = ""
var _player_repair_last_pos: Vector2 = Vector2(-9999.0, -9999.0)
var _player_repair_notified: bool = false

## Repair Kit health spent so far on the player's current job (persists
## across interruptions — a partially-used kit stays partially used) and
## whether the "no Repair Kit" warning has already been shown this stint.
var _player_repair_kit_spent: float = 0.0
var _player_repair_kit_warned: bool = false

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
	"hydroponics_bay": Vector2(  -4, -35),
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

## Mood gained per second while the player stands inside the hydroponics
## bay — being around living plants is calming. Loaded from balance.json.
var HYDROPONICS_MOOD_RATE: float = 0.1

## Health gained per second for any crew member standing in the medical bay
## — passive resting, doubled while a medic is also aboard. Loaded from
## balance.json. NPCs have no "go use the Medical Bed" behaviour yet (that's
## planned NPC-AI work, not implemented here) — this is their only medical
## bay benefit until then; the player still gets the stronger, explicit
## Medical Bed action (sleep_in_medical_bed()) above.
var MEDICAL_BAY_HEAL_RATE: float = 0.3
var MEDICAL_BAY_MEDIC_MULTIPLIER: float = 2.0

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
	_create_water_ui()
	_create_room_labels()
	_create_hydroponics_soil()
	_restore_hydroponics_plants()
	_start_disaster_manager()
	_setup_room_oxygen_visuals()
	HYDROPONICS_BASE_INTERVAL    = Global.bget("hydroponics", "base_interval", HYDROPONICS_BASE_INTERVAL)
	HYDROPONICS_MOOD_RATE        = Global.bget("mood", "hydroponics_mood_rate", HYDROPONICS_MOOD_RATE)
	MEDICAL_BAY_HEAL_RATE        = Global.bget("vitals", "medical_bay_heal_rate",        MEDICAL_BAY_HEAL_RATE)
	MEDICAL_BAY_MEDIC_MULTIPLIER = Global.bget("vitals", "medical_bay_medic_multiplier", MEDICAL_BAY_MEDIC_MULTIPLIER)
	_transit_seconds_per_au      = Global.bget("travel", "seconds_per_au",    _transit_seconds_per_au)
	_planet_info_config         = Global.balance.get("planet_information_computer", {})
	PLANET_INFO_GENERATION_TIME = float(_planet_info_config.get("generation_time", PLANET_INFO_GENERATION_TIME))
	LAB_REPORT_GENERATION_TIME  = Global.bget("labs", "auto_report_generation_time", LAB_REPORT_GENERATION_TIME)
	_officer_cfg                = Global.balance.get("officer_computer", {})
	solar_system_viewer.travel_requested.connect(_on_travel_requested)
	_last_system_seed = Global.system_seed
	
	randomize()
	audio_stream_player_2d.bus = "Music"
	audio_stream_player_2d.play()
	#var sci_paper:SciencePaper2D = SCIENCE_ELEMENT.instantiate()
	#self.add_child(sci_paper)
	##await get_tree().process_frame
	#sci_paper.create_tier_science_type_value(3,3,false)
	#sci_paper.scale = Vector2(.3, .3)
	#sci_paper.rotate(randf_range(0,2*PI))
	
	#animated_sprite_2d.play("water_start")
	await get_tree().process_frame
	var water_control = _find_water_control()
	if water_control:
		# Jump straight to the correct steady-state animation on load — the
		# water_on/water_off signals only fire on a future toggle, not when
		# the state is silently restored from a save (Global.water_active).
		animated_sprite_2d.play("water_on" if water_control.water_active else "water_off")
		water_control.water_on.connect(_on_water_activated)
		water_control.water_off.connect(_on_water_deactivated)
	else:
		animated_sprite_2d.play("water_off")

	# Find and cache player reference
	var player_group = get_tree().get_nodes_in_group("Player")
	if player_group.size() > 0:
		_player_ref = player_group[0]
		_player_ref.actions.set_context(ActionComponent.Context.SPACECRAFT)
		_player_ref.actions.register_handler("hoe", _use_hoe)
		_player_ref.actions.register_handler("seeds_container", _use_seeds_container)
		for seed_id: String in CROP_TO_SEED.values():
			_player_ref.actions.register_handler(seed_id, _use_seeds_container)
		for crop_id: String in CROP_TO_SEED:
			_player_ref.actions.register_handler(crop_id, _use_crop_for_seeds)
		if not _player_ref.item_placed_on_world.is_connected(_on_item_placed_on_world):
			_player_ref.item_placed_on_world.connect(_on_item_placed_on_world)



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
	_tick_lab_auto_production(delta)
	_tick_missions(delta)
	_tick_room_oxygen(delta)
	_check_room_oxygen_hazard(delta)
	_tick_hydroponics_mood(delta)
	_tick_medical_bay_healing(delta)
	_tick_cargo_proximity()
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
		
	# Auto-close any overlay if player moves too far from the interactable
	if _has_active_overlay and _player_ref != null:
		var distance = _player_ref.global_position.distance_to(_active_interactable_pos)
		if distance > INTERACTABLE_MAX_DISTANCE:
			_close_all_overlays()
			_has_active_overlay = false
			print("[Spacecraft] Auto-closed overlay (distance: %.1f)" % distance)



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
		if m.action == "eat_food":
			new_machine.tooltip_fn = Callable(self, "_eating_chair_tooltip")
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
		# Pinned to the left rather than centered — the warp/cryo/hull cluster
		# (_build_time_warp_hud) is independently centered on screen, and both
		# used to collide there ("IN TRANSIT" under "REAL TIME", ETA under
		# CRYO ON). Left-anchoring keeps transit status entirely clear of it.
		sty.content_margin_left = 16.0
		panel.add_theme_stylebox_override("panel", sty)
		_transit_layer.add_child(panel)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 14)
		hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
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
	if _in_transit:
		_notify_transit_blocked()
		return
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
	# Save vitals, personal inventory and skills before leaving — the player
	# node is destroyed with this scene, so anything not flushed to Global is
	# lost (this is what was wiping the player's inventory and skills on
	# save/load too, since SaveManager just persists whatever's currently in
	# Global.player_inventory / Global.player_skills).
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


## Called by an NPC's own death handler (npc.gd's _on_stat_depleted) when
## its health reaches 0. Removes every reference to the dead NPC — crew
## roster, repair assignment, the master Global.crew manifest, the player's
## carry-team — shows the same red alert banner disasters use, then frees
## the body after a short pause.
func on_npc_died(npc: NPC) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	var died_name: String = npc.npc_name

	crew_npcs.erase(npc)
	for room_id: String in _repair_tasks.keys():
		if _repair_tasks[room_id] == npc:
			_repair_tasks.erase(room_id)
	Global.remove_crew_member(npc.npc_id)

	var player := _get_player()
	if player != null and player.has_method("remove_from_team"):
		player.remove_from_team(npc)

	if _disaster_manager != null:
		_disaster_manager._show_alert("%s has died." % died_name, UITheme.COLOR_DANGER)

	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(npc):
		npc.queue_free()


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
		or (_printer_layer        != null and _printer_layer.visible) \
		or (_smelter_layer        != null and _smelter_layer.visible) \
		or (_electronics_layer    != null and _electronics_layer.visible) \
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

	var ration := _consume_food_ration()
	if ration.is_empty():
		_have_drink_player(vitals)
		return

	var meal := _get_meal_values()
	meal.food += float(ration.get("food_bonus", 0.0))
	meal.mood += float(ration.get("mood_bonus", 0.0))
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

	var ration := _consume_food_ration()
	if ration.is_empty():
		_have_drink_npc(npc)   # no rations — drink instead
		return

	var meal := _get_meal_values()
	npc.vitals.eat(meal.food + float(ration.get("food_bonus", 0.0)),
		meal.mood + float(ration.get("mood_bonus", 0.0)))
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


## Machine.tooltip_fn for EatingChair — live Food Rations count in ship storage.
func _eating_chair_tooltip() -> String:
	return "Eating Chair: %d rations" % _food_ration_count()


## Sums every "Food Rations" stack in ship storage, any quality tier — same
## name-matching convention as _consume_food_ration() below.
func _food_ration_count() -> int:
	var total := 0
	for entry: Dictionary in Global.ship_storage:
		var name: String = entry.get("name", "")
		if name == "Food Rations" or name.begins_with("Food Rations ("):
			total += int(entry.get("quantity", 0))
	return total


## Removes one Food Rations unit from ship_storage — any quality tier,
## preferring the best available first (see spacecraft_base.gd's
## _make_cooked_rations(): Cooking Station output is named e.g.
## "Food Rations (Good)" so different tiers stack separately rather than
## merging into plain stock and losing their bonus).
## Returns {} if storage has none, otherwise {food_bonus, mood_bonus} to
## add on top of the ambient _get_meal_values() result — plain default-
## stock rations have no quality fields, so both default to 0.0.
func _consume_food_ration() -> Dictionary:
	var best_i := -1
	var best_score := -1.0
	for i in range(Global.ship_storage.size()):
		var entry: Dictionary = Global.ship_storage[i]
		var name: String = entry.get("name", "")
		if name != "Food Rations" and not name.begins_with("Food Rations ("):
			continue
		if int(entry.get("quantity", 0)) <= 0:
			continue
		var score: float = float(entry.get("quality_score", 0.0))
		if score > best_score:
			best_score = score
			best_i = i

	if best_i < 0:
		return {}

	var entry: Dictionary = Global.ship_storage[best_i]
	var bonus := {
		"food_bonus": float(entry.get("food_bonus", 0.0)),
		"mood_bonus": float(entry.get("mood_bonus", 0.0)),
	}
	var qty: int = int(entry.get("quantity", 0))
	if qty <= 1:
		Global.ship_storage.remove_at(best_i)
	else:
		entry["quantity"] = qty - 1
	return bonus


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
	if not Global.player_skills.is_empty():
		var sk: SkillComponent = p.get("skills")
		if sk != null:
			sk.deserialize(Global.player_skills)
	var inv: InventoryComponent = p.get("inventory")
	if inv != null:
		inv.deserialize(Global.player_inventory)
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
		_science_panel.report_types = _science_analyser_report_types()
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
	_set_active_interactable(Vector2(18, 14))  # Science Analyser position


func _create_water_ui() -> void:
	var water_control = preload("res://scenes/open_water_control.tscn").instantiate()
	water_control.position = Vector2(-4, -16)
	add_child(water_control)
	print("[Spacecraft] Water control initialized")


func _create_hydroponics_soil() -> void:
	_hydroponics_soil = HydroponicsSoil.new()
	# Tile grid resolution — override here, or change the defaults directly
	# on tile_width/tile_height in hydroponics_soil.gd. Must match
	# assets/hydroponics_soil.png's layout (two tiles side by side, each
	# tile_width × tile_height) — see the comment at the top of that script.
	_hydroponics_soil.tile_width = 4
	_hydroponics_soil.tile_height = 4
	# Matches the "Spacecraft" background sprite's own z_index (-1, see
	# spacecraft_base.tscn). Added to the tree after it, so it draws on top
	# of the background at that same layer while staying under characters
	# (default z_index 0) — a lower value (e.g. -10) rendered completely
	# invisible, hidden behind the opaque background art.
	_hydroponics_soil.z_index = -1
	add_child(_hydroponics_soil)


## Recreates every Plant listed in Global.hydroponics_plants — the Plant
## nodes (like HydroponicsSoil itself) are destroyed along with the rest of
## this scene on every reload (e.g. a trip to the surface). Growth continues
## seamlessly because each plant's life_time is computed from a
## play_time_seconds anchor rather than a local timer that would simply
## reset — see plant.gd's restore_state() and the Global.hydroponics_plants
## doc comment.
func _restore_hydroponics_plants() -> void:
	for entry: Dictionary in Global.hydroponics_plants.duplicate():
		var plant := _PLANT_SCENE.instantiate()
		plant.restore_state(entry)
		var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
		plant.position = _hydroponics_soil.map_to_local(cell)
		add_child(plant)


## Keeps the player's near_shuttle / near_ship_storage flags current while
## aboard ship. near_shuttle is also set on the surface by shuttle.gd's
## Area2D (that flag doubles as "the Shuttle Hold column in the HUD's
## Inventory tab is worth showing" — see player_hud_panel.gd — so being near
## either the ship's Shuttle machine or its Ship Storage machine should
## count here too, matching how being near the surface shuttle prop does).
func _tick_cargo_proximity() -> void:
	if _player_ref == null:
		return
	var pos: Vector2 = _player_ref.global_position

	var shuttle_machine = get_machine("enter_shuttle")
	_player_ref.set("near_shuttle", shuttle_machine != null \
		and pos.distance_to(shuttle_machine.global_position) <= INTERACTABLE_MAX_DISTANCE)

	var storage_machine = get_machine("open_ship_storage")
	_player_ref.set("near_ship_storage", storage_machine != null \
		and pos.distance_to(storage_machine.global_position) <= INTERACTABLE_MAX_DISTANCE)


## Slowly restores mood while the player is standing inside the hydroponics
## bay (HydroponicsSoil.bounds) — being around living plants is calming.
func _tick_hydroponics_mood(delta: float) -> void:
	if _hydroponics_soil == null or _player_ref == null:
		return
	if not _hydroponics_soil.bounds.has_point(_player_ref.global_position):
		return
	var vitals: VitalsComponent = _player_ref.get("vitals")
	if vitals != null:
		vitals.restore_mood(HYDROPONICS_MOOD_RATE * delta * Global.time_scale)


## Slowly restores health for any crew member standing in the medical bay —
## passive resting, no explicit Medical Bed interaction required. Doubled
## while a medic is aboard (anywhere on the ship, not just present in the room).
func _tick_medical_bay_healing(delta: float) -> void:
	if crew_npcs.is_empty():
		return
	var has_medic: bool = crew_npcs.any(func(n: NPC) -> bool:
		return is_instance_valid(n) and n.role.to_lower().contains("medic"))
	var rate: float = MEDICAL_BAY_HEAL_RATE * (MEDICAL_BAY_MEDIC_MULTIPLIER if has_medic else 1.0)
	for npc: NPC in crew_npcs:
		if not is_instance_valid(npc) or npc.vitals == null:
			continue
		if npc.vitals.health >= VitalsComponent.MAX_HEALTH:
			continue
		if _room_of(npc) != "medical_bay":
			continue
		npc.vitals.heal(rate * delta * Global.time_scale)


## "hoe" item handler — tills the ground under the player, indoors only
## inside the hydroponics bay (HydroponicsSoil.bounds).
## Food cost of a single till — tilling is manual labour.
const HOE_FOOD_COST := 2.0

func _use_hoe(_item: Dictionary) -> void:
	if _hydroponics_soil == null or _player_ref == null:
		return
	var pos: Vector2 = _player_ref.global_position
	if _hydroponics_soil.till_at(pos):
		var vitals: VitalsComponent = _player_ref.get("vitals")
		if vitals != null:
			vitals.eat(-HOE_FOOD_COST)
		print("[Hoe] Soil tilled.")
	else:
		print("[Hoe] Nothing to till here — you need to be in the hydroponics bay.")
		print("[Hoe] Player position: (%.1f, %.1f)" % [pos.x, pos.y])
		print("[Hoe] Hydroponics bay bounds: %s (room center per spacecraft_rooms.json: %s)" \
			% [_hydroponics_soil.bounds, ROOM_CENTERS.get("hydroponics_bay", "?")])


## "seeds_container" item handler — plants one seed on the tilled cell under
## the player, consuming 1 unit of the container's inventory quantity (a
## container holding 10 seeds is just 10 units of this item — the same
## mechanic every other stackable resource in this game already uses, no
## separate per-instance charge count needed).
func _use_seeds_container(item: Dictionary) -> void:
	if _hydroponics_soil == null or _player_ref == null:
		return
	var pos: Vector2 = _player_ref.global_position
	if not _hydroponics_soil.is_tilled_at(pos):
		print("[Seeds Container] Needs tilled soil — work the ground with a Hoe first.")
		return
	if Plant.too_close_to_existing(pos, get_tree()):
		print("[Seeds Container] Something's already growing there — move to open ground.")
		return

	var inv: InventoryComponent = _player_ref.get("inventory")
	if inv == null or not inv.remove_item(item.get("name", "Seeds Container"), 1):
		return

	var plant := _PLANT_SCENE.instantiate()
	var requested_type: String = item.get("plant_type", "")
	plant.plant_type = requested_type if not requested_type.is_empty() else Plant.random_starter_type()
	plant.position = pos
	add_child(plant)
	print("[Seeds Container] Planted %s." % plant.plant_type)


## Crop item handler (corn, carrot, cabbage, potato, nightshade_berry) —
## equip a harvested crop to a hand slot and press [E] to convert 1 unit of
## it into 1 seed of the matching species (see CROP_TO_SEED), closing the
## harvest → save seeds → replant loop. Crops are RESOURCES, not EQUIPMENT,
## so drag-to-hand won't accept them (see player.gd's _HandSlot) — equip via
## double-click in the inventory panel instead, same as any other item.
func _use_crop_for_seeds(item: Dictionary) -> void:
	var crop_id: String = item.get("id", "")
	if not CROP_TO_SEED.has(crop_id) or _player_ref == null:
		return
	var inv: InventoryComponent = _player_ref.get("inventory")
	if inv == null or not inv.remove_item(item.get("name", ""), 1):
		return

	var seed_id: String = CROP_TO_SEED[crop_id]
	var db: Variant = Global.get_item(seed_id)
	if db == null:
		return
	var seed_item: Dictionary = (db as Dictionary).duplicate()
	seed_item["quantity"] = 1
	inv.add_item(seed_item)
	print("[Farming] Saved 1 %s." % db.get("name", seed_id))


## Indoor counterpart to world.gd's _plant_seed(): sows a Plant on tilled
## hydroponics soil when a "seed" item is dropped inside spacecraft_base.
func _on_item_placed_on_world(item: Dictionary, world_pos: Vector2) -> void:
	var db: Variant = Global.get_item(item.get("id", ""))
	if db == null:
		for e in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db = e
				break
	if db == null or not (db.get("tags", []) as Array).has("seed"):
		return
	if _hydroponics_soil == null or not _hydroponics_soil.is_tilled_at(world_pos):
		print("[Plant Seeds] Needs tilled soil — work the ground with a Hoe first.")
		return
	if Plant.too_close_to_existing(world_pos, get_tree()):
		print("[Plant Seeds] Something's already growing there — move to open ground.")
		return

	var plant := _PLANT_SCENE.instantiate()
	var requested_type: String = item.get("plant_type", "")
	plant.plant_type = requested_type if not requested_type.is_empty() else Plant.random_starter_type()
	plant.world = self
	plant.position = world_pos
	add_child(plant)
	print("[%s] Sown in the hydroponics bay." % db.get("name", "?"))


func _create_room_labels() -> void:
	_room_labels = RoomLabels.new()
	add_child(_room_labels)

	# Add button to toggle room labels (bottom-right corner)
	var label_btn = Button.new()
	label_btn.text = "Rooms"
	label_btn.custom_minimum_size = Vector2(60, 28)
	label_btn.anchor_left = 1.0
	label_btn.anchor_top = 1.0
	label_btn.anchor_right = 1.0
	label_btn.anchor_bottom = 1.0
	label_btn.offset_left = -70
	label_btn.offset_top = -36
	label_btn.offset_right = -8
	label_btn.offset_bottom = -8
	label_btn.pressed.connect(func() -> void: _room_labels.toggle_labels())

	var ui_layer = CanvasLayer.new()
	ui_layer.layer = 20
	add_child(ui_layer)
	ui_layer.add_child(label_btn)


func open_water_control() -> void:
	if _water_layer == null:
		# Create water control if it doesn't exist
		var water_control = _find_water_control()
		if water_control == null:
			water_control = preload("res://scenes/open_water_control.tscn").instantiate()
			water_control.position = Vector2(-4, -16)
			add_child(water_control)

		# Create and show overlay
		_water_layer = CanvasLayer.new()
		_water_layer.layer = 8
		_water_layer.visible = true
		add_child(_water_layer)
		_water_overlay = OpenWaterOverlay.new()
		_water_overlay.set_water_control(water_control)
		_water_layer.add_child(_water_overlay)
		_set_active_interactable(water_control.global_position)
	else:
		_water_layer.visible = !_water_layer.visible
		if _water_layer.visible:
			var water_control = _find_water_control()
			if water_control:
				_set_active_interactable(water_control.global_position)


func _set_active_interactable(interactable_pos: Vector2) -> void:
	_active_interactable_pos = interactable_pos
	_has_active_overlay = true


func _close_all_overlays() -> void:
	# Close all open overlays
	if _water_layer != null:
		_water_layer.visible = false
	if _science_layer != null:
		_science_layer.visible = false
	if _biotech_layer != null:
		_biotech_layer.visible = false
	if _research_layer != null:
		_research_layer.visible = false
	if _sleep_layer != null:
		_sleep_layer.visible = false
	if _eat_layer != null:
		_eat_layer.visible = false
	if _cryo_layer != null:
		_cryo_layer.visible = false
	if _oc_layer != null:
		_oc_layer.visible = false
	if _briefing_layer != null:
		_briefing_layer.visible = false


func _find_water_control() -> OpenWaterControl:
	# Search all nodes in the tree for a water control
	for node in get_tree().get_nodes_in_group("WaterControl"):
		if node is OpenWaterControl:
			return node
	return null


## Electronics Station — fabricates middle-tier electronic components from
## Smelter output (Copper Wire, Silicon Wafer, Capacitor, Circuit Board,
## Sensor Coil, Battery Cell, Microchip) and assembles those into finished
## items (Electronic Components, Repair Parts, Neural Interface Chip) — see
## data/electronics_recipes.json. Reuses LabPanel's conversion_recipes
## system, same as the Smelter and 3D Printer above.
func open_electronics() -> void:
	if _electronics_layer == null:
		_electronics_layer = CanvasLayer.new()
		_electronics_layer.layer = 8
		add_child(_electronics_layer)
		_electronics_panel = LabPanel.new()
		_electronics_panel.lab_name = "Electronics Station"
		_electronics_panel.conversion_recipes = _build_electronics_recipes()
		_electronics_panel.close_requested.connect(func() -> void: _electronics_layer.visible = false)
		_electronics_layer.add_child(_electronics_panel)
	else:
		_electronics_panel.conversion_recipes = _build_electronics_recipes()
	_electronics_panel.populate()
	_electronics_layer.visible = true


## Same formula/floor as the Smelter's/3D Printer's duration functions.
func _electronics_duration_seconds(base_seconds: float) -> float:
	var player := _get_player()
	var eng_lvl: int = player.skills.get_level(SkillComponent.ENGINEERING) \
		if player != null and player.skills != null else 0
	var proficiency: float = clampf(float(eng_lvl) / 5.0, 0.0, 1.0)
	return base_seconds * (1.5 - proficiency)


func _build_electronics_recipes() -> Array:
	var recipes: Array = []
	for er: Dictionary in Global.electronics_recipes:
		var item_id: String = er.get("item_id", "")
		var item_db: Variant = Global.get_item(item_id)
		if item_db == null:
			continue
		var item_dict: Dictionary = item_db as Dictionary

		var materials: Array = []
		var input_names: Array = []
		for m: Dictionary in (er.get("materials", []) as Array):
			var mat_db: Variant = Global.get_item(m.get("item", ""))
			var mat_name: String = (mat_db as Dictionary).get("name", m.get("item", "")) if mat_db != null else m.get("item", "")
			var qty: int = int(m.get("qty", 1))
			materials.append({"name": mat_name, "qty": qty})
			for i in range(qty):
				input_names.append(mat_name)

		var base_seconds: float = float(er.get("craft_time", 25.0))
		recipes.append({
			"id": er.get("id", "fab_%s" % item_id),
			"name": "Fabricate %s" % item_dict.get("name", item_id.capitalize()),
			"materials": materials,
			"input_names": input_names,
			"tech_required": er.get("tech_required", ""),
			"output_item": item_dict,
			"output_quantity": 1,
			"output_to": "player",
			"duration_fn": func() -> float: return _electronics_duration_seconds(base_seconds),
			"xp_map": er.get("xp", {"engineering": 4}),
			"short_desc": item_dict.get("description", ""),
		})
	return recipes


func open_biotech() -> void:
	if _biotech_layer == null:
		_biotech_layer = CanvasLayer.new()
		_biotech_layer.layer = 8
		add_child(_biotech_layer)
		_biotech_panel = LabPanel.new()
		_biotech_panel.lab_name = "Biotech Lab"
		_biotech_panel.report_types = _biotech_report_types()
		_biotech_panel.conversion_recipes = _build_seed_conversion_recipes()
		_biotech_panel.close_requested.connect(func() -> void: _biotech_layer.visible = false)
		_biotech_layer.add_child(_biotech_panel)
	_biotech_panel.populate()
	_biotech_layer.visible = true


## Biotech "convert produce into seeds" recipes — one per crop in
## CROP_TO_SEED. Output is a properly-typed Seeds Container: the crop's
## plant_type is baked into both the item's plant_type field and its name
## (see Global.display_name_for_item), same as ship_storage_panel.gd's
## unpacking logic, so different species stack separately instead of
## merging under one generic "Seeds Container" name and losing their type.
func _build_seed_conversion_recipes() -> Array:
	var recipes: Array = []
	var container_db: Variant = Global.get_item("seeds_container")
	if container_db == null:
		return recipes
	var seed_count: int = maxi(int(container_db.get("seed_count", 10)), 1)

	for crop_id: String in CROP_TO_SEED:
		var crop_db: Variant = Global.get_item(crop_id)
		if crop_db == null:
			continue
		var crop_name: String = crop_db.get("name", crop_id.capitalize())

		var output_item: Dictionary = (container_db as Dictionary).duplicate()
		output_item["plant_type"] = crop_id
		output_item["name"] = Global.display_name_for_item(output_item)
		# Weight is per-container in the DB; a full container's worth of
		# charges should total that same weight, not charges × full weight
		# (matches ship_storage_panel.gd's unpacking convention).
		output_item["weight"] = float(container_db.get("weight", 1)) / float(seed_count)

		recipes.append({
			"id": "seeds_from_%s" % crop_id,
			"name": "%s → Seeds" % crop_name,
			"input_id": crop_id,
			"input_name": crop_name,
			"output_item": output_item,
			"output_quantity": seed_count,
			"skill": "biology",
			"xp": 4,
			"short_desc": "Extract %d plantable seeds from %s." % [seed_count, crop_name],
		})
	return recipes


## Cooking Station — converts 1 harvested crop into 1 Food Rations. Reuses
## LabPanel's conversion_recipes system (same as Biotech's seed conversion)
## but sends the result to ship storage instead of the player's own bag,
## and computes it dynamically (output_item_fn) since quality depends on
## the player's cooking skill, which can change between visits.
## Matches interactables.json's CookingStation entry — "action": "cook_food"
## is called by the Machine dispatch as a literal method name (see
## player.gd's _trigger_interact()), so this must be named exactly that,
## unlike the open_* convention used elsewhere.
func cook_food() -> void:
	if _cooking_layer == null:
		_cooking_layer = CanvasLayer.new()
		_cooking_layer.layer = 8
		add_child(_cooking_layer)
		_cooking_panel = LabPanel.new()
		_cooking_panel.lab_name = "Cooking Station"
		_cooking_panel.conversion_recipes = _build_cooking_recipes()
		_cooking_panel.mix_config = _build_mix_config()
		_cooking_panel.close_requested.connect(func() -> void: _cooking_layer.visible = false)
		_cooking_layer.add_child(_cooking_panel)
	else:
		_cooking_panel.conversion_recipes = _build_cooking_recipes()
		_cooking_panel.mix_config = _build_mix_config()
	_cooking_panel.populate()
	_cooking_layer.visible = true


## Cooking Station recipes — one per crop in CROP_TO_SEED. Quality is
## resolved at the moment of cooking (see _make_cooked_rations()), not when
## this list is built, so a mid-session skill-up is reflected immediately.
func _build_cooking_recipes() -> Array:
	var recipes: Array = []
	var rations_db: Variant = Global.get_item("food_rations")
	if rations_db == null:
		return recipes

	for crop_id: String in CROP_TO_SEED:
		var crop_db: Variant = Global.get_item(crop_id)
		if crop_db == null:
			continue
		var crop_name: String = crop_db.get("name", crop_id.capitalize())

		recipes.append({
			"id": "cook_%s" % crop_id,
			"name": "Cook %s" % crop_name,
			"input_id": crop_id,
			"input_name": crop_name,
			"output_item_fn": func() -> Dictionary: return _make_cooked_rations([crop_id], rations_db as Dictionary),
			"output_quantity": 1,
			"output_to": "ship_storage",
			"duration_fn": func() -> float: return _cooking_duration_seconds(),
			"skill": "cooking",
			"xp": 5,
			"short_desc": "Prepare Food Rations from %s — quality depends on the crop and your cooking skill." % crop_name,
		})
	return recipes


## Cooking Station base prep time — see _cooking_duration_seconds().
const BASE_COOK_SECONDS := 8.0

## Cooking takes time, faster with a higher cooking skill — currently only
## the player can operate the station (see NPC AI note below), so this
## reads their skill specifically. Uses the same /5.0 normalisation as
## COOKING_QUALITY_TIERS and the ambient galley bonuses, so skill 5 is
## consistently "maxed" everywhere cooking appears in this game. Skill can
## at most halve the base time, never eliminate it.
##
## Written to take an explicit cooking_level rather than reading the player
## directly, so it's trivially reusable once NPCs can operate the station
## too (planned — full NPC work-assignment AI, mirroring how ai.gd already
## handles research, is a separate future feature, not implemented here).
func _cooking_duration_seconds(cooking_level: int = -1) -> float:
	if cooking_level < 0:
		var player := _get_player()
		cooking_level = player.skills.get_level(SkillComponent.COOKING) \
			if player != null and player.skills != null else 0
	var proficiency: float = clampf(float(cooking_level) / 5.0, 0.0, 1.0)
	return BASE_COOK_SECONDS * (1.5 - proficiency)


## Quality tiers for cooked Food Rations, cheapest-first. The chosen tier's
## multiplier is applied to the base food/mood restore amounts already used
## by the ambient galley system (EatPanel.BASE_FOOD_RESTORE / balance.json's
## "eat_mood_restore") — see _consume_food_ration() for how the bonus is
## actually applied when the ration is eaten.
const COOKING_QUALITY_TIERS := [
	{ "name": "Bad",       "min_score": 0.0,  "food_mult": 0.85, "mood_mult": 0.3 },
	{ "name": "Basic",     "min_score": 0.30, "food_mult": 1.0,  "mood_mult": 1.0 },
	{ "name": "Good",      "min_score": 0.55, "food_mult": 1.3,  "mood_mult": 1.3 },
	{ "name": "Excellent", "min_score": 0.80, "food_mult": 1.6,  "mood_mult": 1.6 },
]

## Ingredient quality factor for one or more crops. A single crop just uses
## its own nutrition value; mixing distinct crops averages their nutrition
## AND adds a variety bonus (+8% per extra distinct type, capped at +16% for
## 3) — this is what makes mixing actually better than cooking the best
## ingredient alone, per the Cooking Station's "mix for better results".
func _ingredient_factor(crop_ids: Array) -> float:
	var distinct: Array = []
	for crop_id: String in crop_ids:
		if not distinct.has(crop_id):
			distinct.append(crop_id)

	var total := 0.0
	for crop_id: String in distinct:
		var nutrition: Dictionary = Plant.get_def(crop_id).get("nutrition", {})
		total += clampf(float(nutrition.get("food", 10.0)) / 25.0, 0.0, 1.0)
	var avg: float = total / maxf(float(distinct.size()), 1.0)

	var variety_bonus: float = clampf(float(distinct.size() - 1) * 0.08, 0.0, 0.16)
	return clampf(avg + variety_bonus, 0.0, 1.0)


## Builds one Food Rations unit whose quality blends the ingredient(s)'
## nutrition value (data/plant_types.json "nutrition.food") with the
## player's current cooking skill. The tier is baked into the item's name
## ("Food Rations (Good)") so different tiers stack separately instead of
## merging and losing their bonus — same fix as Seeds Container's
## plant_type-in-name convention. crop_ids is 1 entry for a normal single
## recipe, 2+ for a Mix Ingredients batch (see _make_mixed_rations).
func _make_cooked_rations(crop_ids: Array, rations_db: Dictionary) -> Dictionary:
	var ingredient_factor: float = _ingredient_factor(crop_ids)

	var player := _get_player()
	var cooking_level: int = 0
	if player != null and player.skills != null:
		cooking_level = player.skills.get_level(SkillComponent.COOKING)
	var cooking_factor: float = clampf(float(cooking_level) / 5.0, 0.0, 1.0)

	# Cooking skill dominates the outcome (70/30) — good ingredients alone
	# can't carry a low-skill cook past "Basic"; a maxed cook (skill 5)
	# reaches "Excellent" with almost any ingredient. See COOKING_QUALITY_TIERS.
	var score: float = 0.7 * cooking_factor + 0.3 * ingredient_factor
	var tier: Dictionary = COOKING_QUALITY_TIERS[0]
	for t: Dictionary in COOKING_QUALITY_TIERS:
		if score >= float(t.get("min_score", 0.0)):
			tier = t

	var base_food: float = EatPanel.BASE_FOOD_RESTORE
	var base_mood: float = Global.bget("mood", "eat_mood_restore", 5.0)

	var rations: Dictionary = rations_db.duplicate()
	rations["name"] = "%s (%s)" % [rations_db.get("name", "Food Rations"), tier.get("name", "Basic")]
	rations["food_bonus"] = (base_food * float(tier.get("food_mult", 1.0))) - base_food
	rations["mood_bonus"] = (base_mood * float(tier.get("mood_mult", 1.0))) - base_mood
	rations["quality_score"] = score
	return rations


## mix_config.output_fn — called with the player's live checkbox selection
## (2–3 distinct crop ids) from the Cooking Station's Mix Ingredients section.
func _make_mixed_rations(crop_ids: Array) -> Dictionary:
	var rations_db: Variant = Global.get_item("food_rations")
	if rations_db == null:
		return {}
	return _make_cooked_rations(crop_ids, rations_db as Dictionary)


## mix_config.duration_fn — mixing takes a bit longer than a single-crop
## recipe, scaling with how many distinct ingredients went in.
func _mix_cooking_duration_seconds(ingredient_count: int) -> float:
	return _cooking_duration_seconds() * (1.0 + 0.15 * float(maxi(ingredient_count - 1, 0)))


## Cooking Station's mix_config — see LabPanel's mix_config doc comment.
func _build_mix_config() -> Dictionary:
	return {
		"ingredient_ids":     CROP_TO_SEED.keys(),
		"max_ingredients":    3,
		"output_fn":          Callable(self, "_make_mixed_rations"),
		"duration_fn":        Callable(self, "_mix_cooking_duration_seconds"),
		"output_to":          "ship_storage",
		"skill":              "cooking",
		"xp_per_ingredient":  4,
	}


func open_quantum_lab():
	print("[Quantum Lab] Not yet implemented.")

## 3D Printer — manufactures EQUIPMENT/RESOURCES items from raw ore carried
## by the player (see data/printer_recipes.json). Reuses LabPanel's
## conversion_recipes system, same as Cooking Station's Mix Ingredients:
## multi-material recipes via "materials", tech-gating via "tech_required"
## (locked recipes show greyed out with the required tech named — see
## LabPanel._rebuild_conversion_buttons()).
func open_3d_printer() -> void:
	if _printer_layer == null:
		_printer_layer = CanvasLayer.new()
		_printer_layer.layer = 8
		add_child(_printer_layer)
		_printer_panel = LabPanel.new()
		_printer_panel.lab_name = "3D Printer"
		_printer_panel.conversion_recipes = _build_printer_recipes()
		_printer_panel.close_requested.connect(func() -> void: _printer_layer.visible = false)
		_printer_layer.add_child(_printer_panel)
	else:
		_printer_panel.conversion_recipes = _build_printer_recipes()
	_printer_panel.populate()
	_printer_layer.visible = true


## Base manufacturing time — faster with a higher engineering skill, same
## formula/floor as the Cooking Station's _cooking_duration_seconds().
func _printer_duration_seconds(base_seconds: float) -> float:
	var player := _get_player()
	var eng_lvl: int = player.skills.get_level(SkillComponent.ENGINEERING) \
		if player != null and player.skills != null else 0
	var proficiency: float = clampf(float(eng_lvl) / 5.0, 0.0, 1.0)
	return base_seconds * (1.5 - proficiency)


func _build_printer_recipes() -> Array:
	var recipes: Array = []
	for pr: Dictionary in Global.printer_recipes:
		var item_id: String = pr.get("item_id", "")
		var item_db: Variant = Global.get_item(item_id)
		if item_db == null:
			continue
		var item_dict: Dictionary = item_db as Dictionary

		var materials: Array = []
		var input_names: Array = []
		for m: Dictionary in (pr.get("materials", []) as Array):
			var mat_db: Variant = Global.get_item(m.get("item", ""))
			var mat_name: String = (mat_db as Dictionary).get("name", m.get("item", "")) if mat_db != null else m.get("item", "")
			var qty: int = int(m.get("qty", 1))
			materials.append({"name": mat_name, "qty": qty})
			for i in range(qty):
				input_names.append(mat_name)

		var base_seconds: float = float(pr.get("print_time", 30.0))
		recipes.append({
			"id": pr.get("id", "print_%s" % item_id),
			"name": "Print %s" % item_dict.get("name", item_id.capitalize()),
			"materials": materials,
			"input_names": input_names,
			"tech_required": pr.get("tech_required", ""),
			"output_item": item_dict,
			"output_quantity": 1,
			"output_to": "player",
			"duration_fn": func() -> float: return _printer_duration_seconds(base_seconds),
			"xp_map": pr.get("xp", {"engineering": 5}),
			"short_desc": item_dict.get("description", ""),
		})
	return recipes

## Smelter — refines raw ore/minerals carried by the player into the refined
## metals in items.json (see data/smelter_recipes.json). Reuses LabPanel's
## conversion_recipes system, same as the 3D Printer above.
func open_smelter() -> void:
	if _smelter_layer == null:
		_smelter_layer = CanvasLayer.new()
		_smelter_layer.layer = 8
		add_child(_smelter_layer)
		_smelter_panel = LabPanel.new()
		_smelter_panel.lab_name = "Smelter"
		_smelter_panel.conversion_recipes = _build_smelter_recipes()
		_smelter_panel.close_requested.connect(func() -> void: _smelter_layer.visible = false)
		_smelter_layer.add_child(_smelter_panel)
	else:
		_smelter_panel.conversion_recipes = _build_smelter_recipes()
	_smelter_panel.populate()
	_smelter_layer.visible = true


## Same formula/floor as the 3D Printer's _printer_duration_seconds().
func _smelter_duration_seconds(base_seconds: float) -> float:
	var player := _get_player()
	var eng_lvl: int = player.skills.get_level(SkillComponent.ENGINEERING) \
		if player != null and player.skills != null else 0
	var proficiency: float = clampf(float(eng_lvl) / 5.0, 0.0, 1.0)
	return base_seconds * (1.5 - proficiency)


func _build_smelter_recipes() -> Array:
	var recipes: Array = []
	for sr: Dictionary in Global.smelter_recipes:
		var item_id: String = sr.get("item_id", "")
		var item_db: Variant = Global.get_item(item_id)
		if item_db == null:
			continue
		var item_dict: Dictionary = item_db as Dictionary

		var materials: Array = []
		var input_names: Array = []
		for m: Dictionary in (sr.get("materials", []) as Array):
			var mat_db: Variant = Global.get_item(m.get("item", ""))
			var mat_name: String = (mat_db as Dictionary).get("name", m.get("item", "")) if mat_db != null else m.get("item", "")
			var qty: int = int(m.get("qty", 1))
			materials.append({"name": mat_name, "qty": qty})
			for i in range(qty):
				input_names.append(mat_name)

		var base_seconds: float = float(sr.get("smelt_time", 25.0))
		recipes.append({
			"id": sr.get("id", "smelt_%s" % item_id),
			"name": "Smelt %s" % item_dict.get("name", item_id.capitalize()),
			"materials": materials,
			"input_names": input_names,
			"tech_required": sr.get("tech_required", ""),
			"output_item": item_dict,
			"output_quantity": 1,
			"output_to": "player",
			"duration_fn": func() -> float: return _smelter_duration_seconds(base_seconds),
			"xp_map": sr.get("xp", {"engineering": 4}),
			"short_desc": item_dict.get("description", ""),
		})
	return recipes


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


# ── Science Analyser / Biotech — NPC auto-production ──────────────────────────
# Same idea as Planet Info Computer above (an idle crew member already walks to
# any "work"-type machine on their own via FSMWork/get_random_work_machine — see
# Componenets/AI/Secondary/fsm_work.gd — so no new NPC behaviour is added here,
# just production ticking for a worker who's already standing there). Unlike
# Planet Info Computer, these report_types each consume a shuttle_inventory
# sample per report (mirrors LabPanel._on_analyse()'s player-driven flow), so a
# worker with no samples on hand just idles instead of producing for free.

## Seconds at 1× time scale for an unattended worker to complete one lab report.
var LAB_REPORT_GENERATION_TIME: float = 300.0

## Elapsed seconds per machine action, keyed the same as get_machine("...").
var _lab_worker_timers: Dictionary = {}

func _science_analyser_report_types() -> Array:
	return [
		{ "id": "geological_report",    "name": "Geological Report",    "skill": "science", "xp": 8,  "value": 350,
		  "consumes": ["mineral_sample"],
		  "short_desc": "Mineral composition, tectonic stress maps and isotope ratios." },
		{ "id": "thermodynamic_report", "name": "Thermodynamic Report", "skill": "science", "xp": 6,  "value": 300,
		  "consumes": ["mineral_sample", "atmospheric_sample"],
		  "short_desc": "Thermal gradients, heat-flux profiles and phase-transition data." },
	]


func _biotech_report_types() -> Array:
	return [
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


func _tick_lab_auto_production(delta: float) -> void:
	_tick_lab_machine("open_science_analyser", _science_analyser_report_types(), delta)
	_tick_lab_machine("open_biotech",          _biotech_report_types(),          delta)


func _tick_lab_machine(action: String, report_types: Array, delta: float) -> void:
	var machine = get_machine(action)
	if machine == null:
		return
	var worker := _npc_near(machine.global_position, 25.0)
	if worker == null:
		return
	var elapsed: float = float(_lab_worker_timers.get(action, 0.0)) + delta * Global.time_scale
	if elapsed < LAB_REPORT_GENERATION_TIME:
		_lab_worker_timers[action] = elapsed
		return
	_lab_worker_timers[action] = elapsed - LAB_REPORT_GENERATION_TIME
	_produce_lab_reports(worker, report_types)


## Produces one unit of every report in report_types whose required sample is
## currently in shuttle_inventory, consuming it — skips any report it can't
## afford rather than blocking the whole batch on one missing sample.
func _produce_lab_reports(worker: NPC, report_types: Array) -> void:
	var planet_type: String = current_planet_information.get("planet_type_name", "UNKNOWN")
	var names_produced: Array[String] = []

	for rt: Dictionary in report_types:
		var sample_id := _best_available_sample(rt.get("consumes", []))
		if sample_id.is_empty():
			continue
		_consume_shuttle_sample(sample_id)

		var report_name: String = rt.get("name", "Report")
		var stacked := false
		for existing: Dictionary in Global.ship_storage:
			if existing.get("id", "") == rt.get("id", "") \
			and existing.get("planet_type", "") == planet_type:
				existing["quantity"] = int(existing.get("quantity", 0)) + 1
				stacked = true
				break
		if not stacked:
			Global.ship_storage.append({
				"id":            rt.get("id", "report"),
				"name":          report_name,
				"category":      "RESOURCES",
				"quantity":      1,
				"unit":          "reports",
				"weight":        1,
				"value":         int(rt.get("value", 0)),
				"container_type":"solid",
				"stackable":     true,
				"planet_type":   planet_type,
			})

		_award_planet_info_xp(worker, {rt.get("skill", "science"): rt.get("xp", 5)})
		names_produced.append(report_name)

	if not names_produced.is_empty() and _disaster_manager != null:
		_disaster_manager._show_alert(
			"Lab work complete: %s" % "  |  ".join(names_produced),
			Color(0.20, 0.90, 0.90))


## Picks the id (from `consumes`) with the most stock in shuttle_inventory, or
## "" if none are available — mirrors LabPanel._consume_for_report()'s
## "prefer the type with the highest count" rule so small stacks aren't stranded.
func _best_available_sample(consumes: Array) -> String:
	var best_id := ""
	var best_count := 0
	for sid: String in consumes:
		var count := 0
		for item: Dictionary in Global.shuttle_inventory:
			if item.get("id", "") == sid:
				count += int(item.get("quantity", 0))
		if count > best_count:
			best_count = count
			best_id = sid
	return best_id


func _consume_shuttle_sample(sample_id: String) -> void:
	for i: int in range(Global.shuttle_inventory.size()):
		var item: Dictionary = Global.shuttle_inventory[i]
		if item.get("id", "") == sample_id:
			var qty: int = int(item.get("quantity", 1))
			if qty <= 1:
				Global.shuttle_inventory.remove_at(i)
			else:
				Global.shuttle_inventory[i]["quantity"] = qty - 1
			return


# ── Officer Computer — surface missions ───────────────────────────────────────

func open_officer_computer() -> void:
	if _in_transit:
		_notify_transit_blocked()
		return
	var ore_choices: Array = []
	if Global.is_planet_surveyed(Global.current_planet_index):
		for entry: Dictionary in Global.get_planet_resources(Global.current_planet_index):
			ore_choices.append(entry.get("name", ""))
	_oc_panel.set_mission_goals(_officer_cfg.get("mission_goals", {}), ore_choices)
	_oc_panel.populate_missions(crew_npcs, _active_missions)
	_oc_panel.open_tab(1)
	_oc_layer.visible = true
	var p := _get_player()
	if p != null:
		_lock_player_movement(p)


func _launch_mission(selected_crew: Array, goal_id: String = "samples", goal_target: String = "") -> void:
	if selected_crew.is_empty():
		return
	if _in_transit:
		_notify_transit_blocked()
		return
	var goal: Dictionary = _officer_cfg.get("mission_goals", {}).get(goal_id, {})
	var dur_min: float = float(_officer_cfg.get("mission_duration_min", 300.0))
	var dur_max: float = float(_officer_cfg.get("mission_duration_max", 900.0))
	var duration: float = randf_range(dur_min, dur_max) * float(goal.get("duration_mult", 1.0))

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
		"crew":        selected_crew.duplicate(),
		"timer":       duration,
		"duration":    duration,
		"goal_id":     goal_id,
		"goal_target": goal_target,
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
	var goal_id: String = mission.get("goal_id", "samples")
	var goal_target: String = mission.get("goal_target", "")
	var goal: Dictionary = _officer_cfg.get("mission_goals", {}).get(goal_id, {})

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

	# ── Danger roll — mission-type risk × planet hazard ─────────────────────────
	var danger_values: Dictionary = _officer_cfg.get("mission_danger_values", {})
	var hazard: String = String(current_planet_information.get("hazard_level", "UNKNOWN"))
	var danger_norm: float = float(danger_values.get(hazard, 0.0))
	var risk_mult: float = float(goal.get("base_risk", 1.0))
	var risk: float = clampf(0.5 * risk_mult * (1.0 + danger_norm), 0.0, 0.9)
	var success: bool = randf() >= risk

	var bad_events: Array[String] = []

	if success:
		_grant_mission_reward(goal_id, goal_target, crew.size(), planet_type)
	else:
		# Health issues — each crew member rolls independently, scaled by mission risk.
		var hp_chance: float = float(_officer_cfg.get("health_issue_chance", 0.35)) * risk_mult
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
		var sd_chance: float = float(_officer_cfg.get("shuttle_damage_chance", 0.20)) * risk_mult
		if randf() < sd_chance:
			var sd_min: float = float(_officer_cfg.get("shuttle_damage_min", 0.10))
			var sd_max: float = float(_officer_cfg.get("shuttle_damage_max", 0.25))
			var sd_amt: float = randf_range(sd_min, sd_max)
			Global.room_damage["shuttle_bay"] = minf(
				Global.room_damage.get("shuttle_bay", 0.0) + sd_amt, 1.0)
			_update_damage_btn()
			bad_events.append("Shuttle bay damaged (%.0f%%)" % (Global.room_damage["shuttle_bay"] * 100.0))

		bad_events.append("Mission failed — team returned empty-handed")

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


## Grants the guaranteed goal-specific reward for a successful mission.
func _grant_mission_reward(goal_id: String, goal_target: String, crew_size: int, planet_type: String) -> void:
	var goals_cfg: Dictionary = _officer_cfg.get("mission_goals", {})
	match goal_id:
		"water":
			var qty: int = crew_size * int(goals_cfg.get("water", {}).get("quantity_per_crew", 20))
			_add_shuttle_stack("water", "Water", qty, "L", 1, 3, "liquid")
		"ore":
			var qty: int = crew_size * int(goals_cfg.get("ore", {}).get("quantity_per_crew", 3))
			var mapped_id: String = ORE_SURVEY_TO_ITEM.get(goal_target, "")
			var ore_db: Variant = Global.get_item(mapped_id) if mapped_id != "" else null
			if ore_db != null:
				# Surveyed ore matches one of the 3D Printer's registered raw
				# materials (items.json) — grant the real item so it's usable
				# as printer feedstock, not just a generic trade sample.
				var ore_item: Dictionary = ore_db as Dictionary
				_add_shuttle_stack(mapped_id, ore_item.get("name", mapped_id), qty,
					ore_item.get("unit", "kg"), int(ore_item.get("weight", 2)),
					int(ore_item.get("value", 20)), ore_item.get("container_type", "solid"), planet_type)
			else:
				var display_name: String = "%s Sample" % (goal_target if goal_target != "" else "Ore")
				_add_shuttle_stack("ore_sample", display_name, qty, "kg", 2, 120, "solid", planet_type)
		_:
			var minerals: int = crew_size * int(_officer_cfg.get("mineral_samples_per_crew", 1))
			_add_shuttle_stack("mineral_sample", "Mineral Sample", minerals, "units", 2, 80, "solid", planet_type)
			if randf() < float(_officer_cfg.get("atmo_sample_chance", 0.50)):
				Global.shuttle_inventory.append({
					"id": "atmospheric_sample", "name": "Atmo Sample [T1]",
					"category": "RESOURCES", "quantity": 1, "unit": "canisters",
					"weight": 1, "value": 90, "container_type": "gas",
					"stackable": false, "tier": 1, "tier_name": "Standard",
					"planet_type": planet_type,
				})


## Finds a matching shuttle_inventory stack (by id + name + planet_type) and adds
## to it, or creates a new one. Mirrors the merge-by-name convention used elsewhere
## (Global.display_name_for_item) — variant info must live in `name`, not a side field.
func _add_shuttle_stack(id: String, item_name: String, qty: int, unit: String,
		weight: int, value: int, container_type: String, planet_type: String = "") -> void:
	if qty <= 0:
		return
	for entry: Dictionary in Global.shuttle_inventory:
		if entry.get("id", "") == id and entry.get("name", "") == item_name \
				and entry.get("planet_type", "") == planet_type:
			entry["quantity"] = int(entry.get("quantity", 0)) + qty
			return
	Global.shuttle_inventory.append({
		"id": id, "name": item_name, "category": "RESOURCES", "quantity": qty, "unit": unit,
		"weight": weight, "value": value, "container_type": container_type,
		"stackable": true, "planet_type": planet_type,
	})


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


# ── Repair Kit consumption ──────────────────────────────────────────────────
# Shared by both repair paths below (player stand-and-repair, NPC engineer
# assignment): repairing requires carrying a Repair Kit, and repair work
# drains its health (items.json "repair_health") proportional to the damage
# fraction actually repaired — roughly one kit per badly-damaged room fully
# fixed. A depleted kit is swapped for a "Broken Repair Kit" (smeltable scrap
# — see items.json) rather than just vanishing.

func _repair_kit_max_health() -> float:
	var db: Variant = Global.get_item("repair_kit")
	return float(db.get("repair_health", 100.0)) if db != null else 100.0


## `progress` is the 0..1 fraction of room damage just repaired this tick.
## `spent` is the running health total spent on the kit currently in use.
## Returns the updated spent total (0.0 right after a kit gets consumed).
## Caller must already know `inv` has a Repair Kit before calling this.
func _consume_repair_kit(inv: InventoryComponent, progress: float, spent: float) -> float:
	var max_health := _repair_kit_max_health()
	var next_spent := spent + progress * max_health
	if next_spent >= max_health:
		if inv.remove_item("Repair Kit", 1):
			var broken: Variant = Global.get_item("broken_repair_kit")
			if broken != null:
				var item: Dictionary = (broken as Dictionary).duplicate()
				item["quantity"] = 1
				inv.add_item(item)
		next_spent = 0.0
	return next_spent


## The player must have a Repair Kit equipped in a hand slot (not just
## carried) to repair — NPCs have no hand slots, so their engineer-assigned
## repairs below only check inv.has_item() instead.
func _player_holding_repair_kit(player: Node) -> bool:
	return String(player.get("left_hand").get("name", "")) == "Repair Kit" \
		or String(player.get("right_hand").get("name", "")) == "Repair Kit"


## Equipping never removes the item from the carried inventory (see
## player.gd), so a Repair Kit depleting mid-repair would otherwise leave
## the hand slot showing a stale icon until the player next tries to use
## it. Clear it right away instead — same fix as player_hud_panel.gd's and
## ship_storage_panel.gd's _unequip_hand_if_orphaned().
func _unequip_hand_if_orphaned(player: Node, inv: InventoryComponent, iname: String) -> void:
	if player == null or inv.has_item(iname):
		return
	if String(player.get("left_hand").get("name", "")) == iname:
		player.call("_equip_to_hand", 0, {})
	if String(player.get("right_hand").get("name", "")) == iname:
		player.call("_equip_to_hand", 1, {})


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
			_repair_kit_spent.erase(room_id)
			continue

		if _room_of(npc) != room_id:
			continue   # still walking there

		var inv: InventoryComponent = npc.get("inventory")
		if inv == null or not inv.has_item("Repair Kit"):
			completed.append(room_id)
			_repair_kit_spent.erase(room_id)
			_cancel_repair_no_kit(npc, room_id)
			continue

		# Engineer is on-site — reduce damage proportional to engineering skill.
		var eng_lvl: int = npc.skills.get_level(SkillComponent.ENGINEERING) \
			if npc.skills != null else 1
		var rate := 0.008 + eng_lvl * 0.003   # ~0.011 @ lvl 1, ~0.038 @ lvl 10
		var prev = Global.room_damage.get(room_id, 0.0)
		var next := maxf(0.0, prev - rate * delta)
		_repair_kit_spent[room_id] = _consume_repair_kit(
			inv, prev - next, float(_repair_kit_spent.get(room_id, 0.0)))
		# Snap to fully repaired below the display's rounding floor — otherwise a
		# residual like 0.003 lingers forever, showing a stuck "0%" label while
		# the room stays flagged as damaged (hole/oxygen drain never clear).
		if next <= 0.005:
			Global.room_damage.erase(room_id)
			completed.append(room_id)
			_repair_kit_spent.erase(room_id)
			_complete_repair(npc, room_id)
		else:
			Global.room_damage[room_id] = next

	for room_id: String in completed:
		_repair_tasks.erase(room_id)

	if not completed.is_empty():
		if _oc_panel != null and _oc_layer != null and _oc_layer.visible:
			_oc_panel.refresh_damage(_repair_tasks)
		queue_redraw()


## An engineer arrived on-site but has no Repair Kit left — free them up
## instead of leaving them frozen there forever waiting for one to appear.
func _cancel_repair_no_kit(npc: NPC, room_id: String) -> void:
	var fsm = npc.ai.get("finite_state_machine") if npc.ai != null else null
	if fsm != null:
		fsm.is_on = true
	var room_name: String = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
		room_id, room_id.replace("_", " ").capitalize())
	if _disaster_manager != null:
		_disaster_manager._show_alert(
			"%s has no Repair Kit — %s repair cancelled." % [npc.npc_name, room_name],
			Color(1.0, 0.65, 0.20))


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
		_player_repair_kit_warned = false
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

	var inv: InventoryComponent = player.get("inventory")
	if inv == null or not _player_holding_repair_kit(player):
		if not _player_repair_kit_warned:
			_player_repair_kit_warned = true
			var rname = OfficerComputerPanel.ROOM_DISPLAY_NAMES.get(
				in_room, in_room.replace("_", " ").capitalize())
			if _disaster_manager != null:
				_disaster_manager._show_alert(
					"Equip a Repair Kit in one hand to repair %s." % rname, Color(1.0, 0.65, 0.20))
		return
	_player_repair_kit_warned = false

	# Repair rate scales with engineering skill (inverse time relationship)
	var player_skills = player.get("skills")
	var eng_lvl: int = player_skills.get_level(SkillComponent.ENGINEERING) \
		if player_skills != null else 1
	var rate: float = 0.005 + eng_lvl * 0.002  # 0.007/s at lvl 1 → 0.025/s at lvl 10
	var prev: float = Global.room_damage.get(in_room, 0.0)
	var next: float = maxf(0.0, prev - rate * delta * Global.time_scale)
	_player_repair_kit_spent = _consume_repair_kit(inv, prev - next, _player_repair_kit_spent)
	_unequip_hand_if_orphaned(player, inv, "Repair Kit")

	# Snap to fully repaired below the display's rounding floor — otherwise a
	# residual like 0.003 lingers forever, showing a stuck "0%" label while
	# the room stays flagged as damaged (hole/oxygen drain never clear).
	if next <= 0.005:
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
	
	


func _on_animated_sprite_2d_animation_finished() -> void:
	match animated_sprite_2d.animation:
		"water_start":
			animated_sprite_2d.play("water_on")
		"water_on":
			animated_sprite_2d.play("water_on")
		"water_stop":
			animated_sprite_2d.play("water_off")
					
func _on_water_activated():
	animated_sprite_2d.play("water_start")
	
func _on_water_deactivated():
	animated_sprite_2d.play("water_stop")
