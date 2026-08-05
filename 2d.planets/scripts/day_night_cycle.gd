class_name DayNightCycle
extends Node

## Manages time-of-day, ambient tinting and a star field for planet surfaces.
##
## Create via world.gd after the map is built:
##   day_night = DayNightCycle.new()
##   day_night.setup(planet_type)
##   add_child(day_night)
##
## Rendering layers:
##   layer 1, z_index 0 — _sky_rect  (full-screen ColorRect, tinted by time)
##   layer 1, z_index 1 — _star_node (Node2D with custom _draw, fades in at night)
##   layer 2+            — player HUD / panels (unaffected — set hud_layer.layer = 2)

# ── Signals ───────────────────────────────────────────────────────────────────

## Emitted when crossing a phase boundary.  phase: "dawn" | "day" | "dusk" | "night"
signal phase_changed(phase: String)

## Emitted every time the integer game-hour increments (0–23).
signal hour_changed(hour: int)

# ── Time ──────────────────────────────────────────────────────────────────────

## Normalised time of day.  0.0 / 1.0 = midnight,  0.5 = solar noon.
var time_of_day: float = 0.35    # start at ~8 am

## Real seconds for one full planet day.
var day_duration: float = 600.0

# Per-planet day durations (real seconds per full rotation).
const DAY_DURATIONS := {
	Global.PlanetType.ARID:        480.0,   #  8 min — fast, harsh days
	Global.PlanetType.DESERT:      600.0,   # 10 min
	Global.PlanetType.OCEANIC:     720.0,   # 12 min — long calm days
	Global.PlanetType.VOLCANIC:    960.0,   # 16 min — very slow rotation
	Global.PlanetType.TERRESTRIAL: 600.0,   # 10 min — earth-like
}

# ── Overlay colour keyframes ──────────────────────────────────────────────────
# Each entry: [normalised_time, Color(r, g, b, alpha)]
# Alpha = 0 → fully transparent (world unchanged);  Alpha near 1 → heavily tinted.
# Colours are in RGB + alpha;  the overlay sits atop the world on its own canvas layer.

const _BASE_KEYFRAMES: Array = [
	[0.00, Color(0.02, 0.04, 0.18, 0.82)],  # midnight
	[0.22, Color(0.04, 0.04, 0.22, 0.76)],  # late night / pre-dawn
	[0.27, Color(0.75, 0.35, 0.05, 0.38)],  # dawn
	[0.38, Color(0.88, 0.58, 0.12, 0.10)],  # morning
	[0.50, Color(0.00, 0.00, 0.00, 0.00)],  # noon — fully transparent
	[0.62, Color(0.82, 0.50, 0.08, 0.08)],  # afternoon
	[0.73, Color(0.70, 0.18, 0.02, 0.44)],  # dusk
	[0.78, Color(0.05, 0.04, 0.22, 0.78)],  # post-dusk
	[1.00, Color(0.02, 0.04, 0.18, 0.82)],  # midnight (closes loop)
]

# Per-planet hue tint applied to the RGB channels (not alpha) at noon.
# Multiplied with the sampled overlay colour — shifts mood without altering darkness.
const _PLANET_NOON_TINT := {
	Global.PlanetType.ARID:        Color(1.00, 0.96, 0.84, 1.0),  # dusty yellow
	Global.PlanetType.DESERT:      Color(1.00, 0.94, 0.80, 1.0),  # sandy warm
	Global.PlanetType.OCEANIC:     Color(0.86, 0.96, 1.00, 1.0),  # cool blue sky
	Global.PlanetType.VOLCANIC:    Color(1.00, 0.80, 0.68, 1.0),  # sulphurous red
	Global.PlanetType.TERRESTRIAL: Color(1.00, 1.00, 1.00, 1.0),  # neutral
}

# ── Phase tracking ────────────────────────────────────────────────────────────

const _PHASE_RANGES := {
	"night": [0.00, 0.25],
	"dawn":  [0.25, 0.33],
	"day":   [0.33, 0.70],
	"dusk":  [0.70, 0.78],
	# post-dusk wraps back to night at 0.78
}

var _phase:     String = "day"
var _last_hour: int    = -1

# ── Internal nodes ────────────────────────────────────────────────────────────

var _overlay_layer: CanvasLayer
var _sky_rect:      ColorRect
var _star_node:     _StarField      # inner class defined below
var _clock_label:   Label
var _planet_type:   int = Global.PlanetType.TERRESTRIAL


# ── Setup & lifecycle ─────────────────────────────────────────────────────────

## Call before add_child() so the layer is ready when _ready() fires.
func setup(p_type: int) -> void:
	_planet_type = p_type
	day_duration = DAY_DURATIONS.get(p_type, 600.0)


func _ready() -> void:
	_build_overlay()
	_apply_overlay(time_of_day)


func _process(delta: float) -> void:
	time_of_day = fmod(time_of_day + delta / day_duration, 1.0)
	_apply_overlay(time_of_day)
	_check_phase()
	_check_hour()


# ── Public helpers ────────────────────────────────────────────────────────────

## Current game hour 0–23.
func get_hour() -> int:
	return int(time_of_day * 24.0)


## Formatted time string "HH:MM".
func get_time_string() -> String:
	var h := get_hour()
	var m := int((time_of_day * 24.0 - h) * 60.0)
	return "%02d:%02d" % [h, m]


## Returns the current phase label.
func get_phase() -> String:
	return _phase


## True between dawn and dusk.
func is_daytime() -> bool:
	return time_of_day >= 0.25 and time_of_day < 0.78


## 0.0 (midnight) → 1.0 (noon) brightness proxy — useful for lighting other effects.
func get_brightness() -> float:
	return 1.0 - _sky_rect.color.a


# ── Overlay construction ──────────────────────────────────────────────────────

func _build_overlay() -> void:
	_overlay_layer        = CanvasLayer.new()
	_overlay_layer.layer  = 1
	_overlay_layer.name   = "DayNightLayer"
	add_child(_overlay_layer)

	# Sky tint rect — fills the whole viewport, z_index 0
	_sky_rect = ColorRect.new()
	_sky_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_rect.z_index      = 0
	_overlay_layer.add_child(_sky_rect)

	# Star field — drawn on top of the tint rect so stars stay bright
	_star_node         = _StarField.new()
	_star_node.z_index = 1
	_overlay_layer.add_child(_star_node)

	# Clock label — anchored to top-right corner, above everything else
	_clock_label                    = Label.new()
	_clock_label.z_index            = 10
	_clock_label.anchor_left        = 1.0
	_clock_label.anchor_top         = 0.0
	_clock_label.anchor_right       = 1.0
	_clock_label.anchor_bottom      = 0.0
	_clock_label.offset_left        = -80.0
	_clock_label.offset_top         =   6.0
	_clock_label.offset_right       =  -6.0
	_clock_label.offset_bottom      =  22.0
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_label.add_theme_font_size_override("font_size", Global.fs(11))
	_clock_label.mouse_filter       = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_clock_label)


func _apply_overlay(t: float) -> void:
	var sampled := _sample_keyframes(t)
	# Apply the planet noon tint to the RGB channels only (leave alpha unchanged).
	var tint: Color = _PLANET_NOON_TINT.get(_planet_type, Color.WHITE)
	sampled.r *= tint.r
	sampled.g *= tint.g
	sampled.b *= tint.b
	_sky_rect.color = sampled

	# Stars fade in once the overlay reaches 40% opacity (approaching night).
	var star_alpha := clampf((sampled.a - 0.40) / 0.35, 0.0, 1.0)
	_star_node.modulate.a = star_alpha
	_star_node.queue_redraw()

	# Clock — update text and tint colour to match the current phase.
	_clock_label.text = get_time_string()
	var clock_color: Color
	match _time_to_phase(t):
		"night": clock_color = Color(0.55, 0.65, 0.90, 0.80)   # dim blue-white
		"dawn":  clock_color = Color(1.00, 0.75, 0.35, 0.95)   # warm gold
		"dusk":  clock_color = Color(1.00, 0.65, 0.25, 0.95)   # amber
		_:       clock_color = Color(1.00, 1.00, 1.00, 0.90)   # bright white (day)
	_clock_label.add_theme_color_override("font_color", clock_color)


# ── Keyframe interpolation ────────────────────────────────────────────────────

func _sample_keyframes(t: float) -> Color:
	for i in range(_BASE_KEYFRAMES.size() - 1):
		var t0: float  = _BASE_KEYFRAMES[i][0]
		var t1: float  = _BASE_KEYFRAMES[i + 1][0]
		if t >= t0 and t < t1:
			var local_t := (t - t0) / (t1 - t0)
			return (_BASE_KEYFRAMES[i][1] as Color).lerp(
				_BASE_KEYFRAMES[i + 1][1] as Color, local_t)
	return _BASE_KEYFRAMES[0][1]


# ── Phase / hour tracking ─────────────────────────────────────────────────────

func _check_phase() -> void:
	var new_phase := _time_to_phase(time_of_day)
	if new_phase != _phase:
		_phase = new_phase
		phase_changed.emit(_phase)


func _time_to_phase(t: float) -> String:
	if t >= 0.78 or t < 0.25:
		return "night"
	elif t < 0.33:
		return "dawn"
	elif t < 0.70:
		return "day"
	else:
		return "dusk"


func _check_hour() -> void:
	var h := get_hour()
	if h != _last_hour:
		_last_hour = h
		hour_changed.emit(h)


# ── Inner class: star field ───────────────────────────────────────────────────

class _StarField extends Node2D:
	## Procedurally placed star dots drawn in viewport space.
	## Sits above the tint rect on z_index 1.  Parent controls modulate.a.

	const STAR_COUNT  := 80
	const MIN_SIZE    := 1.0
	const MAX_SIZE    := 2.5

	var _positions: PackedVector2Array
	var _sizes:     PackedFloat32Array
	var _brightnesses: PackedFloat32Array

	func _ready() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 88675123   # fixed seed — same stars every session

		# Use the actual window pixel size, not the canvas viewport rect.
		# get_visible_rect() returns the base canvas resolution which is smaller
		# than the window when stretch mode is active — causing stars to cluster
		# in the upper-left corner instead of filling the screen.
		var vp := Vector2(DisplayServer.window_get_size())
		_positions    = PackedVector2Array()
		_sizes        = PackedFloat32Array()
		_brightnesses = PackedFloat32Array()

		for _i in STAR_COUNT:
			_positions.append(Vector2(
				rng.randf_range(0.0, vp.x),
				rng.randf_range(0.0, vp.y)
			))
			_sizes.append(rng.randf_range(MIN_SIZE, MAX_SIZE))
			_brightnesses.append(rng.randf_range(0.70, 1.00))

	func _draw() -> void:
		for i in _positions.size():
			var b := _brightnesses[i]
			var s := _sizes[i]
			draw_rect(
				Rect2(_positions[i] - Vector2(s * 0.5, s * 0.5), Vector2(s, s)),
				Color(b, b, b + 0.15, 1.0)   # very slightly blue-white
			)
