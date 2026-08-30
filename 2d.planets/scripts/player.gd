extends CharacterBody2D

## Player-controlled character with WASD/arrow key input.
## Camera2D follows the player.


var movement = Vector2()
@export var speed = 50
const ACCELERATION := 22.0
const FRICTION     := 18.0

## True while the player is committed to a timed action that shouldn't be
## interruptible by walking away (currently just Cooking Station recipes —
## see lab_panel.gd's _start_convert()/_finish_convert()). Movement input is
## ignored and velocity decays to a stop; everything else (zoom, hand-item
## use, UI) still works.
var _movement_locked: bool = false

func set_movement_locked(locked: bool) -> void:
	_movement_locked = locked
@onready var sprite_2d: Sprite2D = $Sprite2D
@onready var camera_2d: Camera2D = $Camera2D

@export var parent_interaction: Node2D = null
var _nearby_interactables: Array = []
var _selection_layer: CanvasLayer = null
var _selection_open: bool = false
var zoom = 1.0
var near_shuttle: bool   = false
## Set by spacecraft_base.gd while aboard ship, near the Ship Storage machine.
var near_ship_storage: bool = false
var _pause_menu:  PauseMenu = null

## Skill progression — shared component with NPCs.
var skills: SkillComponent

## Personal item inventory.
var inventory: InventoryComponent

## Item use dispatcher — shared component with NPCs.
var actions: ActionComponent

## Character sheet HUD (toggled with I key).
var _hud_panel: PlayerHudPanel

## Trade panel (opened when interacting with an NPC).
var _trade_panel: TradePanelUI

## HUD CanvasLayer — kept as member so trade panel can be added to it.
var _hud_layer: CanvasLayer

## NPCs currently helping carry equipment (multi-member team).
var team_members: Array[NPC] = []

var _team_panel: TeamPanel = null

## Active hand slots (0 = left, 1 = right).
var left_hand:   Dictionary = {}
var right_hand:  Dictionary = {}
var active_hand: int        = 0   # 0 = left, 1 = right

## UI references for the two hand slot controls.
var _left_slot:  Control = null
var _right_slot: Control = null

## Full-screen overlay that accepts portable_miner drops onto the game world.
var _miner_overlay: Control = null

## Emitted when the player drags a placeable item onto the world surface.
signal item_placed_on_world(item: Dictionary, world_pos: Vector2)


## Combined terrain + wind speed modifier.
var move_modifiers: MovementModifierComponent

## Health, food, mood and stamina tracking.
var vitals: VitalsComponent

## Vitals bar fills — updated live via VitalsComponent signals.
var _v_hp_fill:    ColorRect = null
var _v_food_fill:  ColorRect = null
var _v_mood_fill:  ColorRect = null
var _v_stam_fill:  ColorRect = null
var _v_daily_fill: ColorRect = null
var _v_o2_fill:    ColorRect = null

@onready var player_composition: PlayerComposition = $PlayerComposition


func _ready() -> void:
	add_to_group("Player")

	skills = SkillComponent.new()
	skills.name = "SkillComponent"
	add_child(skills)

	if not Global.player_start_skills.is_empty():
		for _skill_name: String in Global.player_start_skills:
			skills.set_level(_skill_name, Global.player_start_skills[_skill_name])
		Global.player_start_skills.clear()

	inventory = InventoryComponent.new()
	inventory.name       = "InventoryComponent"
	inventory.max_weight = InventoryComponent.carry_capacity_for_strength(
		skills.get_level(SkillComponent.STRENGTH))
	add_child(inventory)

	skills.skill_leveled_up.connect(_on_skill_leveled_up)

	actions = ActionComponent.new()
	actions.name = "ActionComponent"
	add_child(actions)

	move_modifiers = MovementModifierComponent.new()
	move_modifiers.name = "MovementModifierComponent"
	add_child(move_modifiers)

	vitals = VitalsComponent.new()
	vitals.name = "VitalsComponent"
	add_child(vitals)

	# Build the HUD on a CanvasLayer so it always renders on top.
	# Layer 2 keeps it above the day/night overlay (layer 1).
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 2
	_hud_layer.name = "HudLayer"
	add_child(_hud_layer)

	# Miner placement overlay — added first so it sits behind all HUD panels.
	_miner_overlay = _MinerDropOverlay.new()
	(_miner_overlay as _MinerDropOverlay).setup(
		func(item: Dictionary, world_pos: Vector2) -> void:
			inventory.remove_item(item.get("name", ""), 1)
			if left_hand.get("name", "") == item.get("name", ""):
				_equip_to_hand(0, {})
			if right_hand.get("name", "") == item.get("name", ""):
				_equip_to_hand(1, {})
			item_placed_on_world.emit(item, world_pos)
	)
	_miner_overlay.z_index = -1
	_hud_layer.add_child(_miner_overlay)

	_hud_panel = PlayerHudPanel.new()
	_hud_panel.visible = false
	_hud_layer.add_child(_hud_panel)
	_hud_panel.setup(skills, inventory, self)

	_trade_panel = TradePanelUI.new()
	_trade_panel.team_carry_requested.connect(_on_team_carry_requested)
	_hud_layer.add_child(_trade_panel)

	_build_vitals_hud(_hud_layer)
	_build_hand_slots(_hud_layer)

	_team_panel = TeamPanel.new()
	_hud_layer.add_child(_team_panel)
	_team_panel.setup(self)

	player_composition._set_globals_elements()
	sprite_2d.visible = false

	O2_DEPRIVATION_DRAIN     = Global.bget("oxygen", "deprivation_drain",         O2_DEPRIVATION_DRAIN)
	HOSTILE_ATMOSPHERE_DRAIN = Global.bget("oxygen", "hostile_atmosphere_drain",  HOSTILE_ATMOSPHERE_DRAIN)
	MEDIC_SAVE_CHANCE    = Global.bget("medic",  "save_chance",       MEDIC_SAVE_CHANCE)
	MEDIC_SAVE_RANGE     = Global.bget("medic",  "save_range",        MEDIC_SAVE_RANGE)
	_build_o2_dark_overlay()
	vitals.stat_depleted.connect(_on_stat_depleted)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_inventory"):
		if _hud_panel.visible:
			_hud_panel.visible = false
		else:
			_hud_panel.populate()
			_hud_panel.visible = true
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _hud_panel.visible:
		_hud_panel.visible = false
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hand_left"):
		_select_hand(0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("hand_right"):
		_select_hand(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_released("ui_action"):
		# Selection popup: Escape closes it.
		if _selection_open:
			_close_selection_popup()
			get_viewport().set_input_as_handled()
			return
		# If a spacecraft/world panel is already open, E closes it instead.
		if parent_interaction != null and parent_interaction.has_method("close_active_panel"):
			var closed: bool = parent_interaction.call("close_active_panel")
			if closed:
				get_viewport().set_input_as_handled()
				return
		var valid := _nearby_interactables.filter(func(n): return is_instance_valid(n))
		if valid.size() == 1:
			_trigger_interact(valid[0])
		elif valid.size() > 1:
			_show_selection_popup(valid)
		else:
			_use_active_hand()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _selection_open:
		_close_selection_popup()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_pause"):
		_toggle_pause_menu()
		get_viewport().set_input_as_handled()


func _toggle_pause_menu() -> void:
	# If our own reference is gone (freed externally), clear it.
	if _pause_menu != null and not is_instance_valid(_pause_menu):
		_pause_menu = null

	if _pause_menu != null:
		# Already open — close it.
		get_tree().paused = false
		_pause_menu.queue_free()
		_pause_menu = null
	else:
		_pause_menu = PauseMenu.new()
		# Clean up the reference when the menu closes itself (Resume / scene change).
		_pause_menu.tree_exiting.connect(func() -> void:
			_pause_menu = null)
		get_tree().current_scene.add_child(_pause_menu)
		get_tree().paused = true


## Health drained per second when the EVA suit is active and oxygen is depleted.
var O2_DEPRIVATION_DRAIN: float = 6.0

## Health drained per second when suitless outdoors with no oxygen or a poisonous atmosphere.
var HOSTILE_ATMOSPHERE_DRAIN: float = 8.0

var _o2_dark_alpha: float = 0.0
var _o2_dark_rect:  ColorRect = null

func _build_o2_dark_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1   # above world (layer 0), below HUD (layer 2)
	add_child(layer)
	_o2_dark_rect = ColorRect.new()
	_o2_dark_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_o2_dark_rect.color        = Color(0.0, 0.0, 0.0, 0.0)
	_o2_dark_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_o2_dark_rect)


func _process(delta: float) -> void:
	Global.play_time_seconds += delta * Global.time_scale
	# Suit/atmosphere hazard checks require the player to actually be in
	# control — world.gd's _enter_landing_selection() sets context to SURFACE
	# and disables physics/input processing well before the EVA suit gets
	# activated (that only happens once a landing spot is confirmed), so
	# without this guard the player takes silent "suitless outdoors" damage
	# for however long they spend picking a landing site.
	if not is_physics_processing():
		return
	var suit := player_composition.eva_suit
	var suitless_outdoors := actions.context == ActionComponent.Context.SURFACE and not suit.active
	if suit.active and suit.oxygen <= 0.0:
		vitals.take_damage(O2_DEPRIVATION_DRAIN * delta * Global.time_scale)
		_o2_dark_alpha = minf(0.92, _o2_dark_alpha + delta * 0.06)
	elif suitless_outdoors and not Global.atmosphere_is_safe_to_breathe():
		vitals.take_damage(HOSTILE_ATMOSPHERE_DRAIN * delta * Global.time_scale)
		_o2_dark_alpha = minf(0.92, _o2_dark_alpha + delta * 0.06)
	else:
		_o2_dark_alpha = maxf(0.0,  _o2_dark_alpha - delta * 0.8)
	if suitless_outdoors and Global.atmosphere_is_safe_to_breathe():
		vitals.begin_unprotected_breathing()
	else:
		vitals.end_unprotected_breathing()
	if _o2_dark_rect != null:
		_o2_dark_rect.color.a = _o2_dark_alpha


func _physics_process(delta: float) -> void:
	if _movement_locked:
		movement = Vector2.ZERO
		vitals.end_sprint()
		velocity = velocity.lerp(Vector2.ZERO, FRICTION * delta)
		move_and_slide()
	else:
		if Input.is_action_pressed("ui_left"):
			movement.x = -1
			player_composition.scale.x = -1
		elif  Input.is_action_pressed("ui_right"):
			movement.x = 1
			player_composition.scale.x = 1
		else:
			movement.x = 0
		if Input.is_action_pressed("ui_up"):
			movement.y = -1
		elif  Input.is_action_pressed("ui_down"):
			movement.y = 1
		else:
			movement.y = 0
		# Sprint: hold Shift to run faster while instant stamina lasts.
		if Input.is_action_pressed("ui_run") and movement != Vector2.ZERO:
			vitals.begin_sprint()
		else:
			vitals.end_sprint()

		var target_vel = movement.normalized() \
			* speed \
			* move_modifiers.get_modifier(global_position) \
			* vitals.get_sprint_modifier()
		var blend := ACCELERATION if movement != Vector2.ZERO else FRICTION
		velocity = velocity.lerp(target_vel, blend * delta)
		move_and_slide()

	var _panel_open: bool = _hud_panel.visible \
		or (parent_interaction != null \
			and parent_interaction.has_method("is_panel_open") \
			and parent_interaction.call("is_panel_open"))
	if not _panel_open:
		if Input.is_action_just_released("ui_zoom_in"):
			zoom = camera_2d.zoom.x + 1.0
			camera_2d.zoom = Vector2(zoom, zoom)
		elif Input.is_action_just_released("ui_zoom_out"):
			zoom = maxf(1.0, camera_2d.zoom.x - 1.0)
			camera_2d.zoom = Vector2(zoom, zoom)

func _on_area_2d_area_entered(area: Area2D) -> void:
	if area.is_in_group("Interactable"):
		var target := area.get_parent()
		if not _nearby_interactables.has(target):
			_nearby_interactables.append(target)

func _on_area_2d_area_exited(area: Area2D) -> void:
	if area.is_in_group("Interactable"):
		_nearby_interactables.erase(area.get_parent())
		if _nearby_interactables.is_empty():
			_close_selection_popup()


func _trigger_interact(target: Node) -> void:
	if target is NPC:
		_open_trade(target as NPC)
	elif target.has_method("on_player_interact"):
		target.on_player_interact(self)
	elif parent_interaction != null:
		var action: String = target.get("action") if target.get("action") != null else ""
		if action != "" and parent_interaction.has_method(action):
			parent_interaction.call_deferred(action)


func _interactable_label(target: Node) -> String:
	if target is NPC:
		return (target as NPC).npc_name
	var mn: String = target.get("machine_name") if target.get("machine_name") != null else ""
	return mn if mn != "" else target.name


func _show_selection_popup(targets: Array) -> void:
	if _selection_open:
		_close_selection_popup()
	_selection_open = true
	if _selection_layer == null:
		_selection_layer = CanvasLayer.new()
		_selection_layer.layer = 20
		add_child(_selection_layer)

	var card := PanelContainer.new()
	card.name = "_sel_card"
	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.03, 0.05, 0.10, 0.96)
	sty.border_color = Color(0.20, 0.90, 0.90, 0.60)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(4)
	card.add_theme_stylebox_override("panel", sty)
	card.set_anchors_preset(Control.PRESET_CENTER)
	_selection_layer.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "INTERACT WITH:"
	title.add_theme_font_size_override("font_size", Global.fs(9))
	title.add_theme_color_override("font_color", Color(0.20, 0.90, 0.90))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var sep := ColorRect.new()
	sep.color = Color(0.20, 0.90, 0.90, 0.25)
	sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep)

	for t in targets:
		var btn := Button.new()
		btn.text = _interactable_label(t)
		btn.add_theme_font_size_override("font_size", Global.fs(10))
		btn.add_theme_color_override("font_color",         Color(0.85, 0.88, 0.90))
		btn.add_theme_color_override("font_hover_color",   Color(1.00, 1.00, 1.00))
		btn.add_theme_color_override("font_pressed_color", Color(1.00, 1.00, 1.00))
		var btn_sty := StyleBoxFlat.new()
		btn_sty.bg_color = Color(0.06, 0.10, 0.16)
		btn_sty.border_color = Color(0.20, 0.90, 0.90, 0.20)
		btn_sty.set_border_width_all(1)
		btn_sty.set_corner_radius_all(3)
		btn_sty.content_margin_left  = 14.0
		btn_sty.content_margin_right = 14.0
		btn_sty.content_margin_top   = 6.0
		btn_sty.content_margin_bottom = 6.0
		var hover_sty := btn_sty.duplicate() as StyleBoxFlat
		hover_sty.bg_color = Color(0.10, 0.20, 0.28)
		hover_sty.border_color = Color(0.20, 0.90, 0.90, 0.70)
		btn.add_theme_stylebox_override("normal", btn_sty)
		btn.add_theme_stylebox_override("hover",  hover_sty)
		btn.add_theme_stylebox_override("pressed", hover_sty)
		btn.add_theme_stylebox_override("focus",   btn_sty)
		var captured_target = t
		btn.pressed.connect(func() -> void:
			_close_selection_popup()
			_trigger_interact(captured_target)
		)
		vbox.add_child(btn)


func _close_selection_popup() -> void:
	_selection_open = false
	if _selection_layer == null:
		return
	var card := _selection_layer.get_node_or_null("_sel_card")
	if card != null:
		card.queue_free()


func _on_skill_leveled_up(skill_name: String, new_level: int) -> void:
	if skill_name == SkillComponent.STRENGTH:
		inventory.max_weight = InventoryComponent.carry_capacity_for_strength(new_level)


# ── Vitals HUD ────────────────────────────────────────────────────────────────

func _build_vitals_hud(layer: CanvasLayer) -> void:
	## Compact always-visible bar panel anchored to the bottom-left of the screen.

	var panel := PanelContainer.new()
	panel.mouse_filter  = Control.MOUSE_FILTER_IGNORE  # display-only — never block clicks
	panel.anchor_left   = 0.0
	panel.anchor_top    = 1.0
	panel.anchor_right  = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left   =   8.0
	panel.offset_right  = 158.0
	panel.offset_bottom =  -8.0
	panel.offset_top    = -152.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color             = Color(0.04, 0.05, 0.08, 0.78)
	panel_style.content_margin_left   = 8.0
	panel_style.content_margin_right  = 8.0
	panel_style.content_margin_top    = 7.0
	panel_style.content_margin_bottom = 7.0
	panel_style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", panel_style)
	layer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	# [label_text, bar_color, initial_pct]
	var defs: Array = [
		["HP",    Color(0.85, 0.20, 0.20), vitals.health          / VitalsComponent.MAX_HEALTH],
		["FOOD",  Color(0.88, 0.58, 0.15), vitals.food            / VitalsComponent.MAX_FOOD],
		["MOOD",  Color(0.70, 0.45, 0.90), vitals.mood            / VitalsComponent.MAX_MOOD],
		["STAM",  Color(0.20, 0.85, 0.85), vitals.instant_stamina / VitalsComponent.MAX_INSTANT_STAMINA],
		["DAILY", Color(0.28, 0.48, 0.90), vitals.daily_stamina   / VitalsComponent.MAX_DAILY_STAMINA],
		["O2",    Color(0.35, 0.75, 1.00), 1.0],
	]

	for d in defs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		vbox.add_child(row)

		var lbl := Label.new()
		lbl.text = d[0] as String
		lbl.custom_minimum_size = Vector2(34, 0)
		lbl.add_theme_font_size_override("font_size", Global.fs(8))
		lbl.add_theme_color_override("font_color", Color(0.55, 0.60, 0.65))
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)

		var bg := Panel.new()
		bg.custom_minimum_size       = Vector2(70, 6)
		bg.size_flags_horizontal     = Control.SIZE_EXPAND_FILL
		var bg_style := StyleBoxFlat.new()
		bg_style.bg_color = Color(0.10, 0.12, 0.16)
		bg_style.set_corner_radius_all(2)
		bg.add_theme_stylebox_override("panel", bg_style)
		row.add_child(bg)

		var fill := ColorRect.new()
		fill.color         = d[1] as Color
		fill.anchor_left   = 0.0
		fill.anchor_top    = 0.0
		fill.anchor_bottom = 1.0
		fill.anchor_right  = float(d[2])
		bg.add_child(fill)

		match d[0] as String:
			"HP":    _v_hp_fill    = fill
			"FOOD":  _v_food_fill  = fill
			"MOOD":  _v_mood_fill  = fill
			"STAM":  _v_stam_fill  = fill
			"DAILY": _v_daily_fill = fill
			"O2":    _v_o2_fill    = fill

	vitals.health_changed.connect(
		func(v: float): _v_hp_fill.anchor_right    = v / VitalsComponent.MAX_HEALTH)
	vitals.food_changed.connect(
		func(v: float): _v_food_fill.anchor_right  = v / VitalsComponent.MAX_FOOD)
	vitals.mood_changed.connect(
		func(v: float): _v_mood_fill.anchor_right  = v / VitalsComponent.MAX_MOOD)
	vitals.instant_stamina_changed.connect(
		func(v: float): _v_stam_fill.anchor_right  = v / VitalsComponent.MAX_INSTANT_STAMINA)
	vitals.daily_stamina_changed.connect(
		func(v: float): _v_daily_fill.anchor_right = v / VitalsComponent.MAX_DAILY_STAMINA)
	player_composition.eva_suit.oxygen_changed.connect(
		func(pct: float): _v_o2_fill.anchor_right  = pct)
	player_composition.eva_suit.oxygen_critical.connect(
		func(): _v_o2_fill.color = Color(1.00, 0.30, 0.10))


# ── Trade ─────────────────────────────────────────────────────────────────────

func _open_trade(npc: NPC) -> void:
	_hud_panel.visible = false
	_trade_panel.current_team_members = team_members
	_trade_panel.open(inventory, npc)


# ── Team carry ────────────────────────────────────────────────────────────────

func add_to_team(npc: NPC) -> void:
	if npc in team_members:
		return
	team_members.append(npc)
	npc.begin_assist(self)
	_recalc_bonus_capacity()
	if _team_panel != null:
		_team_panel.refresh()
	if _hud_panel != null and _hud_panel.visible:
		_hud_panel.refresh_weight()


func remove_from_team(npc: NPC) -> void:
	if not npc in team_members:
		return
	team_members.erase(npc)
	npc.end_assist()
	_recalc_bonus_capacity()
	if _team_panel != null:
		_team_panel.refresh()
	if _hud_panel != null and _hud_panel.visible:
		_hud_panel.refresh_weight()


func clear_team() -> void:
	for npc: NPC in team_members:
		npc.end_assist()
	team_members.clear()
	inventory.bonus_capacity = 0.0
	if _team_panel != null:
		_team_panel.refresh()
	if _hud_panel != null and _hud_panel.visible:
		_hud_panel.refresh_weight()


func set_team_crew(crew: Array[NPC]) -> void:
	if _team_panel != null:
		_team_panel.set_crew(crew)


func _recalc_bonus_capacity() -> void:
	var total := 0.0
	for npc: NPC in team_members:
		total += npc.inventory.max_weight
	inventory.bonus_capacity = total


func _on_team_carry_requested(npc: NPC) -> void:
	if npc in team_members:
		remove_from_team(npc)
	else:
		add_to_team(npc)


# ── Death & medic save ────────────────────────────────────────────────────────

var MEDIC_SAVE_CHANCE: float = 0.70
var MEDIC_SAVE_RANGE:  float = 350.0

func _on_stat_depleted(stat_name: String) -> void:
	if stat_name != "health":
		return
	set_physics_process(false)
	set_process_input(false)

	var suit := player_composition.eva_suit
	if suit.active and suit.oxygen <= 0.0:
		Global.cause_of_death = "Asphyxiation"
	elif vitals.food <= 0.0:
		Global.cause_of_death = "Starvation"
	elif vitals.daily_stamina < 20.0:
		Global.cause_of_death = "Critical fatigue"
	else:
		Global.cause_of_death = "Unknown cause"

	if await _try_medic_save():
		set_physics_process(true)
		set_process_input(true)
		return

	set_process(false)
	await get_tree().create_timer(1.5).timeout
	get_tree().change_scene_to_file("res://scenes/game_over.tscn")


func _try_medic_save() -> bool:
	var medic_name := ""
	for npc in get_tree().get_nodes_in_group("NPC"):
		if npc.role.to_lower().contains("medic") \
				and global_position.distance_to(npc.global_position) < MEDIC_SAVE_RANGE:
			medic_name = npc.npc_name
			break
	if medic_name.is_empty() or randf() >= MEDIC_SAVE_CHANCE:
		return false

	await _show_revival_overlay(medic_name)

	vitals.heal(10.0)
	# Give a tiny O2 patch so asphyxiation doesn't re-trigger immediately
	var suit := player_composition.eva_suit
	if suit.active and suit.oxygen <= 0.0:
		suit.oxygen = 5.0
		suit.oxygen_changed.emit(suit.get_pct())
	return true


func _show_revival_overlay(medic_name: String) -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.90)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud_layer.add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(vbox)

	var title := Label.new()
	title.text = "CRITICAL CONDITION"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(18))
	title.add_theme_color_override("font_color", Color(0.85, 0.18, 0.18))
	vbox.add_child(title)

	var msg := Label.new()
	msg.text = "%s stabilised you.\nYou are alive — barely." % medic_name
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", Global.fs(11))
	msg.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88))
	vbox.add_child(msg)

	var hp_lbl := Label.new()
	hp_lbl.text = "HP: 10 / 100"
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	hp_lbl.add_theme_color_override("font_color", Color(0.55, 0.60, 0.65))
	vbox.add_child(hp_lbl)

	await get_tree().create_timer(2.5).timeout
	overlay.queue_free()


# ── Hand slots ────────────────────────────────────────────────────────────────

func _build_hand_slots(layer: CanvasLayer) -> void:
	## Two item-slot cards anchored to the bottom-left, just right of the vitals.
	var hbox := HBoxContainer.new()
	hbox.mouse_filter  = Control.MOUSE_FILTER_IGNORE  # container only — slots handle their own input
	hbox.anchor_left   = 0.0
	hbox.anchor_top    = 1.0
	hbox.anchor_right  = 0.0
	hbox.anchor_bottom = 1.0
	hbox.offset_left   = 166.0
	hbox.offset_right  = 290.0
	hbox.offset_bottom = -8.0
	hbox.offset_top    = -72.0
	hbox.add_theme_constant_override("separation", 6)
	layer.add_child(hbox)

	_left_slot = _HandSlot.new()
	(_left_slot as _HandSlot).setup(0, "[1]", _equip_to_hand, actions)
	hbox.add_child(_left_slot)

	_right_slot = _HandSlot.new()
	(_right_slot as _HandSlot).setup(1, "[2]", _equip_to_hand, actions)
	hbox.add_child(_right_slot)

	_select_hand(0)   # left active by default


func _select_hand(idx: int) -> void:
	active_hand = idx
	if _left_slot  != null: (_left_slot  as _HandSlot).set_active(idx == 0)
	if _right_slot != null: (_right_slot as _HandSlot).set_active(idx == 1)


func _equip_to_hand(idx: int, item: Dictionary) -> void:
	var slot: _HandSlot = (_left_slot if idx == 0 else _right_slot) as _HandSlot
	if slot == null:
		return
	if item.is_empty():
		slot.clear()
		if idx == 0: left_hand  = {}
		else:        right_hand = {}
	else:
		slot.equip(item)
		if idx == 0: left_hand  = item
		else:        right_hand = item


func _use_active_hand() -> void:
	var hand: Dictionary = left_hand if active_hand == 0 else right_hand
	if hand.is_empty():
		return
	if not inventory.has_item(hand.get("name", "")):
		_equip_to_hand(active_hand, {})
		return

	var slot: _HandSlot = (_left_slot if active_hand == 0 else _right_slot) as _HandSlot
	if actions.use_item(hand):
		if slot != null: slot.flash_use()
	else:
		if slot != null: slot.flash_denied()


# ── Inner class: hand slot drop target ────────────────────────────────────────

class _HandSlot extends Control:
	## A square card that displays the equipped item and acts as a drop target
	## for EQUIPMENT items dragged from the player's CARRIED inventory.

	const SLOT_W := 54.0
	const SLOT_H := 54.0

	var _slot_idx:    int              = 0
	var _on_equip:    Callable         = Callable()
	var _actions:     ActionComponent  = null
	var _panel:       PanelContainer   = null
	var _icon_rect:   TextureRect      = null
	var _name_lbl:    Label            = null
	var _item_data:   Dictionary       = {}
	var _flash_timer: float            = 0.0
	var _last_ctx:    int              = -1   # ActionComponent.Context value

	func setup(idx: int, key_text: String, on_equip_cb: Callable, action_comp: ActionComponent = null) -> void:
		_slot_idx   = idx
		_on_equip   = on_equip_cb
		_actions    = action_comp
		mouse_filter          = Control.MOUSE_FILTER_STOP
		custom_minimum_size   = Vector2(SLOT_W, SLOT_H)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER

		_panel = PanelContainer.new()
		_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_panel)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 1)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(vbox)

		# [1] / [2] key label
		var key_lbl := Label.new()
		key_lbl.text = key_text
		key_lbl.add_theme_font_size_override("font_size", Global.fs(7))
		key_lbl.add_theme_color_override("font_color", Color(0.55, 0.65, 0.60))
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_lbl.mouse_filter         = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(key_lbl)

		# Item icon
		_icon_rect = TextureRect.new()
		_icon_rect.custom_minimum_size    = Vector2(24, 24)
		_icon_rect.size_flags_horizontal  = Control.SIZE_SHRINK_CENTER
		_icon_rect.size_flags_vertical    = Control.SIZE_SHRINK_CENTER
		_icon_rect.stretch_mode           = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon_rect.mouse_filter           = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(_icon_rect)

		# Item name (truncated)
		_name_lbl = Label.new()
		_name_lbl.text                   = "—"
		_name_lbl.add_theme_font_size_override("font_size", Global.fs(7))
		_name_lbl.add_theme_color_override("font_color", Color(0.55, 0.65, 0.60))
		_name_lbl.horizontal_alignment   = HORIZONTAL_ALIGNMENT_CENTER
		_name_lbl.clip_text              = true
		_name_lbl.mouse_filter           = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(_name_lbl)

		set_active(false)

	func set_active(is_active: bool) -> void:
		var sty := StyleBoxFlat.new()
		sty.bg_color      = Color(0.05, 0.10, 0.14, 0.90) if is_active else Color(0.04, 0.05, 0.08, 0.78)
		sty.border_color  = Color(0.20, 0.90, 0.90, 0.80) if is_active else Color(0.20, 0.35, 0.40, 0.45)
		sty.set_border_width_all(2 if is_active else 1)
		sty.set_corner_radius_all(4)
		sty.content_margin_left   = 4.0
		sty.content_margin_right  = 4.0
		sty.content_margin_top    = 3.0
		sty.content_margin_bottom = 3.0
		if _panel != null:
			_panel.add_theme_stylebox_override("panel", sty)

	func equip(item: Dictionary) -> void:
		_item_data = item
		var db_entry: Variant = Global.get_item(item.get("id", ""))
		if db_entry == null:
			for e in Global.items_db:
				if e.get("name", "") == item.get("name", ""):
					db_entry = e
					break
		_icon_rect.texture = Global.get_item_texture(db_entry if db_entry != null else item)
		var label = item.get("name", "?")
		_name_lbl.text = label if label.length() <= 8 else label.substr(0, 7) + "…"
		_refresh_context_tint()

	func clear() -> void:
		_item_data         = {}
		_icon_rect.texture = null
		_name_lbl.text     = "—"
		modulate           = Color(1, 1, 1, 1)

	func flash_use() -> void:
		## Briefly tints bright white to confirm activation.
		modulate     = Color(1.6, 1.6, 1.6, 1.0)
		_flash_timer = 0.18

	func flash_denied() -> void:
		## Briefly tints red — item can't be used in this context.
		modulate     = Color(1.5, 0.3, 0.3, 1.0)
		_flash_timer = 0.25

	func _refresh_context_tint() -> void:
		if _item_data.is_empty() or _actions == null:
			modulate = Color(1, 1, 1, 1)
			return
		modulate = Color(1, 1, 1, 1) if _actions.can_use(_item_data) \
				else Color(0.40, 0.40, 0.40, 0.75)

	func _process(delta: float) -> void:
		# Restore tint after flash.
		if _flash_timer > 0.0:
			_flash_timer -= delta
			if _flash_timer <= 0.0:
				_refresh_context_tint()
		# Re-tint when the ActionComponent's context state changes.
		if _actions != null:
			var ctx: int = _actions.context
			if ctx != _last_ctx:
				_last_ctx = ctx
				_refresh_context_tint()

	func _gui_input(event: InputEvent) -> void:
		# Double-click to unequip — dragging back out has nowhere valid to
		# land (the inventory panel isn't a drop target for "hand"-sourced
		# drags), so this is the only way to clear a slot short of using up
		# the item entirely. Doesn't touch inventory: equipping never removed
		# the item from it, so clearing the reference is all that's needed.
		if event is InputEventMouseButton \
				and event.button_index == MOUSE_BUTTON_LEFT \
				and event.double_click \
				and event.pressed \
				and not _item_data.is_empty() \
				and _on_equip.is_valid():
			_on_equip.call(_slot_idx, {})
			accept_event()

	func _get_drag_data(_at_pos: Vector2) -> Variant:
		if _item_data.is_empty():
			return null
		var db_entry: Variant = Global.get_item(_item_data.get("id", ""))
		if db_entry == null:
			for e in Global.items_db:
				if e.get("name", "") == _item_data.get("name", ""):
					db_entry = e
					break

		var preview := PanelContainer.new()
		var sty := StyleBoxFlat.new()
		sty.bg_color     = Color(0.08, 0.12, 0.16, 0.96)
		sty.border_color = Color(0.20, 0.90, 0.90, 0.60)
		sty.set_border_width_all(1)
		sty.set_corner_radius_all(3)
		preview.add_theme_stylebox_override("panel", sty)
		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 5)
		preview.add_child(inner)
		var tex := Global.get_item_texture(db_entry if db_entry != null else _item_data)
		if tex != null:
			var picon := TextureRect.new()
			picon.texture             = tex
			picon.custom_minimum_size = Vector2(14, 14)
			picon.stretch_mode        = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			inner.add_child(picon)
		var plbl := Label.new()
		plbl.text = " %s " % _item_data.get("name", "?")
		plbl.add_theme_font_size_override("font_size", Global.fs(9))
		plbl.add_theme_color_override("font_color", Color(0.20, 0.90, 0.90))
		inner.add_child(plbl)
		set_drag_preview(preview)
		return {"item": _item_data.duplicate(), "source": "hand", "hand_idx": _slot_idx}

	func _can_drop_data(_at_pos: Vector2, data: Variant) -> bool:
		# EQUIPMENT and RESOURCES are both hand-usable (e.g. a Hoe vs. a crop
		# saved into seeds — see spacecraft_base.gd's action handlers).
		# Double-click-equip in the inventory panel never had this
		# restriction; drag now matches that instead of being stricter.
		var category: String = data.get("item", {}).get("category", "")
		return (data is Dictionary
			and data.get("source", "") == "player"
			and category in ["EQUIPMENT", "RESOURCES"])

	func _drop_data(_at_pos: Vector2, data: Variant) -> void:
		if _on_equip.is_valid():
			_on_equip.call(_slot_idx, data["item"])


# ── Inner class: world placement drop overlay ─────────────────────────────────

class _MinerDropOverlay extends Control:
	## Full-screen transparent overlay that catches portable_miner drags dropped
	## anywhere on the world surface (i.e. outside any HUD panel).
	##
	## mouse_filter is IGNORE when no drag is in flight so the overlay is
	## completely invisible to all mouse input and never blocks panel buttons.
	## It switches to PASS only while the viewport reports an active drag,
	## making it a valid drop target without consuming any click events.

	var _on_place: Callable = Callable()

	func setup(on_place_cb: Callable) -> void:
		_on_place = on_place_cb
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE  # start transparent

	func _process(_delta: float) -> void:
		# Activate only while a drag is actually in flight.
		mouse_filter = Control.MOUSE_FILTER_PASS \
				if get_viewport().gui_is_dragging() \
				else Control.MOUSE_FILTER_IGNORE

	func _can_drop_data(_at_pos: Vector2, data: Variant) -> bool:
		if not data is Dictionary:
			return false
		var item: Dictionary = data.get("item", {})
		if item.get("category", "") != "EQUIPMENT":
			return false
		if not data.get("source", "") in ["player", "hand"]:
			return false
		# Look up the item's placeable flag in the database.
		var db_entry: Variant = Global.get_item(item.get("id", ""))
		if db_entry == null:
			for e in Global.items_db:
				if e.get("name", "") == item.get("name", ""):
					db_entry = e
					break
		return db_entry != null and db_entry.get("placeable", false)

	func _drop_data(at_pos: Vector2, data: Variant) -> void:
		if not _on_place.is_valid():
			return
		# at_pos is in CanvasLayer screen-space; convert to world-space via the
		# default canvas (layer 0) camera transform.
		var world_pos := get_viewport().get_canvas_transform().affine_inverse() * at_pos
		_on_place.call(data["item"], world_pos)
