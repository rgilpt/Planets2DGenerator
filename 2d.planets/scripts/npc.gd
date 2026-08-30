class_name NPC
extends CharacterBody2D

## Crew NPC — visual + physics ready, AI hooks exposed for later implementation.
##
## Navigation is driven by NavigationAgent2D.  Call move_to(pos) to send the
## NPC to a world-space position; stop() halts it immediately.
##
## States are intentionally minimal so the AI layer can extend them freely.

# ── States ──────────────────────────────────────────────────────────────────────
enum State {
	IDLE,      ## Standing still; waiting for orders.
	MOVING,    ## Following a navigation path toward _target_position.
	FOLLOWING, ## Assisting the player — trails behind them while team-carrying.
}

## Distance (px) at which the NPC stops moving toward the follow target.
const FOLLOW_STOP_DIST := 22.0

# ── Identity ───────────────────────────────────────────────────────────────────
@export var npc_id:   int    = 0
@export var npc_name: String = "Crew Member"
@export var role:     String = "Crew"

# ── Movement ───────────────────────────────────────────────────────────────────
@export var speed: float = 40.0

# ── Internal ───────────────────────────────────────────────────────────────────
var state: State = State.IDLE
var _target_position: Vector2 = Vector2.ZERO
var _follow_target: Node2D    = null

@onready var sprite:      Sprite2D          = $Sprite2D
@onready var nav_agent:   NavigationAgent2D = $NavigationAgent2D
@onready var composition: PlayerComposition = $PlayerComposition

@onready var ai: Node2D = $AI

## Skill progression — same component as the player.
var skills: SkillComponent

## Personal inventory (hidden from player; trade offers drawn from here).
var inventory: InventoryComponent

## Item use dispatcher — shared component with the player.
var actions: ActionComponent

## Tasks assigned by the commander at the Briefing Table.
## { "high": task_name, "medium": task_name }
var current_tasks: Dictionary = {}

var _name_label:        Label       = null
var _name_label_canvas: CanvasLayer = null

## Combined terrain + wind speed modifier.
var move_modifiers: MovementModifierComponent

## Health, food, mood and stamina tracking.
var vitals: VitalsComponent

## Social interaction handler — mood changes from crew conversations.
var social: SocialComponent

## True once this NPC has died (health hit 0) — guards against re-handling
## the same death if stat_depleted fires again before queue_free() lands.
var is_dead: bool = false


func _ready() -> void:
	add_to_group("crew_npc")
	_build_name_label()
	_init_skills()
	_apply_appearance()

	inventory = InventoryComponent.new()
	inventory.name       = "InventoryComponent"
	inventory.max_weight = InventoryComponent.carry_capacity_for_strength(
		skills.get_level(SkillComponent.STRENGTH))
	add_child(inventory)

	skills.skill_leveled_up.connect(func(sname: String, lvl: int) -> void:
		if sname == SkillComponent.STRENGTH:
			inventory.max_weight = InventoryComponent.carry_capacity_for_strength(lvl)
	)

	_seed_inventory()

	move_modifiers = MovementModifierComponent.new()
	move_modifiers.name = "MovementModifierComponent"
	add_child(move_modifiers)

	vitals = VitalsComponent.new()
	vitals.name = "VitalsComponent"
	add_child(vitals)
	vitals.stat_depleted.connect(_on_stat_depleted)

	social = SocialComponent.new()
	social.name = "SocialComponent"
	add_child(social)

	ai.vitals_component = vitals

	actions = ActionComponent.new()
	actions.name = "ActionComponent"
	add_child(actions)

	_build_vitals_bars()
	_build_interact_area()

	# NavigationAgent2D signals
	nav_agent.velocity_computed.connect(_on_velocity_computed)
	nav_agent.navigation_finished.connect(_on_navigation_finished)
	# Keep avoidance radius small — editor default of 25 is wider than ship
	# corridors and pushes NPCs outside the nav mesh via RVO.
	nav_agent.radius = 6.0
	ai.spaceship_base = get_parent()
	ai.start()
	_restore_from_save()


func _restore_from_save() -> void:
	var saved: Dictionary = Global.crew_save_data.get(npc_id, {})
	if saved.is_empty():
		return
	if skills != null and saved.has("skills"):
		skills.deserialize(saved["skills"])
		if inventory != null:
			inventory.max_weight = InventoryComponent.carry_capacity_for_strength(
				skills.get_level(SkillComponent.STRENGTH))
	if vitals != null and saved.has("vitals"):
		var v: Dictionary = saved["vitals"]
		vitals.health        = float(v.get("health",        100.0))
		vitals.food          = float(v.get("food",          100.0))
		vitals.mood          = float(v.get("mood",          100.0))
		vitals.daily_stamina = float(v.get("daily_stamina", 100.0))


## Fires when any vitals stat hits 0 — only "health" means death.
## Stops this NPC and hands off to SpacecraftBase.on_npc_died() for cleanup
## (removing it from crew_npcs/team/repair assignments, showing the red
## alert, and freeing the body), same as how player.gd owns its own death.
func _on_stat_depleted(stat_name: String) -> void:
	if stat_name != "health" or is_dead:
		return
	is_dead = true
	set_physics_process(false)
	set_process_input(false)
	if ai != null:
		ai.set_physics_process(false)
		ai.set_process(false)
	var base: Node = ai.spaceship_base if ai != null else get_parent()
	if base != null and base.has_method("on_npc_died"):
		base.on_npc_died(self)
	else:
		queue_free()


func _process(_delta: float) -> void:
	if _name_label_canvas == null or _name_label == null or not _name_label.visible:
		return
	var vp := get_viewport()
	if vp == null:
		return
	_name_label_canvas.offset = vp.get_canvas_transform() * global_position


func _physics_process(_delta: float) -> void:
	if state == State.MOVING:
		pass
		#if nav_agent.is_navigation_finished():
			#_arrive()
			#return
		#var next_pos := nav_agent.get_next_path_position()
		#var dir      := global_position.direction_to(next_pos)
		#if not is_zero_approx(dir.x):
			#composition.scale.x = -1.0 if dir.x < 0 else 1.0
		#nav_agent.set_velocity(dir * speed
			#* move_modifiers.get_modifier(global_position)
			#* vitals.get_sprint_modifier())
	elif state == State.FOLLOWING:
		_tick_follow()


# ── Public API (called by AI layer) ───────────────────────────────────────────

## Send the NPC to a world-space position via the navigation mesh.
func move_to(target_position: Vector2) -> void:
	_target_position             = target_position
	nav_agent.target_position    = target_position
	state                        = State.MOVING


## Stop the NPC immediately and return to IDLE.
func stop() -> void:
	state    = State.IDLE
	velocity = Vector2.ZERO


## Returns true when the NPC has no pending navigation task.
func is_idle() -> bool:
	return state == State.IDLE


## Begin assisting the player with heavy cargo.  NPC will trail the target.
func begin_assist(target: Node2D) -> void:
	_follow_target = target
	state          = State.FOLLOWING


## Receive tasks from the commander's briefing and store them.
## AI layer will consume current_tasks to drive behaviour.
func assign_tasks(tasks: Dictionary) -> void:
	current_tasks = tasks.duplicate()
	print("[%s] HIGH: %s  |  MEDIUM: %s" % [
		npc_name,
		current_tasks.get("high",   "—"),
		current_tasks.get("medium", "—"),
	])


## Stop assisting and return to IDLE.
func end_assist() -> void:
	_follow_target = null
	state          = State.IDLE
	velocity       = Vector2.ZERO


## Returns true while the NPC is actively helping carry equipment.
func is_assisting() -> bool:
	return state == State.FOLLOWING


# ── NavigationAgent2D callbacks ───────────────────────────────────────────────

func _on_velocity_computed(safe_velocity: Vector2) -> void:
	velocity = safe_velocity
	move_and_slide()


func _on_navigation_finished() -> void:
	_arrive()


# ── Internal helpers ───────────────────────────────────────────────────────────

func _arrive() -> void:
	state    = State.IDLE
	velocity = Vector2.ZERO


func _tick_follow() -> void:
	if _follow_target == null or not is_instance_valid(_follow_target):
		end_assist()
		return
	var dist := global_position.distance_to(_follow_target.global_position)
	if dist <= FOLLOW_STOP_DIST:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	nav_agent.target_position = _follow_target.global_position
	if nav_agent.is_navigation_finished():
		return
	var next_pos := nav_agent.get_next_path_position()
	var dir      := global_position.direction_to(next_pos)
	if not is_zero_approx(dir.x):
		composition.scale.x = -1.0 if dir.x < 0 else 1.0
	nav_agent.set_velocity(dir * speed * move_modifiers.get_modifier(global_position))


# ── Skill initialisation ───────────────────────────────────────────────────────

## Create the SkillComponent and seed starting levels.
##
## Primary source: the crew entry in Global.crew (loaded from data/npcs.json).
## Each skill in the JSON "skills" dict is applied with ±skill_variance random
## offset so crew members of the same role still feel distinct.
##
## Fallback: if no JSON data is found for this npc_id, role-based ranges are
## used so the system stays functional even without the data file.
func _init_skills() -> void:
	skills      = SkillComponent.new()
	skills.name = "SkillComponent"
	add_child(skills)

	var data: Variant = Global.get_crew_member(npc_id)
	if data != null and data.has("skills"):
		var variance: int = int(data.get("skill_variance", 1))
		for skill_name in data["skills"]:
			var base: int  = int(data["skills"][skill_name])
			var offset: int = randi_range(-variance, variance)
			skills.set_level(skill_name, clampi(base + offset, 1, SkillComponent.MAX_LEVEL))
	else:
		# Fallback: role-based random ranges (no JSON data available)
		push_warning("NPC %d: no JSON data found, using role fallback for skills." % npc_id)
		match role:
			"Scientist":
				skills.set_level(SkillComponent.STRENGTH,    randi_range(1, 3))
				skills.set_level(SkillComponent.SCIENCE,     randi_range(4, 7))
				skills.set_level(SkillComponent.BIOLOGY,     randi_range(3, 6))
				skills.set_level(SkillComponent.NAVIGATION,  randi_range(1, 3))
			"Engineer":
				skills.set_level(SkillComponent.STRENGTH,    randi_range(3, 6))
				skills.set_level(SkillComponent.ENGINEERING, randi_range(4, 7))
				skills.set_level(SkillComponent.PILOTING,    randi_range(3, 6))
				skills.set_level(SkillComponent.NAVIGATION,  randi_range(2, 4))
			"Medic":
				skills.set_level(SkillComponent.STRENGTH,    randi_range(2, 4))
				skills.set_level(SkillComponent.BIOLOGY,     randi_range(5, 8))
				skills.set_level(SkillComponent.SCIENCE,     randi_range(2, 5))
				skills.set_level(SkillComponent.COOKING,     randi_range(3, 6))
			_:
				skills.set_level(SkillComponent.STRENGTH,    randi_range(2, 4))


## Read the NPC's appearance from npcs.json and apply it to PlayerComposition.
func _apply_appearance() -> void:
	var data: Variant = Global.get_crew_member(npc_id)
	if data == null:
		return
	var appearance: Variant = data.get("appearance", null)
	if appearance == null:
		return
	var d: Dictionary = appearance.duplicate()
	d["role"] = data.get("role", "")
	composition.apply(d)


## Build a small floating name label above the sprite at runtime.
## Hidden by default — shown only while the mouse hovers over the NPC.
## Uses a CanvasLayer so the label is drawn in screen space (crisp, no camera-zoom blur).
func _build_name_label() -> void:
	_name_label_canvas = CanvasLayer.new()
	_name_label_canvas.layer = 10
	_name_label_canvas.follow_viewport_enabled = false
	add_child(_name_label_canvas)

	_name_label = Label.new()
	_name_label.text               = npc_name
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.custom_minimum_size  = Vector2(80.0, 0.0)
	_name_label.position             = Vector2(-40.0, -20.0)
	_name_label.mouse_filter         = Control.MOUSE_FILTER_IGNORE
	_name_label.visible              = false
	_name_label.add_theme_font_size_override("font_size", Global.fs(11))
	_name_label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.9))
	_name_label_canvas.add_child(_name_label)


## Add a small circular Area2D in the "Interactable" group so the player can
## trigger a trade dialogue by pressing the action key while nearby.
func _build_interact_area() -> void:
	var area := Area2D.new()
	area.name = "InteractArea"
	area.add_to_group("Interactable")
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 14.0
	shape.shape   = circle
	area.add_child(shape)
	area.mouse_entered.connect(func() -> void:
		if _name_label != null:
			_name_label.visible = true)
	area.mouse_exited.connect(func() -> void:
		if _name_label != null:
			_name_label.visible = false)
	add_child(area)


## Seed starting inventory items based on the NPC's role.
func _seed_inventory() -> void:
	match role:
		"Scientist":
			inventory.add_item({"name": "Sample Vials",      "category": "EQUIPMENT", "quantity": 3, "weight": 1})
			inventory.add_item({"name": "Data Chip",         "category": "EQUIPMENT", "quantity": 2, "weight": 1})
			inventory.add_item({"name": "Food Rations",      "category": "RESOURCES", "quantity": 4, "weight": 2})
		"Engineer":
			inventory.add_item({"name": "Repair Kit",        "category": "EQUIPMENT", "quantity": 2, "weight": 5})
			inventory.add_item({"name": "Spare Parts",       "category": "EQUIPMENT", "quantity": 3, "weight": 3})
			inventory.add_item({"name": "Food Rations",      "category": "RESOURCES", "quantity": 4, "weight": 2})
		"Medic":
			inventory.add_item({"name": "Med Pack",          "category": "EQUIPMENT", "quantity": 4, "weight": 2})
			inventory.add_item({"name": "Stimulants",        "category": "EQUIPMENT", "quantity": 2, "weight": 1})
			inventory.add_item({"name": "Food Rations",      "category": "RESOURCES", "quantity": 4, "weight": 2})
		_:
			inventory.add_item({"name": "Food Rations",      "category": "RESOURCES", "quantity": 6, "weight": 2})
			inventory.add_item({"name": "Water",             "category": "RESOURCES", "quantity": 2, "weight": 1})


## Build 4 compact vitals bars drawn above the name label in world space.
func _build_vitals_bars() -> void:
	var bars := _VitalsBars.new()
	# Position just above the NPC sprite top (~y=-12); bars span ~9 px upward.
	bars.position = Vector2(0.0, -18.0)
	add_child(bars)
	bars.setup(vitals)


# ── Inner class: overhead vitals bars ─────────────────────────────────────────

class _VitalsBars extends Node2D:
	## Draws four coloured bar strips above the NPC head.
	## Redraws whenever any tracked vital changes via signals.

	const BAR_W  := 16.0
	const BAR_H  :=  1.5
	const GAP    :=  1.0

	# Order: health, food, instant stamina, daily stamina
	const _COLORS := [
		Color(0.85, 0.20, 0.20),   # health      — red
		Color(0.88, 0.58, 0.15),   # food         — orange
		Color(0.20, 0.85, 0.85),   # inst. stamina — cyan
		Color(0.28, 0.48, 0.90),   # daily stamina — blue
	]

	var _vitals: VitalsComponent = null

	func setup(v: VitalsComponent) -> void:
		_vitals = v
		v.health_changed.connect(          func(_x): _refresh())
		v.food_changed.connect(            func(_x): _refresh())
		v.instant_stamina_changed.connect( func(_x): _refresh())
		v.daily_stamina_changed.connect(   func(_x): _refresh())
		_refresh()   # set initial visibility

	func _refresh() -> void:
		# Only show when at least one vital has dropped below 50 %.
		visible = _vitals != null and (
			_vitals.health          < VitalsComponent.MAX_HEALTH          * 0.5 or
			_vitals.food            < VitalsComponent.MAX_FOOD            * 0.5 or
			_vitals.instant_stamina < VitalsComponent.MAX_INSTANT_STAMINA * 0.5 or
			_vitals.daily_stamina   < VitalsComponent.MAX_DAILY_STAMINA   * 0.5
		)
		if visible:
			queue_redraw()

	func _draw() -> void:
		if _vitals == null:
			return
		var vals := [
			_vitals.health          / VitalsComponent.MAX_HEALTH,
			_vitals.food            / VitalsComponent.MAX_FOOD,
			_vitals.instant_stamina / VitalsComponent.MAX_INSTANT_STAMINA,
			_vitals.daily_stamina   / VitalsComponent.MAX_DAILY_STAMINA,
		]
		var total_h := 4.0 * BAR_H + 3.0 * GAP
		# Dark background panel
		draw_rect(
			Rect2(-BAR_W * 0.5 - 1.0, -1.0, BAR_W + 2.0, total_h + 2.0),
			Color(0.0, 0.0, 0.0, 0.55))
		for i in 4:
			var y := float(i) * (BAR_H + GAP)
			# Track (empty bar)
			draw_rect(Rect2(-BAR_W * 0.5, y, BAR_W, BAR_H), Color(0.10, 0.12, 0.16, 0.90))
			# Fill
			if vals[i] > 0.0:
				draw_rect(Rect2(-BAR_W * 0.5, y, BAR_W * vals[i], BAR_H), _COLORS[i])
