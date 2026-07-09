extends Node

## Main menu: title, scrollable intro story, New Game / Exit buttons.
## The space background reuses SpacecraftBackground via a CanvasLayer.

# ── Palette (matches the rest of the game's UI) ───────────────────────────────
const COLOR_CYAN    := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_CAUTION := Color(1.00, 0.85, 0.10, 1.0)
const COLOR_DANGER  := Color(1.00, 0.25, 0.20, 1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.60, 1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_DIM     := Color(0.30, 0.35, 0.40, 1.0)

const CARD_BG    := Color(0.030, 0.040, 0.070, 0.94)
const CARD_BORDER := Color(0.20, 0.90, 0.90, 0.40)
const SEP_COLOR   := Color(0.20, 0.90, 0.90, 0.18)

# ── Intro text ────────────────────────────────────────────────────────────────
const INTRO_TEXT := \
"MISSION LOG — STARDATE 2387.157\n" + \
"VESSEL: UES PROMETHEUS  —  DEEP EXPLORATION CLASS\n" + \
"\n" + \
"Seventy-two hours have passed since the Prometheus " + \
"dropped out of hyperspace at an uncharted position. " + \
"The navigation array is partially restored, but the " + \
"star charts show nothing familiar — only a vast, " + \
"unmapped frontier stretching in every direction.\n" + \
"\n" + \
"The silence between stars is absolute.\n" + \
"\n" + \
"Six crew members survived the transit. " + \
"Life support holds steady, the reactor is stable, " + \
"and the shuttle bay is fully stocked. " + \
"Whatever went wrong during the jump, the ship is still flyable.\n" + \
"\n" + \
"Somewhere out there, across systems we have no names for, " + \
"is a path home. It begins with what we find on the first " + \
"planet below.\n" + \
"\n" + \
"Your crew is waiting, Commander."

const TYPEWRITER_CHARS_PER_TICK := 2     # characters revealed per timer tick
const TYPEWRITER_INTERVAL       := 0.025  # seconds between ticks

var _intro_label:   Label
var _skip_hint:     Label
var _tw_timer:      Timer
var _chars_shown:   int  = 0
var _tw_finished:   bool = false


func _ready() -> void:
	# Set a decorative planet/seed so SpacecraftBackground has something to draw.
	if Global.system_seed < 0:
		Global.system_seed = 0x4563A2
	if int(Global.planet_type) < 0:
		Global.planet_type = Global.PlanetType.TERRESTRIAL

	_build_background()
	_build_ui()
	_start_typewriter()


func _unhandled_input(event: InputEvent) -> void:
	# Any key or click skips the typewriter to the end.
	if not _tw_finished and event.is_pressed():
		_finish_typewriter()
		get_viewport().set_input_as_handled()


# ── Background ────────────────────────────────────────────────────────────────

func _build_background() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var bg: Node2D = load("res://scripts/spacecraft_background.gd").new()
	layer.add_child(bg)


# ── UI tree ───────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	# Full-screen transparent control — captures nothing, lets background show.
	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root_ctrl)

	# CenterContainer positions the card in the viewport centre.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.add_child(center)

	# Outer card
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(660, 0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color          = CARD_BG
	card_style.border_color      = CARD_BORDER
	card_style.border_width_left   = 1
	card_style.border_width_right  = 1
	card_style.border_width_top    = 1
	card_style.border_width_bottom = 1
	card_style.corner_radius_top_left     = 3
	card_style.corner_radius_top_right    = 3
	card_style.corner_radius_bottom_left  = 3
	card_style.corner_radius_bottom_right = 3
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   28)
	margin.add_theme_constant_override("margin_right",  28)
	margin.add_theme_constant_override("margin_top",    24)
	margin.add_theme_constant_override("margin_bottom", 24)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	margin.add_child(vbox)

	_add_title_block(vbox)
	_add_separator(vbox, 14, 10)
	_add_intro_block(vbox)
	_add_separator(vbox, 10, 14)
	_add_button_row(vbox)


func _add_title_block(parent: VBoxContainer) -> void:
	# Game title
	var title := Label.new()
	title.text = "ECHOES OF SILENCE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", COLOR_CYAN)
	parent.add_child(title)

	_add_spacer(parent, 4)

	# Tagline
	var tagline := Label.new()
	tagline.text = "A SPACE EXPLORATION STORY"
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.add_theme_font_size_override("font_size", 11)
	tagline.add_theme_color_override("font_color", COLOR_KEY)
	parent.add_child(tagline)

	_add_spacer(parent, 6)

	# Version / build hint
	var ver := Label.new()
	ver.text = "EARLY ACCESS  —  BUILD 0.1"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 9)
	ver.add_theme_color_override("font_color", COLOR_DIM)
	parent.add_child(ver)


func _add_intro_block(parent: VBoxContainer) -> void:
	# Section header
	var hdr := Label.new()
	hdr.text = "MISSION BRIEFING"
	hdr.add_theme_font_size_override("font_size", 9)
	hdr.add_theme_color_override("font_color", COLOR_KEY)
	parent.add_child(hdr)

	_add_spacer(parent, 6)

	# Scrollable text area
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 230)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode   = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(scroll)

	_intro_label = Label.new()
	_intro_label.text = INTRO_TEXT
	_intro_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intro_label.add_theme_font_size_override("font_size", 11)
	_intro_label.add_theme_color_override("font_color", COLOR_LIGHT)
	_intro_label.visible_characters = 0
	scroll.add_child(_intro_label)

	_add_spacer(parent, 8)

	# Hint shown while typewriter is running
	_skip_hint = Label.new()
	_skip_hint.text = "[ PRESS ANY KEY TO SKIP ]"
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_hint.add_theme_font_size_override("font_size", 8)
	_skip_hint.add_theme_color_override("font_color", COLOR_DIM)
	parent.add_child(_skip_hint)


func _add_button_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	parent.add_child(row)

	var new_game_btn := _make_button("NEW GAME", COLOR_CYAN)
	new_game_btn.custom_minimum_size = Vector2(180, 36)
	new_game_btn.pressed.connect(_on_new_game)
	row.add_child(new_game_btn)

	var customize_btn := _make_button("CUSTOMIZE", COLOR_CAUTION)
	customize_btn.custom_minimum_size = Vector2(150, 36)
	customize_btn.pressed.connect(_on_customize)
	row.add_child(customize_btn)

	var exit_btn := _make_button("EXIT", COLOR_DANGER)
	exit_btn.custom_minimum_size = Vector2(120, 36)
	exit_btn.pressed.connect(_on_exit)
	row.add_child(exit_btn)


# ── Typewriter ────────────────────────────────────────────────────────────────

func _start_typewriter() -> void:
	_chars_shown = 0
	_intro_label.visible_characters = 0
	_tw_finished = false
	_tw_timer = Timer.new()
	_tw_timer.wait_time = TYPEWRITER_INTERVAL
	_tw_timer.one_shot  = false
	_tw_timer.timeout.connect(_on_typewriter_tick)
	add_child(_tw_timer)
	_tw_timer.start()


func _on_typewriter_tick() -> void:
	_chars_shown += TYPEWRITER_CHARS_PER_TICK
	_intro_label.visible_characters = _chars_shown
	if _chars_shown >= _intro_label.text.length():
		_finish_typewriter()


func _finish_typewriter() -> void:
	_tw_finished = true
	_tw_timer.stop()
	_intro_label.visible_characters = -1   # show all
	if _skip_hint != null:
		_skip_hint.visible = false


# ── Button actions ────────────────────────────────────────────────────────────

func _on_new_game() -> void:
	get_tree().change_scene_to_file("res://scenes/spacecraft_base.tscn")


func _on_customize() -> void:
	get_tree().change_scene_to_file("res://scenes/customize.tscn")


func _on_exit() -> void:
	get_tree().quit()


# ── Helpers ───────────────────────────────────────────────────────────────────

func _add_separator(parent: VBoxContainer, margin_top: int, margin_bottom: int) -> void:
	_add_spacer(parent, margin_top)
	var sep := HSeparator.new()
	sep.add_theme_color_override("color", SEP_COLOR)
	parent.add_child(sep)
	_add_spacer(parent, margin_bottom)


func _add_spacer(parent: VBoxContainer, height: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	parent.add_child(spacer)


func _make_button(label_text: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.add_theme_font_size_override("font_size", 12)
	btn.add_theme_color_override("font_color",          accent)
	btn.add_theme_color_override("font_hover_color",    COLOR_LIGHT)
	btn.add_theme_color_override("font_pressed_color",  COLOR_LIGHT)
	btn.add_theme_color_override("font_focus_color",    accent)
	btn.add_theme_stylebox_override("normal",   _btn_style(accent, 0.35, Color(0.05, 0.07, 0.10)))
	btn.add_theme_stylebox_override("hover",    _btn_style(accent, 0.85, Color(0.08, 0.16, 0.20)))
	btn.add_theme_stylebox_override("pressed",  _btn_style(accent, 1.00, Color(0.14, 0.28, 0.32)))
	btn.add_theme_stylebox_override("focus",    _btn_style(accent, 0.55, Color(0.05, 0.07, 0.10)))
	return btn


func _btn_style(border: Color, border_alpha: float, bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color            = bg
	s.border_color        = Color(border.r, border.g, border.b, border_alpha)
	s.border_width_left   = 1
	s.border_width_right  = 1
	s.border_width_top    = 1
	s.border_width_bottom = 1
	s.corner_radius_top_left     = 2
	s.corner_radius_top_right    = 2
	s.corner_radius_bottom_left  = 2
	s.corner_radius_bottom_right = 2
	s.content_margin_left   = 12.0
	s.content_margin_right  = 12.0
	s.content_margin_top    = 8.0
	s.content_margin_bottom = 8.0
	return s
