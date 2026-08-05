extends Node2D


enum StarType { BLUE, WHITE, YELLOW, ORANGE, RED }

enum PlanetType { ROCKY, ICE, GAS, WATER, STAR }


@onready var star_container: Node2D = $StarContainer
@onready var info_label: Label = $InfoLabel
@onready var orbit_container: Node2D = $OrbitContainer
@onready var planet_container: Node2D = $PlanetContainer


const STAR_PROBABILITY := [
	{ "type": StarType.BLUE,   "weight": 0.10 },
	{ "type": StarType.WHITE,  "weight": 0.20 },
	{ "type": StarType.YELLOW, "weight": 0.20 },
	{ "type": StarType.ORANGE, "weight": 0.15 },
	{ "type": StarType.RED,    "weight": 0.35 },
]

# Planet type weights per star class.
# Order matches Global.PlanetType: ARID, DESERT, OCEANIC, VOLCANIC, TERRESTRIAL
const PLANET_WEIGHTS_BY_STAR := {
	StarType.BLUE:   [0.40, 0.20, 0.02, 0.35, 0.03],  # hot, hostile
	StarType.WHITE:  [0.30, 0.25, 0.05, 0.30, 0.10],  # remnant, barren
	StarType.YELLOW: [0.15, 0.22, 0.20, 0.15, 0.28],  # habitable band
	StarType.ORANGE: [0.10, 0.28, 0.25, 0.10, 0.27],  # stable, verdant
	StarType.RED:    [0.20, 0.35, 0.12, 0.08, 0.25],  # dim, cold
}

# Planet count range per star class [min, max]
const PLANET_COUNT_BY_STAR := {
	StarType.BLUE:   [2, 5],
	StarType.WHITE:  [1, 4],
	StarType.YELLOW: [4, 10],
	StarType.ORANGE: [3, 9],
	StarType.RED:    [3, 8],
}


const STAR_NAMES := {
	StarType.BLUE:   "Blue Giant",
	StarType.WHITE:  "White Dwarf",
	StarType.YELLOW: "Yellow Dwarf",
	StarType.ORANGE: "Orange Dwarf",
	StarType.RED:    "Red Dwarf",
}


# AU distances for 10 planet slots
const AU_DISTANCE := [
	0.4, 0.7, 1.0, 1.5, 2.5,
	4.0, 6.0, 8.5, 12.0, 17.0,
]


# Probability of a gas giant per AU slot (inner → outer).
# Matches the AU_DISTANCE array indices 0-9.
const GAS_GIANT_PROBABILITY_BY_SLOT := [
	0.00,  # 0.4 AU  — never
	0.00,  # 0.7 AU  — never
	0.00,  # 1.0 AU  — never
	0.05,  # 1.5 AU  — rare warm giant
	0.20,  # 2.5 AU  — frost-line transition
	0.55,  # 4.0 AU  — outer belt begins
	0.70,  # 6.0 AU
	0.80,  # 8.5 AU
	0.85,  # 12.0 AU
	0.90,  # 17.0 AU
]

# Probability of a frozen planet per AU slot (checked after gas giant roll fails).
const FROZEN_PROBABILITY_BY_SLOT := [
	0.00,  # 0.4 AU  — never
	0.00,  # 0.7 AU  — never
	0.00,  # 1.0 AU  — never
	0.05,  # 1.5 AU  — rare
	0.15,  # 2.5 AU  — frost line
	0.28,  # 4.0 AU
	0.42,  # 6.0 AU
	0.55,  # 8.5 AU
	0.65,  # 12.0 AU
	0.75,  # 17.0 AU
]

const AU_TO_PIXELS := 600.0

# Probability that a slot spawns a dwarf planet pair instead of a single planet.
# Only applies to slots at index 2 or higher.
const DWARF_PLANET_CHANCE := 0.12


var star_node: Node2D = null
var planet_nodes: Array[Node2D] = []

# Parallel arrays indexed the same as planet_nodes:
#   planet_orbit_index[i] → index into orbit_container children for planet i
#   planet_au_list[i]     → AU distance of the slot planet i occupies
var planet_orbit_index: Array[int] = []
var planet_au_list: Array[float]   = []

# Container for moon sprites (separate from planet_container so existing
# planet indexing remains unchanged).
var moon_container: Node2D = null

# Dwarf binary systems — each entry drives the mutual orbit in _process:
#   { center: Vector2, radius: float, angle: float, speed: float, nodes: [Node2D, Node2D] }
var dwarf_binaries: Array = []

var planet_width_reference := 10
@onready var camera_2d: Camera2D = $Camera2D
var zoom := 1.0
const MAX_ZOOM = 12.62
const MIN_ZOOM = 0.32

# Camera pan state
var is_panning    := false
var pan_start     := Vector2.ZERO
const PAN_THRESHOLD := 5.0
var click_press_pos  := Vector2.ZERO
var pan_committed    := false

var current_spaceship_planet_index = -1
var planet_stats_list: Array = []
var last_generated_seed: int = -1

# Navigation signals
signal target_selected(index: int, cost: Dictionary, affordable: bool)
signal target_cleared
signal navigation_blocked
signal system_jumped

var hovered_planet_index := -1
var target_planet_index  := -1

## Small downward-pointing triangle that marks the spacecraft's current orbit.
var _spacecraft_marker: Polygon2D = null


func _ready():
	moon_container = Node2D.new()
	moon_container.name = "MoonContainer"
	add_child(moon_container)

	# Build the marker once; _update_spacecraft_marker() repositions it later.
	_spacecraft_marker = Polygon2D.new()
	_spacecraft_marker.color = Color(0.0, 0.9, 1.0, 0.92)   # aqua — matches COLOR_CURRENT
	# Downward-pointing triangle (tip faces planet below the marker).
	_spacecraft_marker.polygon = PackedVector2Array([
		Vector2( 0.0,  8.0),   # tip — points toward the planet
		Vector2(-7.0, -6.0),   # top-left
		Vector2( 7.0, -6.0),   # top-right
	])
	add_child(_spacecraft_marker)

	if Global.system_seed == -1:
		randomize()
		Global.system_seed = randi()
	seed(Global.system_seed)
	generate_solar_system()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		if Global.can_jump():
			Global.spend_jump()
			Global.current_planet_index = -1   # stale index must not carry into new system
			randomize()
			Global.system_seed = randi()
			seed(Global.system_seed)
			generate_solar_system()
			system_jumped.emit()
		else:
			_show_nav_blocked()

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			click_press_pos = event.position
			pan_committed   = false
			is_panning      = true
			pan_start       = event.position
		else:
			is_panning = false
			if not pan_committed:
				_on_planet_clicked(event.position)

	elif event is InputEventMouseMotion:
		if is_panning:
			if not pan_committed and event.position.distance_to(click_press_pos) > PAN_THRESHOLD:
				pan_committed = true
			if pan_committed:
				var d = event.position - pan_start
				if self.scale.x > 0.01:
					camera_2d.position -= d / self.scale.x
				pan_start = event.position
			else:
				_on_hover_update(event.position)
		else:
			_on_hover_update(event.position)


func generate_solar_system() -> void:
	last_generated_seed = Global.system_seed
	_clear_old()
	var star_type: StarType = _pick_star_type()
	var count_range: Array = PLANET_COUNT_BY_STAR[star_type]
	var slot_count: int = randi_range(count_range[0], count_range[1])

	# ── Generate star ──
	star_node = _generate_star(star_type)

	# ── Generate planets / dwarf pairs / moons, one orbit slot at a time ──
	var orbit_idx: int = 0
	for i in range(slot_count):
		var au = AU_DISTANCE[i]

		# Rare chance: replace this slot with two dwarf planets sharing the same orbit.
		if i >= 2 and randf() < DWARF_PLANET_CHANCE:
			var dwarfs := _generate_dwarf_pair(i)
			_position_dwarf_pair(dwarfs, au)
			for d in dwarfs:
				planet_nodes.append(d)
				planet_orbit_index.append(orbit_idx)
				planet_au_list.append(au)
		else:
			var planet: Node2D = _generate_planet(star_type, i)
			_position_planet(planet, au)
			# Register the planet first so _generate_moons_for_planet can read its index.
			planet_nodes.append(planet)
			planet_orbit_index.append(orbit_idx)
			planet_au_list.append(au)
			_generate_moons_for_planet(planet, orbit_idx, au)

		var orbit: Line2D = _draw_orbit(au)
		orbit_container.add_child(orbit)
		orbit_idx += 1

	# ── Update info ──
	info_label.text = "%s System\nPlanets: %d" % [STAR_NAMES[star_type], planet_nodes.size()]

	# ── Set spacecraft location and update global planet stats ──
	get_initial_spacecraft_location()


func _pick_star_type() -> StarType:
	if Global.destination_star_type != -1:
		var t: StarType = Global.destination_star_type as StarType
		Global.destination_star_type = -1
		return t
	var roll: float = randf()
	var cumulative: float = 0.0
	for entry in STAR_PROBABILITY:
		cumulative += entry["weight"]
		if roll <= cumulative:
			return entry["type"]
	return StarType.RED


func _generate_star(star_type: StarType) -> Node2D:
	var star_scene: PackedScene = load("res://scenes/star_generator.tscn")
	var star: Node2D = star_scene.instantiate()
	star.star_type_enum = star_type
	star.seed_value = randf()
	star_container.add_child(star)
	return star


func _pick_planet_type(star_type: StarType, slot_index: int) -> int:
	# Gas giants dominate the outer slots — check first.
	if slot_index < GAS_GIANT_PROBABILITY_BY_SLOT.size():
		if randf() < GAS_GIANT_PROBABILITY_BY_SLOT[slot_index]:
			return Global.PlanetType.GAS_GIANT
	# Frozen planets are common beyond the frost line.
	if slot_index < FROZEN_PROBABILITY_BY_SLOT.size():
		if randf() < FROZEN_PROBABILITY_BY_SLOT[slot_index]:
			return Global.PlanetType.FROZEN
	# Fall through to rocky/terrestrial weights (indices 0-4 only).
	var weights: Array = PLANET_WEIGHTS_BY_STAR[star_type]
	var roll := randf()
	var cumulative := 0.0
	for i in range(weights.size()):
		cumulative += weights[i]
		if roll <= cumulative:
			return i
	return weights.size() - 1

func _generate_planet(star_type: StarType, slot_index: int) -> Node2D:
	var planet_scene: PackedScene = load("res://scenes/world_generator.tscn")
	var planet: Node2D = planet_scene.instantiate()
	planet.seed_value = randf()
	# add_child triggers _ready() on the planet, which randomises planet_type_enum.
	# Call set_planet_type() afterwards to enforce our chosen type.
	planet_container.add_child(planet)
	var type_index: int = _pick_planet_type(star_type, slot_index)
	planet.set_planet_type(type_index)
	planet.scale = Vector2(planet.planet_width/planet_width_reference, planet.planet_width/planet_width_reference)
	planet_stats_list.append(_generate_planet_stats(type_index))
	return planet


func _generate_planet_stats(type_index: int) -> Dictionary:
	var base: Dictionary
	# Qualitative fields only — quantitative ranges come from planets_information.json.
	match type_index:
		Global.PlanetType.ARID:
			base = {
				"planet_type_name": "ARID",
				"temperature": "SCORCHING",
				"fertility": randi_range(5, 15),
				"volcanic_activity": "None",
				"hazard_level": "HIGH",
				"landable": true,
			}
		Global.PlanetType.DESERT:
			base = {
				"planet_type_name": "DESERT",
				"temperature": "HOT",
				"fertility": randi_range(15, 35),
				"volcanic_activity": "Minimal",
				"hazard_level": "MODERATE",
				"landable": true,
			}
		Global.PlanetType.OCEANIC:
			base = {
				"planet_type_name": "OCEANIC",
				"temperature": "TEMPERATE",
				"fertility": randi_range(60, 85),
				"volcanic_activity": "None",
				"hazard_level": "LOW",
				"landable": true,
			}
		Global.PlanetType.VOLCANIC:
			base = {
				"planet_type_name": "VOLCANIC",
				"temperature": "EXTREME",
				"fertility": 0,
				"volcanic_activity": "Intense",
				"hazard_level": "EXTREME",
				"landable": true,
			}
		Global.PlanetType.TERRESTRIAL:
			base = {
				"planet_type_name": "TERRESTRIAL",
				"temperature": "TEMPERATE",
				"fertility": randi_range(70, 95),
				"volcanic_activity": "None",
				"hazard_level": "LOW",
				"landable": true,
			}
		Global.PlanetType.GAS_GIANT:
			base = {
				"planet_type_name": "GAS GIANT",
				"temperature": "CRUSHING",
				"fertility": 0,
				"volcanic_activity": "None",
				"hazard_level": "EXTREME",
				"landable": false,
			}
		Global.PlanetType.FROZEN:
			base = {
				"planet_type_name": "FROZEN",
				"temperature": "FROZEN",
				"fertility": randi_range(0, 5),
				"volcanic_activity": "None",
				"hazard_level": "HIGH",
				"landable": true,
			}
		_:
			base = {
				"planet_type_name": "UNKNOWN",
				"temperature": "UNKNOWN",
				"fertility": 0,
				"volcanic_activity": "None",
				"hazard_level": "UNKNOWN",
				"landable": false,
			}
	base["profile_signature"] = randf_range(0.05, 0.18)

	# Quantitative ranges driven by planets_information.json.
	var type_name: String = base.get("planet_type_name", "")
	var info: Dictionary  = Global.planet_info_db.get(type_name, {})

	var g_range: Array = info.get("gravity_range", [0.4, 1.6])
	base["gravity"] = snappedf(randf_range(float(g_range[0]), float(g_range[1])), 0.01)

	var w_range: Array = info.get("water_range", [0, 0])
	base["water_coverage"] = randi_range(int(w_range[0]), int(w_range[1]))

	var atmo_opts: Array = info.get("atmosphere_options", ["Unknown"])
	base["atmosphere"] = atmo_opts[randi() % atmo_opts.size()]

	var p_range: Array = info.get("atmospheric_pressure_range", [0.0, 0.0])
	base["atmospheric_pressure"] = snappedf(
		randf_range(float(p_range[0]), float(p_range[1])), 0.01)

	var life_chance: float = float(info.get("life_detected_chance", 0.0))
	base["life_detected"] = randf() < life_chance

	var anomaly_chance: float = float(info.get("anomaly_chance", 0.05))
	base["anomaly_detected"] = randf() < anomaly_chance
	return base


# ── Moon generation ──────────────────────────────────────────────────────────

func _generate_moons_for_planet(planet: Node2D, parent_orbit_idx: int, parent_au: float) -> void:
	var ptype: int   = planet.planet_type_enum
	var pwidth: float = planet.planet_width

	# Decide how many moons this planet gets.
	var moon_count: int = 0
	if ptype == Global.PlanetType.GAS_GIANT:
		moon_count = randi_range(1, 4)
	elif ptype == Global.PlanetType.TERRESTRIAL or ptype == Global.PlanetType.OCEANIC:
		if randf() < 0.70:
			moon_count = randi_range(1, 2)
	else:
		if randf() < 0.25:
			moon_count = 1

	if moon_count == 0:
		return

	var planet_scene: PackedScene = load("res://scenes/world_generator.tscn")
	# Visual radius of planet sprite in world pixels: half of 128-px texture × scale.
	var visual_radius: float = 64.0 * pwidth / planet_width_reference

	for m in range(moon_count):
		var moon: Node2D = planet_scene.instantiate()
		moon.texture_size = 64
		moon.seed_value   = randf()
		moon_container.add_child(moon)

		# Moons are barren rocky bodies.
		var moon_type_pool := [
			Global.PlanetType.ARID, Global.PlanetType.ARID,
			Global.PlanetType.DESERT, Global.PlanetType.VOLCANIC,
		]
		moon.set_planet_type(moon_type_pool[randi() % moon_type_pool.size()])

		# Hide the label — moons are too small for type text.
		var lbl := moon.get_node_or_null("Label")
		if lbl:
			lbl.visible = false

		# Moon size: 10-35 % of planet width, clamped to a sensible range.
		var moon_width: float = clampf(pwidth * randf_range(0.10, 0.35), 0.25, 4.0)
		moon.planet_width = moon_width
		moon.scale = Vector2(moon_width / planet_width_reference,
							 moon_width / planet_width_reference)

		# Each successive moon orbits slightly farther out.
		var orbit_r: float = visual_radius * (2.2 + m * 1.6)

		# Draw the moon's orbit ring centred on the planet.
		var moon_orbit := Line2D.new()
		moon_orbit.width = 0.8
		moon_orbit.default_color = Color(0.45, 0.55, 0.75, 0.45)
		var orbit_pts := PackedVector2Array()
		for k in range(37):
			var a: float = float(k) / 36.0 * TAU
			orbit_pts.append(planet.position + Vector2(cos(a) * orbit_r, sin(a) * orbit_r))
		moon_orbit.points = orbit_pts
		moon_container.add_child(moon_orbit)

		var angle: float = randf_range(0.0, TAU)
		moon.position = planet.position + Vector2(cos(angle) * orbit_r, sin(angle) * orbit_r)

		# Register as a navigable destination — shares parent's orbit ring and AU cost.
		planet_nodes.append(moon)
		planet_orbit_index.append(parent_orbit_idx)
		planet_au_list.append(parent_au)
		planet_stats_list.append(_generate_moon_stats())


# ── Dwarf planet generation ───────────────────────────────────────────────────

func _generate_dwarf_pair(slot_index: int) -> Array:
	var dwarfs: Array = []
	var planet_scene: PackedScene = load("res://scenes/world_generator.tscn")
	var dwarf_type_pool := [
		Global.PlanetType.ARID, Global.PlanetType.DESERT, Global.PlanetType.VOLCANIC,
	]

	for _d in range(2):
		var dwarf: Node2D = planet_scene.instantiate()
		dwarf.seed_value = randf()
		planet_container.add_child(dwarf)
		dwarf.set_planet_type(dwarf_type_pool[randi() % dwarf_type_pool.size()])

		# Override label to identify as dwarf.
		var lbl := dwarf.get_node_or_null("Label")
		if lbl:
			lbl.text = "Dwarf"

		var dwidth: float = randf_range(0.30, 1.80)
		dwarf.planet_width = dwidth
		dwarf.scale = Vector2(dwidth / planet_width_reference, dwidth / planet_width_reference)
		planet_stats_list.append(_generate_dwarf_planet_stats())
		dwarfs.append(dwarf)

	return dwarfs


func _generate_dwarf_planet_stats() -> Dictionary:
	return {
		"planet_type_name": "DWARF PLANET",
		"temperature": "FROZEN" if randf() < 0.5 else "COLD",
		"atmosphere": "None",
		"water_coverage": 0,
		"fertility": 0,
		"life_detected": false,
		"volcanic_activity": "None",
		"hazard_level": "MODERATE",
		"landable": true,
		"profile_signature": randf_range(0.05, 0.18),
		"gravity": snappedf(randf_range(0.05, 0.25), 0.01),
	}


func _generate_moon_stats() -> Dictionary:
	return {
		"planet_type_name": "MOON",
		"temperature": "FROZEN",
		"atmosphere": "None",
		"water_coverage": 0,
		"fertility": 0,
		"life_detected": false,
		"volcanic_activity": "None",
		"hazard_level": "MODERATE",
		"landable": true,
		"profile_signature": randf_range(0.01, 0.10),
		"gravity": snappedf(randf_range(0.02, 0.15), 0.01),
	}


func _position_dwarf_pair(dwarfs: Array, au: float) -> void:
	# Place the barycenter on the orbital ring, then orbit both dwarfs around it.
	var px: float         = sqrt(au) * AU_TO_PIXELS
	var center_angle: float = randf_range(0.0, TAU)
	var center := Vector2(px * cos(center_angle), px * sin(center_angle))

	# Orbit radius: proportional to the larger dwarf's visual size.
	var max_width := maxf(dwarfs[0].planet_width, dwarfs[1].planet_width)
	var separation: float = clampf(max_width * 64.0 / planet_width_reference * 3.0, 20.0, 60.0)

	# Draw the mutual orbit ring at the barycenter.
	var ring := Line2D.new()
	ring.width = 0.8
	ring.default_color = Color(0.75, 0.55, 0.75, 0.45)
	var ring_pts := PackedVector2Array()
	for k in range(37):
		var a: float = float(k) / 36.0 * TAU
		ring_pts.append(center + Vector2(cos(a) * separation, sin(a) * separation))
	ring.points = ring_pts
	moon_container.add_child(ring)

	# Set initial positions opposite each other.
	var init_angle: float = randf_range(0.0, TAU)
	dwarfs[0].position = center + Vector2(cos(init_angle) * separation,        sin(init_angle) * separation)
	dwarfs[1].position = center + Vector2(cos(init_angle + PI) * separation,   sin(init_angle + PI) * separation)

	# AU label on the first dwarf only.
	var au_label := Label.new()
	au_label.name = "AULabel"
	au_label.text = "%.1f AU" % au
	au_label.add_theme_color_override("font_color", Color.WHITE)
	au_label.add_theme_font_size_override("font_size", Global.fs(10))
	dwarfs[0].add_child(au_label)
	au_label.position = Vector2(0, 16)

	# Register binary so _process animates the mutual orbit.
	dwarf_binaries.append({
		"center": center,
		"radius": separation,
		"angle":  init_angle,
		"speed":  randf_range(0.25, 0.50),
		"nodes":  dwarfs,
	})


func _position_planet(planet: Node2D, au: float) -> void:
	var px: float = sqrt(au) * AU_TO_PIXELS
	var angle: float = randf_range(0, TAU)
	planet.position = Vector2(px * cos(angle), px * sin(angle))

	# ── AU distance label ──
	var au_label := Label.new()
	au_label.name = "AULabel"
	au_label.text = "%.1f AU" % au
	au_label.add_theme_color_override("font_color", Color.WHITE)
	au_label.add_theme_font_size_override("font_size", Global.fs(10))
	planet.add_child(au_label)
	au_label.position = Vector2(0, 16)


func _draw_orbit(au: float) -> Line2D:
	var radius: float = sqrt(au) * AU_TO_PIXELS
	var line := Line2D.new()
	line.width = 1.5
	line.default_color = Color(0.166, 0.814, 0.357, 0.89)
	var points := PackedVector2Array()
	for i in range(73):
		var a: float = float(i) / 72.0 * TAU
		points.append(Vector2(cos(a) * radius, sin(a) * radius))
	line.points = points
	return line


func _clear_old() -> void:
	for child in star_container.get_children():
		child.queue_free()
	for child in planet_container.get_children():
		child.queue_free()
	if moon_container:
		for child in moon_container.get_children():
			child.queue_free()
	planet_nodes.clear()
	planet_stats_list.clear()
	planet_orbit_index.clear()
	planet_au_list.clear()
	dwarf_binaries.clear()
	for child in orbit_container.get_children():
		child.queue_free()

func _process(delta: float) -> void:
	# Animate dwarf planet pairs orbiting their shared barycenter.
	for binary in dwarf_binaries:
		binary["angle"] += binary["speed"] * delta
		var a: float  = binary["angle"]
		var c: Vector2 = binary["center"]
		var r: float  = binary["radius"]
		binary["nodes"][0].position = c + Vector2(cos(a) * r,        sin(a) * r)
		binary["nodes"][1].position = c + Vector2(cos(a + PI) * r,   sin(a + PI) * r)

	if Input.is_action_just_released("ui_zoom_in"):
		zoom = 1.2 * self.scale.x
		zoom = clampf(zoom, MIN_ZOOM, MAX_ZOOM)
		self.scale = Vector2(zoom, zoom)
	elif Input.is_action_just_released("ui_zoom_out"):
		zoom = 0.8 * self.scale.x
		zoom = clampf(zoom, MIN_ZOOM, MAX_ZOOM)
		self.scale = Vector2(zoom, zoom)

func change_position_colors():
	_set_orbit_color(current_spaceship_planet_index, COLOR_CURRENT, 3.0)
	_update_spacecraft_marker()


func _update_spacecraft_marker() -> void:
	if _spacecraft_marker == null:
		return
	if current_spaceship_planet_index < 0 or current_spaceship_planet_index >= planet_nodes.size():
		_spacecraft_marker.visible = false
		return
	var planet: Node2D = planet_nodes[current_spaceship_planet_index]
	# Visual radius of the planet sprite in generator-local units (half of 128-px texture × scale).
	var visual_radius: float = 64.0 * planet.scale.x
	# Place the marker directly above the planet, clear of its sprite.
	var planet_lp: Vector2 = to_local(planet.global_position)
	_spacecraft_marker.position = planet_lp + Vector2(0.0, -(visual_radius + 20.0))
	_spacecraft_marker.visible = true

func get_initial_spacecraft_location():
	var planet_count := planet_nodes.size()
	if Global.current_planet_index != -1 and Global.current_planet_index < planet_count:
		current_spaceship_planet_index = Global.current_planet_index
	else:
		current_spaceship_planet_index = randi_range(0, planet_count - 1)
	change_position_colors()
	var current_planet = planet_nodes[current_spaceship_planet_index]
	Global.planet_type = current_planet.planet_type_enum
	Global.current_planet_stats = planet_stats_list[current_spaceship_planet_index]
	Global.current_planet_index = current_spaceship_planet_index
	print("[SolarSystemGenerator] initial location → index=%d  Global.planet_type=%s  stats_type=%s" % [
		current_spaceship_planet_index,
		Global.PlanetType.keys()[Global.planet_type],
		planet_stats_list[current_spaceship_planet_index].get("planet_type_name", "?")
	])
	return current_spaceship_planet_index


# ── Navigation ────────────────────────────────────────────────────────────────

const COLOR_DEFAULT  := Color(0.166, 0.814, 0.357, 0.89)  # green
const COLOR_CURRENT  := Color(0.0,   0.9,   1.0,   1.0)   # aqua
const COLOR_TARGET   := Color(1.0,   0.2,   0.2,   0.9)   # red
const COLOR_HOVER    := Color(1.0,   0.9,   0.3,   0.8)   # yellow


func _viewport_to_world(vp: Vector2) -> Vector2:
	var vp_center := get_viewport().get_visible_rect().size * 0.5
	return camera_2d.position + (vp - vp_center) / self.scale.x


func _orbit_line(i: int) -> Line2D:
	return orbit_container.get_children()[i] as Line2D


func _set_orbit_color(planet_idx: int, color: Color, width: float) -> void:
	var orbit_idx := planet_orbit_index[planet_idx]
	var line := _orbit_line(orbit_idx)
	line.default_color = color
	line.width = width


func _hit_radius(node: Node2D) -> float:
	## Returns a click-detection radius (generator local units) scaled to the
	## node's visual size.  Moons are tiny so they get a generous minimum.
	var half_sprite: float = 64.0   # half of a 128-px texture in local units
	var local_radius: float = half_sprite * node.scale.x
	return maxf(local_radius, 22.0)   # minimum 22 units so moons stay clickable


func _on_planet_clicked(vp: Vector2) -> void:
	var wp := _viewport_to_world(vp)
	# Check planet/moon sprites — use global_position so the result is
	# independent of which container the node lives in.
	for i in range(planet_nodes.size()):
		var node_lp := to_local(planet_nodes[i].global_position)
		if wp.distance_to(node_lp) <= _hit_radius(planet_nodes[i]):
			_set_target(i)
			return
	# Check orbit rings (click within 8 px of ring radius)
	var click_r := wp.length()
	for i in range(planet_nodes.size()):
		var orbit_r := sqrt(planet_au_list[i]) * AU_TO_PIXELS
		if abs(click_r - orbit_r) <= 8.0:
			_set_target(i)
			return
	_clear_target()


func _on_hover_update(vp: Vector2) -> void:
	var wp    := _viewport_to_world(vp)
	var found := -1
	for i in range(planet_nodes.size()):
		var node_lp := to_local(planet_nodes[i].global_position)
		if wp.distance_to(node_lp) <= _hit_radius(planet_nodes[i]):
			found = i
			break
	if found == hovered_planet_index:
		return
	# Restore previous hover highlight (unless it's current/target)
	if hovered_planet_index != -1 and hovered_planet_index != current_spaceship_planet_index \
			and hovered_planet_index != target_planet_index:
		_set_orbit_color(hovered_planet_index, COLOR_DEFAULT, 1.5)
	hovered_planet_index = found
	# Apply hover highlight to new one (unless it's current/target)
	if found != -1 and found != current_spaceship_planet_index \
			and found != target_planet_index:
		_set_orbit_color(found, COLOR_HOVER, 2.0)


func _set_target(index: int) -> void:
	# Clicking the current planet or re-clicking the same target clears selection
	if index == current_spaceship_planet_index or index == target_planet_index:
		_clear_target()
		return
	# Restore previous target orbit to default
	if target_planet_index != -1:
		_set_orbit_color(target_planet_index, COLOR_DEFAULT, 1.5)
	target_planet_index = index
	_set_orbit_color(target_planet_index, COLOR_TARGET, 2.5)
	var from_au  = planet_au_list[current_spaceship_planet_index]
	var to_au    = planet_au_list[target_planet_index]
	var cost     = Global.calc_travel_cost(from_au, to_au)
	target_selected.emit(index, cost, Global.can_travel(from_au, to_au))


func _clear_target() -> void:
	if target_planet_index != -1 and target_planet_index != current_spaceship_planet_index:
		_set_orbit_color(target_planet_index, COLOR_DEFAULT, 1.5)
	target_planet_index = -1
	target_cleared.emit()


func execute_travel() -> void:
	if target_planet_index == -1:
		return
	var from_au = planet_au_list[current_spaceship_planet_index]
	var to_au   = planet_au_list[target_planet_index]
	if not Global.can_travel(from_au, to_au):
		_show_nav_blocked()
		return
	# Move spacecraft: reset old orbit, apply aqua to new
	_set_orbit_color(current_spaceship_planet_index, COLOR_DEFAULT, 1.5)
	Global.spend_travel(from_au, to_au)
	current_spaceship_planet_index = target_planet_index
	target_planet_index = -1
	change_position_colors()
	var cp := planet_nodes[current_spaceship_planet_index]
	Global.planet_type = cp.planet_type_enum
	Global.current_planet_stats = planet_stats_list[current_spaceship_planet_index]
	Global.current_planet_index = current_spaceship_planet_index
	target_cleared.emit()


## Apply arrival at to_index after transit completes.
## Fuel was already spent at departure — this only moves the spacecraft.
func arrive_at(to_index: int) -> void:
	_set_orbit_color(current_spaceship_planet_index, COLOR_DEFAULT, 1.5)
	current_spaceship_planet_index = to_index
	target_planet_index = -1
	change_position_colors()
	var cp := planet_nodes[current_spaceship_planet_index]
	Global.planet_type = cp.planet_type_enum
	Global.current_planet_stats = planet_stats_list[current_spaceship_planet_index]
	Global.current_planet_index = current_spaceship_planet_index
	target_cleared.emit()


func _show_nav_blocked() -> void:
	navigation_blocked.emit()
	info_label.modulate = Color(1.0, 0.2, 0.2)
	await get_tree().create_timer(0.4).timeout
	info_label.modulate = Color.WHITE
