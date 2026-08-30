class_name PauseMenu
extends CanvasLayer

## In-game pause overlay. Spawned by player.gd on ESC.
## Pauses the scene tree while visible; unpauses on close.
##
## player.gd creates it:
##   var menu := PauseMenu.new()
##   get_tree().current_scene.add_child(menu)
##   get_tree().paused = true

# ── Palette (identical to main_menu.gd) ──────────────────────────────────────
const COLOR_CYAN    := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_CAUTION := Color(1.00, 0.85, 0.10, 1.0)
const COLOR_DANGER  := Color(1.00, 0.25, 0.20, 1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.60, 1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_DIM     := Color(0.30, 0.35, 0.40, 1.0)
const CARD_BG       := Color(0.030, 0.040, 0.070, 0.97)
const CARD_BORDER   := Color(0.20, 0.90, 0.90, 0.40)
const SEP_COLOR     := Color(0.20, 0.90, 0.90, 0.15)


func _ready() -> void:
	layer        = 15
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("toggle_pause"):
		_resume()
		get_viewport().set_input_as_handled()


# ── Build ─────────────────────────────────────────────────────────────────────

func _build() -> void:
	# Dimming overlay — absorbs all clicks so the game world isn't clickable
	var overlay := ColorRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color        = Color(0.0, 0.0, 0.0, 0.55)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(250, 0)
	var sbox := StyleBoxFlat.new()
	sbox.bg_color     = CARD_BG
	sbox.border_color = CARD_BORDER
	for p in ["border_width_left", "border_width_right",
			  "border_width_top",  "border_width_bottom"]:
		sbox.set(p, 1)
	for p in ["corner_radius_top_left", "corner_radius_top_right",
			  "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		sbox.set(p, 4)
	card.add_theme_stylebox_override("panel", sbox)
	center.add_child(card)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Title
	var title := Label.new()
	title.text                = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(22))
	title.add_theme_color_override("font_color", COLOR_CYAN)
	vbox.add_child(title)

	_add_sep(vbox)
	_add_spacer(vbox, 4)

	_add_btn(vbox, "RESUME",     COLOR_CYAN,    _resume)
	_add_btn(vbox, "SAVE GAME",  COLOR_KEY,     _open_save)
	_add_btn(vbox, "LOAD GAME",  COLOR_KEY,     _open_load)

	_add_sep(vbox)
	_add_music_slider(vbox)

	_add_sep(vbox)

	_add_btn(vbox, "MAIN MENU",  COLOR_CAUTION, _main_menu)
	_add_btn(vbox, "EXIT GAME",  COLOR_DANGER,  _exit)


func _add_sep(parent: VBoxContainer) -> void:
	_add_spacer(parent, 2)
	var sep := HSeparator.new()
	sep.add_theme_color_override("color", SEP_COLOR)
	parent.add_child(sep)
	_add_spacer(parent, 2)


func _add_spacer(parent: VBoxContainer, h: int) -> void:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	parent.add_child(s)


func _add_music_slider(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = "MUSIC"
	lbl.add_theme_font_size_override("font_size", Global.fs(10))
	lbl.add_theme_color_override("font_color", COLOR_KEY)
	lbl.custom_minimum_size = Vector2(56, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step      = 0.05
	slider.value     = Global.music_volume
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v: float) -> void:
		Global.music_volume = v
		Global.apply_music_volume()
		Global.save_player_data())
	row.add_child(slider)


func _add_btn(parent: VBoxContainer, label_text: String,
			  accent: Color, callback: Callable) -> void:
	var btn := Button.new()
	btn.text                    = label_text
	btn.size_flags_horizontal   = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", Global.fs(12))
	btn.add_theme_color_override("font_color",         accent)
	btn.add_theme_color_override("font_hover_color",   COLOR_LIGHT)
	btn.add_theme_color_override("font_pressed_color", COLOR_LIGHT)

	var s_n := _flat(Color(0.04, 0.06, 0.10), Color(accent.r, accent.g, accent.b, 0.28), 2)
	var s_h := _flat(Color(0.07, 0.13, 0.17), accent, 2)
	btn.add_theme_stylebox_override("normal",  s_n)
	btn.add_theme_stylebox_override("hover",   s_h)
	btn.add_theme_stylebox_override("pressed", s_h)
	btn.add_theme_stylebox_override("focus",   s_n)

	btn.pressed.connect(callback)
	parent.add_child(btn)


# ── Actions ───────────────────────────────────────────────────────────────────

func _resume() -> void:
	get_tree().paused = false
	queue_free()


func _open_save() -> void:
	var panel := SaveLoadPanel.new("save")
	panel.closed.connect(func() -> void: pass)   # panel frees itself
	add_child(panel)


func _open_load() -> void:
	var panel := SaveLoadPanel.new("load")
	add_child(panel)


func _main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _exit() -> void:
	get_tree().quit()


# ── Style helper ──────────────────────────────────────────────────────────────

func _flat(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color     = bg
	s.border_color = border
	for p in ["border_width_left", "border_width_right",
			  "border_width_top",  "border_width_bottom"]:
		s.set(p, 1)
	for p in ["corner_radius_top_left", "corner_radius_top_right",
			  "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		s.set(p, radius)
	s.content_margin_left  = 16.0
	s.content_margin_right = 16.0
	s.content_margin_top   = 11.0
	s.content_margin_bottom = 11.0
	return s
