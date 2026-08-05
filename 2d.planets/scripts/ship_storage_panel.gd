class_name ShipStoragePanel
extends Control

## Kenshi-style storage panel for the spacecraft's permanent cargo hold.
## Built entirely in code — no companion .tscn required.
## Opened by the "Ship Storage" interactable in spacecraft_base.gd.

signal close_requested

# ── Palette (mirrors shuttle_manifest_panel) ───────────────────────────────────
const COLOR_CYAN    := Color(0.2,  0.9,  0.9,  1.0)
const COLOR_CAUTION := Color(1.0,  0.85, 0.1,  1.0)
const COLOR_VALUE   := Color(0.2,  1.0,  0.4,  1.0)
const COLOR_DANGER  := Color(1.0,  0.25, 0.2,  1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.6,  1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_LIQUID  := Color(0.25, 0.65, 1.0,  1.0)
const COLOR_SOLID   := Color(0.85, 0.60, 0.25, 1.0)
const COLOR_GAS     := Color(0.45, 0.90, 0.55, 1.0)

const SLOT_SIZE := 96.0

var _godot_icon: Texture2D = null

# Runtime node refs (created in _ready)
var _capacity_bar:   ProgressBar
var _capacity_label: Label
var _equip_root:     Control   # rebuilt by populate()
var _cargo_root:     Control   # rebuilt by populate()


func _ready() -> void:
	_godot_icon = load("res://icon.svg")
	_build_ui()
	populate()


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	# Fill the parent CanvasLayer viewport
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Dim backdrop
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.55)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	# Centred panel card
	var center_wrap := CenterContainer.new()
	center_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_wrap)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 520)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color     = Color(0.06, 0.08, 0.11, 0.97)
	card_style.border_color = Color(0.2, 0.9, 0.9, 0.35)
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(5)
	card_style.content_margin_left = 0.0
	card_style.content_margin_right  = 0.0
	card_style.content_margin_top  = 0.0
	card_style.content_margin_bottom = 0.0
	card.add_theme_stylebox_override("panel", card_style)
	center_wrap.add_child(card)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left",   16)
	outer_margin.add_theme_constant_override("margin_right",  16)
	outer_margin.add_theme_constant_override("margin_top",    12)
	outer_margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(outer_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	outer_margin.add_child(root_vbox)

	# ── Title row ──────────────────────────────────────────────────────────────
	var title_row := HBoxContainer.new()
	root_vbox.add_child(title_row)

	var title_lbl := Label.new()
	title_lbl.text = "SHIP STORAGE"
	title_lbl.add_theme_color_override("font_color", COLOR_CYAN)
	title_lbl.add_theme_font_size_override("font_size", Global.fs(14))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "  X  "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color",         Color(0.6, 0.6, 0.6))
	close_btn.add_theme_color_override("font_hover_color",   COLOR_LIGHT)
	close_btn.add_theme_font_size_override("font_size", Global.fs(16))
	close_btn.pressed.connect(_on_close_pressed)
	title_row.add_child(close_btn)

	# Separator line
	var sep_line := ColorRect.new()
	sep_line.color = Color(0.2, 0.9, 0.9, 0.2)
	sep_line.custom_minimum_size = Vector2(0, 1)
	root_vbox.add_child(sep_line)

	# ── Tab container ──────────────────────────────────────────────────────────
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_alignment       = TabBar.ALIGNMENT_LEFT
	root_vbox.add_child(tabs)

	# Style the tab bar
	var tab_sel := StyleBoxFlat.new()
	tab_sel.bg_color     = Color(0.06, 0.10, 0.14, 1.0)
	tab_sel.border_color = COLOR_CYAN
	tab_sel.set_border_width_all(1)
	tab_sel.border_width_bottom = 0
	tab_sel.corner_radius_top_left  = 4
	tab_sel.corner_radius_top_right = 4
	tab_sel.content_margin_left   = 10.0
	tab_sel.content_margin_right  = 10.0
	tab_sel.content_margin_top    =  5.0
	tab_sel.content_margin_bottom =  5.0

	var tab_unsel := StyleBoxFlat.new()
	tab_unsel.bg_color     = Color(0.04, 0.05, 0.07, 1.0)
	tab_unsel.border_color = Color(0.2, 0.9, 0.9, 0.20)
	tab_unsel.set_border_width_all(1)
	tab_unsel.corner_radius_top_left  = 4
	tab_unsel.corner_radius_top_right = 4
	tab_unsel.content_margin_left   = 10.0
	tab_unsel.content_margin_right  = 10.0
	tab_unsel.content_margin_top    =  5.0
	tab_unsel.content_margin_bottom =  5.0

	var tab_panel := StyleBoxFlat.new()
	tab_panel.bg_color     = Color(0.04, 0.06, 0.09, 1.0)
	tab_panel.border_color = Color(0.2, 0.9, 0.9, 0.20)
	tab_panel.set_border_width_all(1)
	tab_panel.content_margin_left   = 8.0
	tab_panel.content_margin_right  = 8.0
	tab_panel.content_margin_top    = 8.0
	tab_panel.content_margin_bottom = 8.0

	tabs.add_theme_stylebox_override("tab_selected",      tab_sel)
	tabs.add_theme_stylebox_override("tab_unselected",    tab_unsel)
	tabs.add_theme_stylebox_override("tab_hovered",       tab_unsel)
	tabs.add_theme_stylebox_override("panel",             tab_panel)
	tabs.add_theme_color_override("font_selected_color",   COLOR_CYAN)
	tabs.add_theme_color_override("font_unselected_color", Color(0.55, 0.65, 0.60))
	tabs.add_theme_font_size_override("font_size",         Global.fs(10))

	# Equipment tab
	var equip_scroll := ScrollContainer.new()
	equip_scroll.name = "EQUIPMENT"
	equip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(equip_scroll)

	_equip_root = Control.new()
	_equip_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip_scroll.add_child(_equip_root)

	# Cargo containers tab
	var cargo_scroll := ScrollContainer.new()
	cargo_scroll.name = "CARGO"
	cargo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(cargo_scroll)

	_cargo_root = Control.new()
	_cargo_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cargo_scroll.add_child(_cargo_root)

	# ── Footer: capacity ───────────────────────────────────────────────────────
	var footer_sep := ColorRect.new()
	footer_sep.color = Color(0.2, 0.9, 0.9, 0.15)
	footer_sep.custom_minimum_size = Vector2(0, 1)
	root_vbox.add_child(footer_sep)

	_capacity_label = Label.new()
	_capacity_label.add_theme_color_override("font_color", COLOR_KEY)
	_capacity_label.add_theme_font_size_override("font_size", Global.fs(10))
	root_vbox.add_child(_capacity_label)

	_capacity_bar = ProgressBar.new()
	_capacity_bar.show_percentage = false
	_capacity_bar.custom_minimum_size = Vector2(0, 8)
	root_vbox.add_child(_capacity_bar)


# ── Content population ─────────────────────────────────────────────────────────

func populate() -> void:
	_equip_root = _rebuild_tab(_equip_root, _make_equip_section())
	_cargo_root = _rebuild_tab(_cargo_root, _make_cargo_section())
	_update_capacity()


func _rebuild_tab(old_root: Control, content: Control) -> Control:
	var parent: Control = old_root.get_parent()
	old_root.queue_free()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(content)
	parent.add_child(vbox)
	return vbox


# ── Equipment section ──────────────────────────────────────────────────────────

func _make_equip_section() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	vbox.add_child(flow)

	var found := false
	for item: Dictionary in Global.ship_storage:
		if item.category == "EQUIPMENT":
			flow.add_child(_make_item_slot(item, COLOR_CYAN))
			found = true

	if not found:
		var lbl := Label.new()
		lbl.text = "No equipment in storage."
		lbl.add_theme_color_override("font_color", Color(0.4, 0.5, 0.5))
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		vbox.add_child(lbl)

	return vbox


# ── Cargo containers section ───────────────────────────────────────────────────

func _make_cargo_section() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(hbox)

	for ctype: String in ["liquid", "solid", "gas"]:
		var bucket := _make_container_bucket(ctype)
		bucket.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_child(bucket)

	return vbox


func _make_container_bucket(ctype: String) -> Control:
	var color := _container_color(ctype)

	var outer := PanelContainer.new()
	var bg    := StyleBoxFlat.new()
	bg.bg_color     = Color(0.04, 0.06, 0.09, 1.0)
	bg.border_color = Color(color.r, color.g, color.b, 0.5)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	bg.content_margin_left = 8.0
	bg.content_margin_right  = 8.0
	bg.content_margin_top  = 8.0
	bg.content_margin_bottom = 8.0
	outer.add_theme_stylebox_override("panel", bg)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	outer.add_child(vbox)

	var type_lbl := Label.new()
	type_lbl.text = ctype.to_upper()
	type_lbl.add_theme_color_override("font_color", color)
	type_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	type_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(type_lbl)

	var line := ColorRect.new()
	line.color = Color(color.r, color.g, color.b, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(line)

	var items := Global.ship_storage.filter(
		func(i: Dictionary) -> bool:
			return i.get("category") == "RESOURCES" \
			   and i.get("container_type", "") == ctype
	)

	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "EMPTY"
		empty_lbl.add_theme_color_override("font_color", Color(color.r, color.g, color.b, 0.25))
		empty_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(empty_lbl)
	else:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		vbox.add_child(flow)
		for item: Dictionary in items:
			flow.add_child(_make_item_slot(item, color))

	return outer


# ── Item slot card (square tile) ───────────────────────────────────────────────

func _make_item_slot(item: Dictionary, accent: Color) -> Control:
	var stackable: bool = item.get("stackable", false)

	var root := Panel.new()
	root.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	root.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	root.clip_contents = true

	var style := StyleBoxFlat.new()
	style.bg_color     = Color(0.06, 0.08, 0.12, 1.0)
	style.border_color = accent
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	root.add_theme_stylebox_override("panel", style)

	# Resolve texture
	var db_entry: Variant = Global.get_item(item.get("id", ""))
	if db_entry == null:
		for e in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db_entry = e
				break
	var item_tex: Texture2D = Global.get_item_texture(db_entry) if db_entry != null else null

	# Icon fills the full square
	var tex_rect := TextureRect.new()
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tex_rect.expand_mode  = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if item_tex != null:
		tex_rect.texture = item_tex
	elif _godot_icon != null:
		tex_rect.texture  = _godot_icon
		tex_rect.modulate = Color(accent.r, accent.g, accent.b, 0.45)
	else:
		var ph := Label.new()
		ph.text = "◈"
		ph.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.5))
		ph.add_theme_font_size_override("font_size", Global.fs(28))
		ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		root.add_child(ph)
	root.add_child(tex_rect)

	# Bottom overlay: semi-transparent bar with name
	var overlay := ColorRect.new()
	overlay.color = Color(0.0, 0.02, 0.05, 0.72)
	overlay.anchor_left   = 0.0
	overlay.anchor_right  = 1.0
	overlay.anchor_top    = 1.0
	overlay.anchor_bottom = 1.0
	overlay.offset_top    = -28.0
	overlay.offset_bottom = 0.0
	root.add_child(overlay)

	var name_lbl := Label.new()
	name_lbl.text = item.name.to_upper()
	name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	name_lbl.add_theme_font_size_override("font_size", Global.fs(7))
	name_lbl.clip_text            = true
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	name_lbl.anchor_left   = 0.0
	name_lbl.anchor_right  = 1.0
	name_lbl.anchor_top    = 1.0
	name_lbl.anchor_bottom = 1.0
	name_lbl.offset_left   = 2.0
	name_lbl.offset_right  = -2.0
	name_lbl.offset_top    = -28.0
	name_lbl.offset_bottom = 0.0
	root.add_child(name_lbl)

	# Quantity badge — top-right corner
	var qty_text: String
	if stackable:
		qty_text = "x%d" % item.quantity
	else:
		qty_text = "%d %s" % [item.quantity, item.get("unit", "")]

	if item.quantity > 1 or not stackable:
		var badge_bg := Panel.new()
		badge_bg.size     = Vector2(36, 16)
		badge_bg.position = Vector2(SLOT_SIZE - 38, 4)

		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color     = Color(0.0, 0.04, 0.10, 0.88)
		badge_style.border_color = accent
		badge_style.set_border_width_all(1)
		badge_style.set_corner_radius_all(2)
		badge_bg.add_theme_stylebox_override("panel", badge_style)

		var badge_lbl := Label.new()
		badge_lbl.text = qty_text
		badge_lbl.add_theme_color_override("font_color", accent)
		badge_lbl.add_theme_font_size_override("font_size", Global.fs(7))
		badge_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		badge_lbl.clip_text = true
		badge_bg.add_child(badge_lbl)
		root.add_child(badge_bg)

	return root


# ── Capacity bar ───────────────────────────────────────────────────────────────

func _update_capacity() -> void:
	var used: int = 0
	for item: Dictionary in Global.ship_storage:
		used += item.quantity * item.weight
	var pct: float = (float(used) / float(Global.SHIP_MAX_CAPACITY)) * 100.0
	_capacity_bar.value = minf(pct, 100.0)
	_capacity_label.text = "CARGO LOAD:  %d / %d UNITS   (%.0f%%)" % [
		used, Global.SHIP_MAX_CAPACITY, pct
	]
	if pct < 50.0:
		_capacity_bar.modulate = COLOR_VALUE
	elif pct < 80.0:
		_capacity_bar.modulate = COLOR_CAUTION
	else:
		_capacity_bar.modulate = COLOR_DANGER


# ── Helpers ────────────────────────────────────────────────────────────────────

func _section_header(title: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", Global.fs(10))
	return lbl


func _container_color(ctype: String) -> Color:
	match ctype:
		"liquid": return COLOR_LIQUID
		"solid":  return COLOR_SOLID
		"gas":    return COLOR_GAS
	return COLOR_LIGHT


func _on_close_pressed() -> void:
	close_requested.emit()
