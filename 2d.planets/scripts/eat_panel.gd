class_name EatPanel
extends Control

## Full-screen eating overlay.  Animates for EAT_DURATION seconds while
## progressively restoring food and mood.  Cannot be interrupted.
## Emits eat_finished when done and auto-hides.
##
## Torres cooking bonus: if a Medic named Torres is aboard, meals restore
## extra food and give a larger mood lift.

signal eat_finished

const EAT_DURATION   := 3.0   # real-time seconds
const DRINK_DURATION := 2.0   # real-time seconds — shorter social break

const COLOR_CYAN   := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_DIM    := Color(0.30, 0.35, 0.40, 1.0)
const COLOR_FOOD   := Color(0.88, 0.58, 0.20, 1.0)
const COLOR_MOOD   := Color(0.40, 0.80, 0.55, 1.0)
const COLOR_DRINK  := Color(0.15, 0.85, 0.90, 1.0)
const COLOR_WARN   := Color(1.00, 0.70, 0.20, 1.0)
const COLOR_DANGER := Color(1.00, 0.30, 0.25, 1.0)

## Amount of food restored by a standard meal.
const BASE_FOOD_RESTORE := 40.0
## Extra food from Torres's cooking.
const TORRES_FOOD_BONUS := 10.0
## Mood restored by any meal (eating together is good for morale).
var BASE_MOOD_RESTORE: float =  5.0
## Extra mood from Torres's cooking.
var TORRES_MOOD_BONUS: float =  8.0
## Mood restored by a non-alcoholic drink.
var BASE_DRINK_MOOD:   float = 12.0

var _vitals:       VitalsComponent = null
var _food_restore: float = BASE_FOOD_RESTORE
var _mood_restore: float = 5.0
var _label:        String = "Galley"
var _elapsed:      float  = 0.0
var _done:         bool   = false
var _is_drink:     bool   = false
var _duration:     float  = EAT_DURATION

var _progress_bar: ProgressBar = null
var _food_bar:     ProgressBar = null
var _mood_bar:     ProgressBar = null
var _food_lbl:     Label       = null
var _mood_lbl:     Label       = null
var _status_lbl:   Label       = null
var _icon_lbl:     Label       = null


func start(vitals: VitalsComponent, food_restore: float, mood_restore: float,
		meal_label: String) -> void:
	_vitals       = vitals
	_food_restore = food_restore
	_mood_restore = mood_restore
	_label        = meal_label
	_elapsed      = 0.0
	_done         = false
	_is_drink     = false
	_duration     = EAT_DURATION
	_build_ui()
	set_process(true)
	visible = true


## Show the drink overlay.  No food is restored — only mood.
func start_drink(vitals: VitalsComponent, mood_restore: float,
		drink_label: String) -> void:
	_vitals       = vitals
	_food_restore = 0.0
	_mood_restore = mood_restore
	_label        = drink_label
	_elapsed      = 0.0
	_done         = false
	_is_drink     = true
	_duration     = DRINK_DURATION
	_build_ui()
	set_process(true)
	visible = true


func _ready() -> void:
	BASE_MOOD_RESTORE = Global.bget("mood", "eat_mood_restore",   BASE_MOOD_RESTORE)
	TORRES_MOOD_BONUS = Global.bget("mood", "chef_quality_bonus", TORRES_MOOD_BONUS)
	BASE_DRINK_MOOD   = Global.bget("mood", "drink_mood_restore", BASE_DRINK_MOOD)
	_mood_restore     = BASE_MOOD_RESTORE
	set_process(false)
	visible = false


func _process(delta: float) -> void:
	if _done or _vitals == null:
		return

	_elapsed = minf(_elapsed + delta, _duration)

	var frac := delta / _duration
	if _is_drink:
		_vitals.restore_mood(_mood_restore * frac)
	else:
		_vitals.eat(_food_restore * frac, _mood_restore * frac)

	_update_ui()

	if _elapsed >= _duration:
		_finish()


func _update_ui() -> void:
	if _progress_bar != null:
		_progress_bar.value = (_elapsed / _duration) * 100.0

	if _vitals == null:
		return

	if _food_bar != null:
		_food_bar.value = _vitals.food
	if _food_lbl != null:
		_food_lbl.text = "Food  %.0f / 100" % _vitals.food

	if _mood_bar != null:
		_mood_bar.value = _vitals.mood
	if _mood_lbl != null:
		_mood_lbl.text = "Mood  %.0f / 100" % _vitals.mood

	# Animate icon
	if _icon_lbl != null:
		if _is_drink:
			var frames := ["〰", "≈", "〰", "≈"]
			_icon_lbl.text = frames[int(_elapsed * 4.0) % frames.size()]
		else:
			var frames := ["▲", "●", "▼", "●"]
			_icon_lbl.text = frames[int(_elapsed * 4.0) % frames.size()]


func _finish() -> void:
	_done = true
	set_process(false)
	var accent := COLOR_DRINK if _is_drink else COLOR_FOOD
	if _status_lbl != null:
		_status_lbl.text = "Done." if _is_drink else "Meal complete."
		_status_lbl.add_theme_color_override("font_color", accent)
	if _icon_lbl != null:
		_icon_lbl.text = "★"
	await get_tree().create_timer(1.0).timeout
	eat_finished.emit()
	visible = false


# ── UI ────────────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_progress_bar = null
	_food_bar     = null
	_mood_bar     = null
	_food_lbl     = null
	_mood_lbl     = null
	_status_lbl   = null
	_icon_lbl     = null

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bd := ColorRect.new()
	bd.color = Color(0.0, 0.02, 0.04, 0.82)
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bd)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(340, 240)
	var accent  := COLOR_DRINK if _is_drink else COLOR_FOOD

	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.05, 0.06, 0.08, 0.97)
	sty.border_color = Color(accent, 0.45)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", sty)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	# Icon
	_icon_lbl = Label.new()
	_icon_lbl.text = "〰" if _is_drink else "▲"
	_icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_icon_lbl.add_theme_font_size_override("font_size", Global.fs(22))
	_icon_lbl.add_theme_color_override("font_color", Color(accent, 0.85))
	vbox.add_child(_icon_lbl)

	# Title
	var title := Label.new()
	title.text = "HAVING A DRINK" if _is_drink else "EATING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(13))
	title.add_theme_color_override("font_color", COLOR_CYAN)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = _label
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", Global.fs(8))
	subtitle.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(subtitle)

	# Duration progress
	_progress_bar = _make_bar(Color(accent, 0.55), 280, 6)
	vbox.add_child(_progress_bar)

	_add_div(vbox)

	# Food bar — hidden during a drink
	if not _is_drink:
		_food_lbl = _make_stat_label("Food  %.0f / 100" % (_vitals.food if _vitals else 0.0),
			COLOR_FOOD)
		vbox.add_child(_food_lbl)
		_food_bar = _make_bar(COLOR_FOOD, 280, 10)
		_food_bar.max_value = 100.0
		_food_bar.value     = _vitals.food if _vitals != null else 0.0
		vbox.add_child(_food_bar)

	# Mood bar
	_mood_lbl = _make_stat_label("Mood  %.0f / 100" % (_vitals.mood if _vitals else 0.0),
		COLOR_MOOD)
	vbox.add_child(_mood_lbl)
	_mood_bar = _make_bar(COLOR_MOOD, 280, 10)
	_mood_bar.max_value = 100.0
	_mood_bar.value     = _vitals.mood if _vitals != null else 0.0
	vbox.add_child(_mood_bar)

	_add_div(vbox)

	_status_lbl = Label.new()
	_status_lbl.text = "Cannot interrupt." if _is_drink else "Cannot interrupt meal."
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	_status_lbl.add_theme_color_override("font_color", COLOR_WARN)
	vbox.add_child(_status_lbl)


func _make_bar(color: Color, w: float, h: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value           = 0.0
	bar.max_value           = 100.0
	bar.value               = 0.0
	bar.custom_minimum_size = Vector2(w, h)
	bar.show_percentage     = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(2)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.14, 1.0)
	bg.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill",       fill)
	bar.add_theme_stylebox_override("background", bg)
	return bar


func _make_stat_label(text: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", Global.fs(8))
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _add_div(parent: VBoxContainer) -> void:
	var cr := ColorRect.new()
	cr.color = Color(COLOR_FOOD, 0.15)
	cr.custom_minimum_size = Vector2(0, 1)
	parent.add_child(cr)
