extends Node2D

## Procedural interstellar star-neighbourhood map.
## Draws the star chart entirely via _draw(); Label children handle names.
## Mirrors the signal + execute pattern of solar_system_generator.gd.

# ── Star appearance ────────────────────────────────────────────────────────────
enum StarType { BLUE, WHITE, YELLOW, ORANGE, RED }

const STAR_COLORS := {
	StarType.BLUE:   Color(0.55, 0.75, 1.00),
	StarType.WHITE:  Color(0.95, 0.95, 1.00),
	StarType.YELLOW: Color(1.00, 0.90, 0.40),
	StarType.ORANGE: Color(1.00, 0.60, 0.22),
	StarType.RED:    Color(1.00, 0.35, 0.20),
}

const NAME_A := ["Alpha","Beta","Gamma","Delta","Epsilon","Zeta","Eta","Theta",
				  "Iota","Kappa","Lambda","Mu","Nu","Xi","Pi","Rho","Sigma","Tau",
				  "Upsilon","Phi","Chi","Psi","Omega"]
const NAME_B := ["Centauri","Proxima","Eridani","Cygni","Draconis","Persei","Tauri",
				  "Lyrae","Aquilae","Leonis","Virginis","Crucis","Carinae","Velorum",
				  "Piscium","Puppis","Cephei","Orionis","Hydrae"]

# ── Layout ─────────────────────────────────────────────────────────────────────
const LY_TO_PX   := 9.0    # pixels per light-year on the display
const STAR_HIT_R := 10.0   # click-detection radius (px)

# ── Cost model — loaded from balance.json in _ready() ─────────────────────────
var EM_PER_LY: float = 3.0
var DE_PER_LY: float = 3.0
var MIN_EM:    float = 15.0
var MIN_DE:    float = 15.0

# ── Signals ────────────────────────────────────────────────────────────────────
signal target_selected(index: int, cost_em: float, cost_de: float, affordable: bool)
signal target_cleared
signal navigation_blocked

# ── State ──────────────────────────────────────────────────────────────────────
@onready var camera_2d: Camera2D = $Camera2D

var systems: Array = []   # Array[Dictionary] – see _build_systems()
var target_index: int = -1

var is_panning    := false
var pan_start     := Vector2.ZERO
var click_press   := Vector2.ZERO
var pan_committed := false
const PAN_THRESHOLD := 5.0


func _ready() -> void:
	EM_PER_LY = Global.bget("travel", "em_per_ly", EM_PER_LY)
	DE_PER_LY = Global.bget("travel", "de_per_ly", DE_PER_LY)
	MIN_EM    = Global.bget("travel", "min_em",    MIN_EM)
	MIN_DE    = Global.bget("travel", "min_de",    MIN_DE)
	generate_neighborhood()


# ── Generation ─────────────────────────────────────────────────────────────────

func generate_neighborhood() -> void:
	# Clear previous labels
	for child in get_children():
		if child is Label:
			child.queue_free()
	systems.clear()
	target_index = -1

	# Deterministic per system seed so the neighbourhood is stable
	seed(Global.system_seed ^ 0xDEADBEEF)

	# Index 0 = current position (always at origin)
	systems.append({
		"name":        _make_name(0),
		"star_type":   StarType.YELLOW,
		"distance_ly": 0.0,
		"pos":         Vector2.ZERO,
		"cost_em":     0.0,
		"cost_de":     0.0,
		"system_seed": Global.system_seed,
	})

	var count := randi_range(8, 13)
	for i in range(count):
		var dist := randf_range(2.0, 28.0)
		var ang  := randf_range(0.0, TAU)
		var pos  := Vector2(cos(ang), sin(ang)) * dist * LY_TO_PX
		var stype := randi() % StarType.size()
		var em   := snappedf(maxf(MIN_EM, dist * EM_PER_LY), 1.0)
		var de   := snappedf(maxf(MIN_DE, dist * DE_PER_LY), 1.0)
		# Deterministic seed for this star: stable across visits, no extra RNG calls.
		var star_seed: int = abs(hash("%d_%d" % [Global.system_seed, i + 1]))
		systems.append({
			"name":        _make_name(i + 1),
			"star_type":   stype,
			"distance_ly": dist,
			"pos":         pos,
			"cost_em":     em,
			"cost_de":     de,
			"system_seed": star_seed,
		})

	_build_labels()
	queue_redraw()


func _build_labels() -> void:
	for i in range(systems.size()):
		var s    = systems[i]
		var lbl  := Label.new()
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		if i == 0:
			lbl.text = s.name + "\n[CURRENT]"
			lbl.add_theme_color_override("font_color", Color.CYAN)
		else:
			lbl.text = "%s\n%.1f LY" % [s.name, s.distance_ly]
			lbl.add_theme_color_override("font_color", Color(0.78, 0.78, 0.78))
		lbl.position = s.pos + Vector2(11.0, -8.0)
		add_child(lbl)


func _make_name(n: int) -> String:
	var seed_val := (Global.system_seed ^ 0xCAFE) + n * 31337
	return NAME_A[seed_val % NAME_A.size()] + " " + NAME_B[(seed_val >> 8) % NAME_B.size()]


# ── Drawing ────────────────────────────────────────────────────────────────────

func _draw() -> void:
	# Space background
	draw_rect(Rect2(-1000.0, -1000.0, 2000.0, 2000.0), Color(0.02, 0.02, 0.07), true)

	# Range rings + distance labels
	for d in [5, 10, 15, 20, 25]:
		var r = d * LY_TO_PX
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 72, Color(0.18, 0.22, 0.35, 0.5), 1.0)

	# Crosshair axes
	draw_line(Vector2(-260.0, 0.0), Vector2(260.0, 0.0), Color(0.18, 0.22, 0.35, 0.3), 0.5)
	draw_line(Vector2(0.0, -260.0), Vector2(0.0, 260.0), Color(0.18, 0.22, 0.35, 0.3), 0.5)

	# Travel line to target
	if target_index > 0:
		draw_line(Vector2.ZERO, systems[target_index].pos,
				  Color(1.0, 0.22, 0.22, 0.45), 1.0)

	# Stars
	for i in range(systems.size()):
		var s: Dictionary = systems[i]
		var c: Color = STAR_COLORS[s.star_type]
		var p: Vector2 = s.pos

		if i == 0:
			# Current position – cyan crosshair ring
			draw_circle(p, 5.0, Color.CYAN * Color(1.0, 1.0, 1.0, 0.45))
			draw_arc(p, 10.0, 0.0, TAU, 40, Color.CYAN, 2.0)
			draw_line(p + Vector2(-15.0, 0.0), p + Vector2(15.0, 0.0), Color.CYAN, 1.5)
			draw_line(p + Vector2(0.0, -15.0), p + Vector2(0.0, 15.0), Color.CYAN, 1.5)
		elif i == target_index:
			# Selected target – red ring + glow
			draw_circle(p, 9.0, Color(1.0, 0.22, 0.22, 0.25))
			draw_arc(p, 9.0, 0.0, TAU, 40, Color(1.0, 0.22, 0.22), 2.5)
			draw_circle(p, 5.0, c)
		else:
			# Regular star – solid dot + soft halo
			draw_circle(p, 5.0, c)
			draw_circle(p, 7.0, c * Color(1.0, 1.0, 1.0, 0.18))


# ── Input / navigation ─────────────────────────────────────────────────────────

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			click_press   = event.position
			pan_committed = false
			is_panning    = true
			pan_start     = event.position
		else:
			is_panning = false
			if not pan_committed:
				_on_click(event.position)
	elif event is InputEventMouseMotion and is_panning:
		if not pan_committed and event.position.distance_to(click_press) > PAN_THRESHOLD:
			pan_committed = true
		if pan_committed:
			var d = event.position - pan_start
			if self.scale.x > 0.01:
				camera_2d.position += d / self.scale.x
			pan_start = event.position


func _process(_delta: float) -> void:
	if Input.is_action_just_released("ui_zoom_in"):
		self.scale = Vector2.ONE * clampf(self.scale.x * 1.2, 0.4, 6.0)
	elif Input.is_action_just_released("ui_zoom_out"):
		self.scale = Vector2.ONE * clampf(self.scale.x * 0.8, 0.4, 6.0)


func _viewport_to_world(vp: Vector2) -> Vector2:
	var vp_center := get_viewport().get_visible_rect().size * 0.5
	return camera_2d.position + (vp - vp_center) / self.scale.x


func _on_click(vp: Vector2) -> void:
	var wp := _viewport_to_world(vp)
	for i in range(1, systems.size()):
		if wp.distance_to(systems[i].pos) <= STAR_HIT_R:
			_set_target(i)
			return
	_clear_target()


func _set_target(index: int) -> void:
	if index == target_index:
		_clear_target()
		return
	target_index = index
	var s          = systems[index]
	var affordable = Global.shuttle_on_board \
		and Global.exotic_matter >= s.cost_em \
		and Global.dark_energy   >= s.cost_de
	target_selected.emit(index, s.cost_em, s.cost_de, affordable)
	queue_redraw()


func _clear_target() -> void:
	target_index = -1
	target_cleared.emit()
	queue_redraw()


func execute_jump() -> void:
	if target_index == -1:
		return
	if not Global.shuttle_on_board:
		navigation_blocked.emit()
		return
	var s = systems[target_index]
	if Global.exotic_matter < s.cost_em or Global.dark_energy < s.cost_de:
		navigation_blocked.emit()
		return
	Global.exotic_matter = maxf(0.0, Global.exotic_matter - s.cost_em)
	Global.dark_energy   = maxf(0.0, Global.dark_energy   - s.cost_de)
	Global.fuel_changed.emit()
	# Warp to new system — pass the destination star type to the solar system generator.
	# Use the star's pre-computed deterministic seed so this system is identical on
	# every visit (planet layouts, map tiles, etc.).
	Global.destination_star_type = s.star_type
	Global.system_seed = s.system_seed
	Global.current_planet_index = -1
	Global.systems_visited += 1
	target_index = -1
	target_cleared.emit()
	generate_neighborhood()
