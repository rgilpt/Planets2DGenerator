class_name SkillSelectPanel
extends Control

## Full-screen overlay for spending 10 starting skill points across 8 skills.
## Shown after "NEW GAME" is pressed. Emits start_requested when confirmed.

signal start_requested(skill_levels: Dictionary)
signal back_requested

const TOTAL_POINTS := 10
const MAX_BONUS    := 5   # extra points per skill (base 1 → max 6)

const COLOR_CYAN   := Color(0.20, 0.90, 0.90)
const COLOR_LIGHT  := Color(0.88, 0.88, 0.88)
const COLOR_DIM    := Color(0.35, 0.40, 0.45)
const COLOR_GREEN  := Color(0.20, 1.00, 0.40)
const COLOR_WARN   := Color(1.00, 0.80, 0.20)
const COLOR_BG     := Color(0.015, 0.020, 0.040, 0.96)

const SKILLS: Array = [
	["strength",    "Carry capacity and physical endurance"],
	["piloting",    "Shuttle handling and fuel efficiency"],
	["navigation",  "Star chart reading and route optimisation"],
	["biology",     "Medical treatment and life science analysis"],
	["engineering", "Repair speed and fabrication quality"],
	["science",     "Sample analysis and research pace"],
	["cooking",     "Crew morale from prepared meals"],
	["sculpting",   "Craft art from recovered minerals"],
]

var _allocation: Dictionary = {}   # skill_name → extra points (0–MAX_BONUS)
var _remaining:  int = TOTAL_POINTS

var _points_lbl:  Label = null
var _start_btn:   Button = null
var _minus_btns:  Dictionary = {}
var _plus_btns:   Dictionary = {}
var _level_lbls:  Dictionary = {}


func _ready() -> void:
	for entry in SKILLS:
		_allocation[entry[0]] = 0
	_build_ui()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Dim background
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = COLOR_BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	# ── Title ──────────────────────────────────────────────────────────────────
	var title := Label.new()
	title.text = "CHARACTER SKILLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(15))
	title.add_theme_color_override("font_color", COLOR_CYAN)
	vbox.add_child(title)

	vbox.add_child(_hsep())

	# ── Points counter ────────────────────────────────────────────────────────
	var pts_row := HBoxContainer.new()
	pts_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pts_row.add_theme_constant_override("separation", 6)
	vbox.add_child(pts_row)

	var pts_prefix := Label.new()
	pts_prefix.text = "Points remaining:"
	pts_prefix.add_theme_font_size_override("font_size", Global.fs(12))
	pts_prefix.add_theme_color_override("font_color", COLOR_DIM)
	pts_row.add_child(pts_prefix)

	_points_lbl = Label.new()
	_points_lbl.add_theme_font_size_override("font_size", Global.fs(14))
	pts_row.add_child(_points_lbl)

	var pts_suffix := Label.new()
	pts_suffix.text = "/ %d" % TOTAL_POINTS
	pts_suffix.add_theme_font_size_override("font_size", Global.fs(12))
	pts_suffix.add_theme_color_override("font_color", COLOR_DIM)
	pts_row.add_child(pts_suffix)

	vbox.add_child(_hsep())

	# ── Skill rows (scrollable) ───────────────────────────────────────────────
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size        = Vector2(0, 240)
	scroll.size_flags_vertical        = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode     = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var grid := VBoxContainer.new()
	grid.add_theme_constant_override("separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)

	for entry: Array in SKILLS:
		var skill_name: String = entry[0]
		var skill_desc: String = entry[1]

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		grid.add_child(row)

		var name_lbl := Label.new()
		name_lbl.text = skill_name.capitalize()
		name_lbl.custom_minimum_size = Vector2(110, 0)
		name_lbl.add_theme_font_size_override("font_size", Global.fs(11))
		name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
		row.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = skill_desc
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		desc_lbl.add_theme_color_override("font_color", COLOR_DIM)
		desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(desc_lbl)

		var minus_btn := Button.new()
		minus_btn.text = "−"
		minus_btn.custom_minimum_size = Vector2(28, 0)
		minus_btn.add_theme_font_size_override("font_size", Global.fs(14))
		var _sn := skill_name
		minus_btn.pressed.connect(func() -> void: _on_minus(_sn))
		row.add_child(minus_btn)
		_minus_btns[skill_name] = minus_btn

		var level_lbl := Label.new()
		level_lbl.custom_minimum_size = Vector2(24, 0)
		level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		level_lbl.add_theme_font_size_override("font_size", Global.fs(13))
		level_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		row.add_child(level_lbl)
		_level_lbls[skill_name] = level_lbl

		var plus_btn := Button.new()
		plus_btn.text = "+"
		plus_btn.custom_minimum_size = Vector2(28, 0)
		plus_btn.add_theme_font_size_override("font_size", Global.fs(14))
		var _sn2 := skill_name
		plus_btn.pressed.connect(func() -> void: _on_plus(_sn2))
		row.add_child(plus_btn)
		_plus_btns[skill_name] = plus_btn

	vbox.add_child(_hsep())

	# ── Footer buttons ────────────────────────────────────────────────────────
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	vbox.add_child(footer)

	var reset_btn := Button.new()
	reset_btn.text = "Reset"
	reset_btn.pressed.connect(_on_reset)
	footer.add_child(reset_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var back_btn := Button.new()
	back_btn.text = "Back"
	back_btn.pressed.connect(func() -> void: back_requested.emit())
	footer.add_child(back_btn)

	_start_btn = Button.new()
	_start_btn.text = "Start Game"
	_start_btn.add_theme_color_override("font_color", COLOR_CYAN)
	_start_btn.pressed.connect(_on_start)
	footer.add_child(_start_btn)

	_refresh_display()


func _on_minus(skill_name: String) -> void:
	if _allocation[skill_name] <= 0:
		return
	_allocation[skill_name] -= 1
	_remaining += 1
	_refresh_display()


func _on_plus(skill_name: String) -> void:
	if _remaining <= 0 or _allocation[skill_name] >= MAX_BONUS:
		return
	_allocation[skill_name] += 1
	_remaining -= 1
	_refresh_display()


func _on_reset() -> void:
	for skill_name: String in _allocation:
		_allocation[skill_name] = 0
	_remaining = TOTAL_POINTS
	_refresh_display()


func _on_start() -> void:
	var result: Dictionary = {}
	for skill_name: String in _allocation:
		result[skill_name] = 1 + _allocation[skill_name]
	start_requested.emit(result)


func _refresh_display() -> void:
	# Points label
	if _points_lbl != null:
		_points_lbl.text = str(_remaining)
		if _remaining == 0:
			_points_lbl.add_theme_color_override("font_color", COLOR_GREEN)
		elif _remaining <= 3:
			_points_lbl.add_theme_color_override("font_color", COLOR_WARN)
		else:
			_points_lbl.add_theme_color_override("font_color", COLOR_CYAN)

	# Per-skill controls
	for skill_name: String in _allocation:
		var bonus: int = _allocation[skill_name]
		var level: int = 1 + bonus

		if _level_lbls.has(skill_name):
			_level_lbls[skill_name].text = str(level)

		if _minus_btns.has(skill_name):
			_minus_btns[skill_name].disabled = bonus <= 0

		if _plus_btns.has(skill_name):
			_plus_btns[skill_name].disabled = (_remaining <= 0 or bonus >= MAX_BONUS)

	# Start button enabled once all points spent (optional — allow partial spend)
	if _start_btn != null:
		_start_btn.disabled = false


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep
