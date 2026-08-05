class_name SaveLoadPanel
extends CanvasLayer

## Reusable save / load slot picker.
##
## Usage:
##   var panel := SaveLoadPanel.new("save")   # or "load"
##   add_child(panel)

signal closed

# ── Palette (identical to main_menu.gd) ──────────────────────────────────────
const COLOR_CYAN    := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_CAUTION := Color(1.00, 0.85, 0.10, 1.0)
const COLOR_DANGER  := Color(1.00, 0.25, 0.20, 1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.60, 1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_DIM     := Color(0.30, 0.35, 0.40, 1.0)
const CARD_BG       := Color(0.030, 0.040, 0.070, 0.97)
const CARD_BORDER   := Color(0.20, 0.90, 0.90, 0.40)
const SLOT_BG       := Color(0.040, 0.055, 0.095, 1.0)
const SLOT_BORDER   := Color(0.20, 0.90, 0.90, 0.22)
const SLOT_HOVER_BG := Color(0.06,  0.10,  0.16,  1.0)

var mode: String = "save"   # "save" | "load"

# Invisible click-catcher buttons — one per slot
var _slot_btns:     Array[Button] = []
# Visual panels — updated on hover
var _slot_visuals:  Array[PanelContainer] = []

var _confirm_panel: Control = null
var _confirm_label: Label   = null
var _confirm_slot:  int     = -1


func _init(p_mode: String = "save") -> void:
	mode = p_mode


func _ready() -> void:
	layer        = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


# ── Build ─────────────────────────────────────────────────────────────────────

func _build() -> void:
	var overlay := ColorRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color        = Color(0.0, 0.0, 0.0, 0.65)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 0)
	card.add_theme_stylebox_override("panel", _flat(CARD_BG, CARD_BORDER, 3))
	center.add_child(card)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	_add_title(vbox)
	_add_slot_row(vbox)
	_add_confirm_area(vbox)
	_add_footer(vbox)


func _add_title(parent: VBoxContainer) -> void:
	var lbl := Label.new()
	lbl.text                 = "SAVE GAME" if mode == "save" else "LOAD GAME"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", Global.fs(18))
	lbl.add_theme_color_override("font_color", COLOR_CYAN)
	parent.add_child(lbl)

	var sep := HSeparator.new()
	sep.add_theme_color_override("color", Color(0.20, 0.90, 0.90, 0.18))
	parent.add_child(sep)


func _add_slot_row(parent: VBoxContainer) -> void:
	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	parent.add_child(hbox)

	for i in range(3):
		hbox.add_child(_build_slot(i))


func _build_slot(slot: int) -> Control:
	var info:   Dictionary = SaveManager.get_slot_info(slot)
	var exists: bool       = SaveManager.slot_exists(slot)

	# Wrapper: sizes the slot card
	var wrapper := Control.new()
	wrapper.custom_minimum_size = Vector2(210, 148)

	# ── Visual layer (click-through) ──────────────────────────────────────────
	var visual := PanelContainer.new()
	visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_theme_stylebox_override("panel", _flat(SLOT_BG, SLOT_BORDER, 3))
	wrapper.add_child(visual)
	_slot_visuals.append(visual)

	var vm := MarginContainer.new()
	vm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		vm.add_theme_constant_override("margin_" + side, 10)
	visual.add_child(vm)

	var inner := VBoxContainer.new()
	inner.alignment    = BoxContainer.ALIGNMENT_CENTER
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 6)
	vm.add_child(inner)

	# Slot number header
	var slot_lbl := _vlabel("SLOT %d" % (slot + 1), 10,
							COLOR_CYAN if exists else COLOR_DIM)
	inner.add_child(slot_lbl)

	if exists:
		var div := HSeparator.new()
		div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		div.add_theme_color_override("color", SLOT_BORDER)
		inner.add_child(div)

		var ts_full: String = str(info.get("timestamp", ""))
		var ts_date: String = ts_full.split("T")[0] if "T" in ts_full else ts_full
		inner.add_child(_vlabel(ts_date, 9, COLOR_DIM))

		var pt_secs := float(info.get("play_time", 0.0))
		var h: int   = int(pt_secs / 3600.0)
		var m: int   = int(fmod(pt_secs, 3600.0) / 60.0)
		inner.add_child(_vlabel("%dh %02dm played" % [h, m], 13, COLOR_LIGHT))
		inner.add_child(_vlabel(
			"Systems visited: %d" % int(info.get("systems_visited", 1)),
			9, COLOR_KEY))
	else:
		inner.add_child(_vlabel("[ EMPTY ]", 11, COLOR_DIM))

	# ── Click layer (transparent button on top) ───────────────────────────────
	var btn := Button.new()
	btn.flat = true
	btn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Completely transparent styleboxes — the visual panel shows through
	var e := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal",   e)
	btn.add_theme_stylebox_override("hover",    e)
	btn.add_theme_stylebox_override("pressed",  e)
	btn.add_theme_stylebox_override("focus",    e)
	btn.add_theme_stylebox_override("disabled", e)

	if mode == "load" and not exists:
		btn.disabled = true

	var idx := _slot_btns.size()
	_slot_btns.append(btn)

	btn.mouse_entered.connect(_on_slot_hover.bind(idx, true))
	btn.mouse_exited.connect(_on_slot_hover.bind(idx, false))
	btn.pressed.connect(_on_slot_pressed.bind(slot))

	wrapper.add_child(btn)
	return wrapper


func _vlabel(text: String, size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text                 = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter         = Control.MOUSE_FILTER_IGNORE
	return lbl


func _add_confirm_area(parent: VBoxContainer) -> void:
	_confirm_panel = VBoxContainer.new()
	_confirm_panel.add_theme_constant_override("separation", 10)
	_confirm_panel.visible = false
	parent.add_child(_confirm_panel)

	_confirm_label = Label.new()
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_label.add_theme_font_size_override("font_size", Global.fs(12))
	_confirm_label.add_theme_color_override("font_color", COLOR_CAUTION)
	_confirm_panel.add_child(_confirm_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_confirm_panel.add_child(row)

	var yes := _make_btn("OVERWRITE", COLOR_DANGER)
	yes.custom_minimum_size = Vector2(130, 32)
	yes.pressed.connect(_on_confirm_yes)
	row.add_child(yes)

	var no := _make_btn("CANCEL", COLOR_DIM)
	no.custom_minimum_size = Vector2(100, 32)
	no.pressed.connect(_on_confirm_no)
	row.add_child(no)


func _add_footer(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)

	var cancel := _make_btn("CLOSE", COLOR_DIM)
	cancel.custom_minimum_size = Vector2(120, 30)
	cancel.pressed.connect(_close)
	row.add_child(cancel)


# ── Interaction ───────────────────────────────────────────────────────────────

func _on_slot_hover(idx: int, hovered: bool) -> void:
	if idx >= _slot_visuals.size():
		return
	if _slot_btns[idx].disabled:
		return
	_slot_visuals[idx].add_theme_stylebox_override(
		"panel",
		_flat(SLOT_HOVER_BG, COLOR_CYAN, 3) if hovered else _flat(SLOT_BG, SLOT_BORDER, 3))


func _on_slot_pressed(slot: int) -> void:
	if mode == "save" and SaveManager.slot_exists(slot):
		_show_confirm(slot)
	elif mode == "save":
		_do_save(slot)
	else:
		_do_load(slot)


func _show_confirm(slot: int) -> void:
	_confirm_slot          = slot
	_confirm_label.text    = "Overwrite Slot %d?" % (slot + 1)
	_confirm_panel.visible = true
	for btn: Button in _slot_btns:
		btn.disabled = true


func _hide_confirm() -> void:
	_confirm_slot          = -1
	_confirm_panel.visible = false
	for i in range(_slot_btns.size()):
		_slot_btns[i].disabled = (mode == "load" and not SaveManager.slot_exists(i))


func _on_confirm_yes() -> void:
	var slot := _confirm_slot
	_hide_confirm()
	_do_save(slot)


func _on_confirm_no() -> void:
	_hide_confirm()


func _do_save(slot: int) -> void:
	SaveManager.save_game(slot)
	closed.emit()
	queue_free()


func _do_load(slot: int) -> void:
	if not SaveManager.slot_exists(slot):
		return
	SaveManager.load_game(slot)
	get_tree().paused = false
	var target := "res://scenes/world.tscn" if Global.player_on_surface \
				  else "res://scenes/spacecraft_base.tscn"
	get_tree().change_scene_to_file(target)


func _close() -> void:
	closed.emit()
	queue_free()


# ── Style helpers ─────────────────────────────────────────────────────────────

func _flat(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color     = bg
	s.border_color = border
	for p in ["border_width_left", "border_width_right",
			  "border_width_top",  "border_width_bottom"]:
		s.set(p, 1)
	for p in ["corner_radius_top_left",    "corner_radius_top_right",
			  "corner_radius_bottom_left", "corner_radius_bottom_right"]:
		s.set(p, radius)
	s.content_margin_left   = 10.0
	s.content_margin_right  = 10.0
	s.content_margin_top    = 8.0
	s.content_margin_bottom = 8.0
	return s


func _make_btn(label_text: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.add_theme_font_size_override("font_size", Global.fs(11))
	btn.add_theme_color_override("font_color",         accent)
	btn.add_theme_color_override("font_hover_color",   COLOR_LIGHT)
	btn.add_theme_color_override("font_pressed_color", COLOR_LIGHT)

	var s_n := _flat(Color(0.05, 0.07, 0.10),
					 Color(accent.r, accent.g, accent.b, 0.35), 2)
	s_n.content_margin_left  = 14.0
	s_n.content_margin_right = 14.0
	s_n.content_margin_top   = 7.0
	s_n.content_margin_bottom = 7.0
	btn.add_theme_stylebox_override("normal", s_n)

	var s_h := s_n.duplicate() as StyleBoxFlat
	s_h.bg_color     = Color(0.07, 0.14, 0.18)
	s_h.border_color = accent
	btn.add_theme_stylebox_override("hover",   s_h)
	btn.add_theme_stylebox_override("pressed", s_h)
	btn.add_theme_stylebox_override("focus",   s_n)
	return btn
