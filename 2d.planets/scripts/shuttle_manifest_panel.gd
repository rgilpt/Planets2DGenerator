extends Control

signal close_requested
signal board_requested

enum ViewMode { LIST, SLOTS, LOAD }

const COLOR_CYAN    := Color(0.2,  0.9,  0.9,  1.0)
const COLOR_CAUTION := Color(1.0,  0.85, 0.1,  1.0)
const COLOR_VALUE   := Color(0.2,  1.0,  0.4,  1.0)
const COLOR_DANGER  := Color(1.0,  0.25, 0.2,  1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.6,  1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)

const COLOR_LIQUID  := Color(0.25, 0.65, 1.0,  1.0)
const COLOR_SOLID   := Color(0.85, 0.60, 0.25, 1.0)
const COLOR_GAS     := Color(0.45, 0.90, 0.55, 1.0)

const TINT_ACTIVE   := Color(1.0,  1.0,  1.0,  1.0)
const TINT_INACTIVE := Color(0.45, 0.45, 0.45, 1.0)

const SLOT_W  := 80.0
const SLOT_H  := 80.0
const SLOT_H2 := 168.0

var _current_view:       ViewMode      = ViewMode.LIST
var _godot_icon:         Texture2D     = null

# Injected at runtime (LOAD view)
var _load_view_btn:      Button        = null
var _load_view:          Control       = null
var _ship_rows_box:      VBoxContainer = null
var _manifest_rows_box:  VBoxContainer = null

@onready var list_view_btn:  Button         = $PanelContainer/MarginContainer/VBoxContainer/ViewToggle/ListViewBtn
@onready var slot_view_btn:  Button         = $PanelContainer/MarginContainer/VBoxContainer/ViewToggle/SlotViewBtn
@onready var content_box:    HBoxContainer  = $PanelContainer/MarginContainer/VBoxContainer/ContentBox
@onready var slot_scroll:    ScrollContainer = $PanelContainer/MarginContainer/VBoxContainer/SlotScroll
@onready var slot_grid:      GridContainer  = $PanelContainer/MarginContainer/VBoxContainer/SlotScroll/SlotGrid
@onready var equipment_list: VBoxContainer  = $PanelContainer/MarginContainer/VBoxContainer/ContentBox/EquipmentCol/EquipmentList
@onready var personnel_list: VBoxContainer  = $PanelContainer/MarginContainer/VBoxContainer/ContentBox/PersonnelCol/PersonnelList
@onready var resources_list: VBoxContainer  = $PanelContainer/MarginContainer/VBoxContainer/ContentBox/ResourcesCol/ResourcesList
@onready var capacity_label: Label          = $PanelContainer/MarginContainer/VBoxContainer/CapacityLabel
@onready var capacity_bar:   ProgressBar    = $PanelContainer/MarginContainer/VBoxContainer/CapacityBar
@onready var _gas_giant_warn: Label         = $PanelContainer/MarginContainer/VBoxContainer/GasGiantWarn
@onready var _board_button:  Button         = $PanelContainer/MarginContainer/VBoxContainer/ButtonRow/BoardButton


func _ready() -> void:
	_godot_icon = load("res://icon.svg")

	# Inject LOAD/PLAN button into the existing ViewToggle row
	_load_view_btn = Button.new()
	_load_view_btn.text = "⇄  LOAD / PLAN"
	_load_view_btn.custom_minimum_size = Vector2(130, 0)
	_load_view_btn.pressed.connect(_on_load_view_btn_pressed)
	$PanelContainer/MarginContainer/VBoxContainer/ViewToggle.add_child(_load_view_btn)

	# Build the LOAD view and insert it into the VBoxContainer after SlotScroll
	_load_view = _build_load_view()
	var vbox := $PanelContainer/MarginContainer/VBoxContainer as VBoxContainer
	vbox.add_child(_load_view)
	vbox.move_child(_load_view, slot_scroll.get_index() + 1)

	_set_view(ViewMode.LIST)
	populate()


func populate(can_land: bool = true) -> void:
	_fill_category(equipment_list, "EQUIPMENT")
	_fill_category(personnel_list, "PERSONNEL")
	_fill_category(resources_list, "RESOURCES")
	_fill_slots()
	_update_capacity()
	_board_button.disabled  = not can_land
	_gas_giant_warn.visible = not can_land
	if _current_view == ViewMode.LOAD:
		_rebuild_ship_column()
		_rebuild_manifest_column()


# ── List view ──────────────────────────────────────────────────────────────────

func _fill_category(container: VBoxContainer, category: String) -> void:
	for child in container.get_children():
		child.queue_free()

	var items: Array = Global.shuttle_inventory.filter(
		func(item: Dictionary) -> bool: return item.category == category
	)

	if items.is_empty():
		var lbl := Label.new()
		lbl.text = "  -- NONE --"
		lbl.add_theme_color_override("font_color", COLOR_KEY)
		container.add_child(lbl)
		return

	for item: Dictionary in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var name_lbl := Label.new()
		name_lbl.text = "• %s" % item.name
		name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)

		var qty_lbl := Label.new()
		qty_lbl.text = "%d %s" % [item.quantity, item.unit]
		qty_lbl.add_theme_color_override("font_color", _category_color(category))
		qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(qty_lbl)

		container.add_child(row)


# ── Slot view ─────────────────────────────────────────────────────────────────

func _fill_slots() -> void:
	for child in slot_grid.get_children():
		child.queue_free()
	slot_grid.columns               = 1
	slot_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_grid.size_flags_vertical   = Control.SIZE_EXPAND_FILL

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left",   12)
	pad.add_theme_constant_override("margin_right",  12)
	pad.add_theme_constant_override("margin_top",    12)
	pad.add_theme_constant_override("margin_bottom", 12)
	slot_grid.add_child(pad)

	var main_hbox := HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 20)
	pad.add_child(main_hbox)

	main_hbox.add_child(_make_equip_section())

	var divider := VSeparator.new()
	divider.add_theme_color_override("color", Color(0.3, 0.35, 0.4, 0.7))
	main_hbox.add_child(divider)

	var cargo := _make_cargo_section()
	cargo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_hbox.add_child(cargo)


func _make_equip_section() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(_section_header("EQUIPMENT", COLOR_CYAN))

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	vbox.add_child(flow)

	for item: Dictionary in Global.shuttle_inventory:
		if item.category == "EQUIPMENT":
			flow.add_child(_make_item_slot(item, COLOR_CYAN))

	return vbox


func _make_cargo_section() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(_section_header("CARGO CONTAINERS", COLOR_VALUE))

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
	bg.content_margin_left   = 8.0
	bg.content_margin_right  = 8.0
	bg.content_margin_top    = 8.0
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

	var items := Global.shuttle_inventory.filter(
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
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		vbox.add_child(flow)
		for item: Dictionary in items:
			flow.add_child(_make_item_slot(item, color))

	return outer


func _make_item_slot(item: Dictionary, accent: Color) -> Control:
	var is_tall:   bool  = item.get("slot_size", [1, 1])[1] >= 2
	var stackable: bool  = item.get("stackable", false)
	var slot_h:    float = SLOT_H2 if is_tall else SLOT_H

	var root := Panel.new()
	root.custom_minimum_size = Vector2(SLOT_W, slot_h)

	var style := StyleBoxFlat.new()
	style.bg_color     = Color(0.08, 0.10, 0.14, 1.0)
	style.border_color = accent
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	root.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(vbox)

	var strip := ColorRect.new()
	strip.color = Color(accent.r, accent.g, accent.b, 0.25)
	strip.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(strip)

	var icon_margin := MarginContainer.new()
	icon_margin.add_theme_constant_override("margin_left",   6)
	icon_margin.add_theme_constant_override("margin_right",  6)
	icon_margin.add_theme_constant_override("margin_top",    6)
	icon_margin.add_theme_constant_override("margin_bottom", 3)
	icon_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(icon_margin)

	# Resolve the item's atlas texture from items_db.
	var db_entry: Variant = Global.get_item(item.get("id", ""))
	if db_entry == null:
		for e: Dictionary in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db_entry = e
				break
	var item_tex: Texture2D = Global.get_item_texture(db_entry) if db_entry != null else null

	var icon_rect := TextureRect.new()
	icon_rect.expand_mode  = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon_rect.size_flags_vertical   = Control.SIZE_EXPAND_FILL

	if item_tex != null:
		icon_rect.texture = item_tex
	elif _godot_icon:
		icon_rect.texture = _godot_icon
		icon_rect.modulate = Color(accent.r, accent.g, accent.b, 0.55)

	if icon_rect.texture != null:
		icon_margin.add_child(icon_rect)
	else:
		var ph := Label.new()
		ph.text = "◈"
		ph.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.5))
		ph.add_theme_font_size_override("font_size", Global.fs(26))
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		ph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ph.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		icon_margin.add_child(ph)

	var footer := MarginContainer.new()
	footer.add_theme_constant_override("margin_left",   4)
	footer.add_theme_constant_override("margin_right",  4)
	footer.add_theme_constant_override("margin_top",    0)
	footer.add_theme_constant_override("margin_bottom", 4)
	vbox.add_child(footer)

	var footer_vbox := VBoxContainer.new()
	footer_vbox.add_theme_constant_override("separation", 1)
	footer.add_child(footer_vbox)

	var name_lbl := Label.new()
	name_lbl.text = item.name.to_upper()
	name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	name_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	name_lbl.autowrap_mode        = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer_vbox.add_child(name_lbl)

	var qty_lbl := Label.new()
	if stackable:
		qty_lbl.text = "×%d" % item.quantity
		qty_lbl.add_theme_color_override("font_color", COLOR_CAUTION)
		qty_lbl.add_theme_font_size_override("font_size", Global.fs(11))
	else:
		qty_lbl.text = "%d %s" % [item.quantity, item.unit]
		qty_lbl.add_theme_color_override("font_color", accent)
		qty_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer_vbox.add_child(qty_lbl)

	if stackable and item.quantity > 1:
		var badge_bg := Panel.new()
		badge_bg.size     = Vector2(28, 18)
		badge_bg.position = Vector2(SLOT_W - 30, 6)

		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color     = Color(0.12, 0.10, 0.02, 0.9)
		badge_style.border_color = COLOR_CAUTION
		badge_style.set_border_width_all(1)
		badge_style.set_corner_radius_all(2)
		badge_bg.add_theme_stylebox_override("panel", badge_style)

		var badge_lbl := Label.new()
		badge_lbl.text = "×%d" % item.quantity
		badge_lbl.add_theme_color_override("font_color", COLOR_CAUTION)
		badge_lbl.add_theme_font_size_override("font_size", Global.fs(9))
		badge_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		badge_bg.add_child(badge_lbl)

		root.add_child(badge_bg)

	return root


# ── LOAD / PLAN view ──────────────────────────────────────────────────────────

func _build_load_view() -> Control:
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# ── Left: Spacecraft Storage ──────────────────────────────────────────
	var ship_col := VBoxContainer.new()
	ship_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	ship_col.add_theme_constant_override("separation", 4)
	root.add_child(ship_col)

	var ship_hdr := Label.new()
	ship_hdr.text = "SPACECRAFT STORAGE"
	ship_hdr.add_theme_color_override("font_color", COLOR_KEY)
	ship_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	ship_col.add_child(ship_hdr)

	var ship_sep := ColorRect.new()
	ship_sep.color = Color(COLOR_KEY.r, COLOR_KEY.g, COLOR_KEY.b, 0.5)
	ship_sep.custom_minimum_size = Vector2(0, 1)
	ship_col.add_child(ship_sep)

	var ship_hint := Label.new()
	ship_hint.text = "Drag ⠿ or click → to load"
	ship_hint.add_theme_color_override("font_color", Color(COLOR_KEY.r, COLOR_KEY.g, COLOR_KEY.b, 0.6))
	ship_hint.add_theme_font_size_override("font_size", Global.fs(8))
	ship_col.add_child(ship_hint)

	_ship_rows_box = _DropColumn.new()
	(_ship_rows_box as _DropColumn).accept_from = "shuttle"
	(_ship_rows_box as _DropColumn).on_drop     = _on_drop_to_ship
	_ship_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_rows_box.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	_ship_rows_box.add_theme_constant_override("separation", 3)
	ship_col.add_child(_ship_rows_box)

	# Vertical divider
	var div := ColorRect.new()
	div.color = Color(0.20, 0.90, 0.90, 0.15)
	div.custom_minimum_size = Vector2(1, 0)
	root.add_child(div)

	# ── Right: Shuttle Manifest ───────────────────────────────────────────
	var man_col := VBoxContainer.new()
	man_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	man_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	man_col.add_theme_constant_override("separation", 4)
	root.add_child(man_col)

	var man_hdr := Label.new()
	man_hdr.text = "SHUTTLE MANIFEST"
	man_hdr.add_theme_color_override("font_color", COLOR_KEY)
	man_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	man_col.add_child(man_hdr)

	var man_sep := ColorRect.new()
	man_sep.color = Color(COLOR_KEY.r, COLOR_KEY.g, COLOR_KEY.b, 0.5)
	man_sep.custom_minimum_size = Vector2(0, 1)
	man_col.add_child(man_sep)

	var man_hint := Label.new()
	man_hint.text = "Drag ⠿ or click ← to unload"
	man_hint.add_theme_color_override("font_color", Color(COLOR_KEY.r, COLOR_KEY.g, COLOR_KEY.b, 0.6))
	man_hint.add_theme_font_size_override("font_size", Global.fs(8))
	man_col.add_child(man_hint)

	_manifest_rows_box = _DropColumn.new()
	(_manifest_rows_box as _DropColumn).accept_from = "ship"
	(_manifest_rows_box as _DropColumn).on_drop     = _on_drop_to_shuttle
	_manifest_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_manifest_rows_box.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	_manifest_rows_box.add_theme_constant_override("separation", 3)
	man_col.add_child(_manifest_rows_box)

	return root


# ── Rebuild helpers ───────────────────────────────────────────────────────────

func _rebuild_ship_column() -> void:
	if _ship_rows_box == null:
		return
	for c in _ship_rows_box.get_children():
		c.queue_free()

	var crew_avail := _crew_available_at_ship()
	_add_category_section(_ship_rows_box, "ship",
		Global.ship_storage, crew_avail)


func _rebuild_manifest_column() -> void:
	if _manifest_rows_box == null:
		return
	for c in _manifest_rows_box.get_children():
		c.queue_free()

	# For the shuttle side, PERSONNEL comes from shuttle_inventory, the rest too.
	_add_category_section(_manifest_rows_box, "shuttle",
		Global.shuttle_inventory, {})


func _add_category_section(box: VBoxContainer, source: String,
		storage: Array, crew_avail: Dictionary) -> void:

	var is_ship := source == "ship"

	# ── EQUIPMENT ─────────────────────────────────────────────────────────
	box.add_child(_category_lbl("EQUIPMENT", COLOR_CYAN))
	var equip := storage.filter(
		func(i: Dictionary) -> bool: return i.get("category", "") == "EQUIPMENT"
	)
	if equip.is_empty():
		box.add_child(_empty_lbl())
	else:
		for item: Dictionary in equip:
			box.add_child(_make_load_row(item, source))

	box.add_child(_thin_sep())

	# ── PERSONNEL ─────────────────────────────────────────────────────────
	box.add_child(_category_lbl("PERSONNEL", COLOR_CAUTION))

	if is_ship:
		if crew_avail.is_empty():
			box.add_child(_empty_lbl())
		else:
			for role: String in crew_avail:
				var count: int = crew_avail[role]
				if count <= 0:
					continue
				var virtual_item := {
					"name": role, "category": "PERSONNEL",
					"quantity": count, "unit": "crew", "weight": 1
				}
				box.add_child(_make_load_row(virtual_item, source))
	else:
		var personnel := storage.filter(
			func(i: Dictionary) -> bool: return i.get("category", "") == "PERSONNEL"
		)
		if personnel.is_empty():
			box.add_child(_empty_lbl())
		else:
			for item: Dictionary in personnel:
				box.add_child(_make_load_row(item, source))

	box.add_child(_thin_sep())

	# ── RESOURCES ─────────────────────────────────────────────────────────
	box.add_child(_category_lbl("RESOURCES", COLOR_VALUE))
	var res := storage.filter(
		func(i: Dictionary) -> bool: return i.get("category", "") == "RESOURCES"
	)
	if res.is_empty():
		box.add_child(_empty_lbl())
	else:
		for item: Dictionary in res:
			box.add_child(_make_load_row(item, source))


func _make_load_row(item: Dictionary, source: String) -> Control:
	var db_entry: Variant = Global.get_item(item.get("id", ""))
	if db_entry == null:
		for e: Dictionary in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db_entry = e
				break
	var tex: Texture2D = Global.get_item_texture(db_entry) if db_entry != null else null

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.custom_minimum_size = Vector2(0, 22)
	row.mouse_filter = Control.MOUSE_FILTER_PASS

	# ── Drag handle (STOP normally, IGNORE during drag) ──────────────────
	var handle := _DragHandle.new()
	(handle as _DragHandle).drag_data = {
		"item": item.duplicate(),
		"from": source,
		"category": item.get("category", "")
	}
	handle.custom_minimum_size = Vector2(18, 0)
	handle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(handle)

	# ── Icon ─────────────────────────────────────────────────────────────
	if tex != null:
		var icon := TextureRect.new()
		icon.texture              = tex
		icon.custom_minimum_size  = Vector2(16, 16)
		icon.stretch_mode         = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter         = Control.MOUSE_FILTER_IGNORE
		icon.size_flags_vertical  = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)

	# ── Name ─────────────────────────────────────────────────────────────
	var name_lbl := Label.new()
	name_lbl.text = item.get("name", "?")
	name_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.mouse_filter          = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)

	# ── Quantity ──────────────────────────────────────────────────────────
	var qty: int   = int(item.get("quantity", 1))
	var unit: String = item.get("unit", "")
	var qty_lbl := Label.new()
	qty_lbl.text  = "%d %s" % [qty, unit] if not unit.is_empty() else "×%d" % qty
	qty_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	qty_lbl.add_theme_color_override("font_color", _category_color(item.get("category", "")))
	qty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(qty_lbl)

	# ── Transfer button ───────────────────────────────────────────────────
	var btn := Button.new()
	btn.text                = "→" if source == "ship" else "←"
	btn.flat                = false
	btn.custom_minimum_size = Vector2(22, 20)
	btn.add_theme_font_size_override("font_size", Global.fs(11))
	# MOUSE_FILTER_PASS so drop traversal reaches the _DropColumn parent
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	if source == "ship":
		btn.add_theme_color_override("font_color", COLOR_VALUE)
		btn.pressed.connect(func() -> void: _transfer_ship_to_shuttle(item.duplicate()))
	else:
		btn.add_theme_color_override("font_color", COLOR_LIQUID)
		btn.pressed.connect(func() -> void: _transfer_shuttle_to_ship(item.duplicate()))
	row.add_child(btn)

	return row


# ── Drag-and-drop callbacks ───────────────────────────────────────────────────

func _on_drop_to_shuttle(data: Dictionary) -> void:
	_transfer_ship_to_shuttle(data.get("item", {}))


func _on_drop_to_ship(data: Dictionary) -> void:
	_transfer_shuttle_to_ship(data.get("item", {}))


# ── Transfer logic ────────────────────────────────────────────────────────────

func _transfer_ship_to_shuttle(item: Dictionary) -> void:
	var cat: String = item.get("category", "")
	if cat == "PERSONNEL":
		_move_personnel("ship", item.get("name", ""), 1)
	else:
		_move_item(Global.ship_storage, Global.shuttle_inventory, item, 1)
	_rebuild_ship_column()
	_rebuild_manifest_column()
	_update_capacity()
	# Also refresh the list / slot views if visible
	if _current_view == ViewMode.LIST:
		_fill_category(equipment_list, "EQUIPMENT")
		_fill_category(personnel_list, "PERSONNEL")
		_fill_category(resources_list, "RESOURCES")


func _transfer_shuttle_to_ship(item: Dictionary) -> void:
	var cat: String = item.get("category", "")
	if cat == "PERSONNEL":
		_move_personnel("shuttle", item.get("name", ""), 1)
	else:
		_move_item(Global.shuttle_inventory, Global.ship_storage, item, 1)
	_rebuild_ship_column()
	_rebuild_manifest_column()
	_update_capacity()
	if _current_view == ViewMode.LIST:
		_fill_category(equipment_list, "EQUIPMENT")
		_fill_category(personnel_list, "PERSONNEL")
		_fill_category(resources_list, "RESOURCES")


func _move_item(from_arr: Array, to_arr: Array, item: Dictionary, qty: int) -> void:
	var iname: String = item.get("name", "")
	for i: int in range(from_arr.size()):
		if from_arr[i].get("name") == iname:
			var available: int = int(from_arr[i].get("quantity", 0))
			var to_move: int   = min(qty, available)
			if to_move <= 0:
				return
			if to_move >= available:
				from_arr.remove_at(i)
			else:
				from_arr[i]["quantity"] = available - to_move
			# Add to destination
			for d: Dictionary in to_arr:
				if d.get("name") == iname:
					d["quantity"] = int(d.get("quantity", 0)) + to_move
					return
			var new_item := item.duplicate()
			new_item["quantity"] = to_move
			to_arr.append(new_item)
			return


func _move_personnel(from: String, role: String, qty: int) -> void:
	if from == "ship":
		# Ship → Shuttle: just increment shuttle count (pool is Global.crew)
		var avail := _crew_available_at_ship()
		if avail.get(role, 0) < qty:
			return
		for existing: Dictionary in Global.shuttle_inventory:
			if existing.get("category") == "PERSONNEL" and existing.get("name") == role:
				existing["quantity"] = int(existing.get("quantity", 0)) + qty
				return
		# First crew member of this role going to shuttle
		Global.shuttle_inventory.append({
			"name": role, "category": "PERSONNEL",
			"quantity": qty, "unit": "crew", "weight": 1, "stackable": true
		})
	else:
		# Shuttle → Ship: decrement shuttle count
		for i: int in range(Global.shuttle_inventory.size()):
			if Global.shuttle_inventory[i].get("category") == "PERSONNEL" \
			and Global.shuttle_inventory[i].get("name") == role:
				var current: int = int(Global.shuttle_inventory[i].get("quantity", 0))
				var new_qty: int  = max(0, current - qty)
				if new_qty == 0:
					Global.shuttle_inventory.remove_at(i)
				else:
					Global.shuttle_inventory[i]["quantity"] = new_qty
				return


# ── Crew helpers ──────────────────────────────────────────────────────────────

func _crew_available_at_ship() -> Dictionary:
	# Total crew per role from Global.crew
	var total: Dictionary = {}
	for member: Dictionary in Global.crew:
		var role: String = member.get("role", "Unknown")
		total[role] = total.get(role, 0) + 1
	# Subtract what's already on the shuttle
	for item: Dictionary in Global.shuttle_inventory:
		if item.get("category", "") == "PERSONNEL":
			var role: String = item.get("name", "")
			total[role] = max(0, total.get(role, 0) - int(item.get("quantity", 0)))
	return total


# ── View toggle ────────────────────────────────────────────────────────────────

func _set_view(mode: ViewMode) -> void:
	_current_view       = mode
	content_box.visible = (mode == ViewMode.LIST)
	slot_scroll.visible = (mode == ViewMode.SLOTS)
	if _load_view != null:
		_load_view.visible = (mode == ViewMode.LOAD)
	list_view_btn.modulate = TINT_ACTIVE   if mode == ViewMode.LIST  else TINT_INACTIVE
	slot_view_btn.modulate = TINT_ACTIVE   if mode == ViewMode.SLOTS else TINT_INACTIVE
	if _load_view_btn != null:
		_load_view_btn.modulate = TINT_ACTIVE if mode == ViewMode.LOAD else TINT_INACTIVE
	if mode == ViewMode.LOAD:
		_rebuild_ship_column()
		_rebuild_manifest_column()


func _on_list_view_btn_pressed() -> void:
	_set_view(ViewMode.LIST)


func _on_slot_view_btn_pressed() -> void:
	_set_view(ViewMode.SLOTS)


func _on_load_view_btn_pressed() -> void:
	_set_view(ViewMode.LOAD)


# ── Footer buttons ─────────────────────────────────────────────────────────────

func _on_board_button_pressed() -> void:
	board_requested.emit()


func _on_close_button_pressed() -> void:
	close_requested.emit()


# ── Shared helpers ─────────────────────────────────────────────────────────────

func _section_header(title: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", Global.fs(10))
	return lbl


func _category_lbl(title: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", Global.fs(8))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _empty_lbl() -> Label:
	var lbl := Label.new()
	lbl.text = "  — none —"
	lbl.add_theme_color_override("font_color", Color(COLOR_KEY.r, COLOR_KEY.g, COLOR_KEY.b, 0.5))
	lbl.add_theme_font_size_override("font_size", Global.fs(8))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _thin_sep() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(COLOR_KEY.r, COLOR_KEY.g, COLOR_KEY.b, 0.2)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _container_color(ctype: String) -> Color:
	match ctype:
		"liquid": return COLOR_LIQUID
		"solid":  return COLOR_SOLID
		"gas":    return COLOR_GAS
	return COLOR_LIGHT


func _category_color(category: String) -> Color:
	match category:
		"EQUIPMENT": return COLOR_CYAN
		"PERSONNEL": return COLOR_CAUTION
		"RESOURCES": return COLOR_VALUE
	return COLOR_LIGHT


func _update_capacity() -> void:
	var used: int = 0
	for item: Dictionary in Global.shuttle_inventory:
		used += item.quantity * item.weight
	var pct: float = (float(used) / float(Global.SHUTTLE_MAX_CAPACITY)) * 100.0
	capacity_bar.value  = minf(pct, 100.0)
	capacity_label.text = "CARGO LOAD:  %d / %d UNITS   (%.0f%%)" % [
		used, Global.SHUTTLE_MAX_CAPACITY, pct
	]
	if pct < 50.0:
		capacity_bar.modulate = COLOR_VALUE
	elif pct < 80.0:
		capacity_bar.modulate = COLOR_CAUTION
	else:
		capacity_bar.modulate = COLOR_DANGER


# ── Inner classes ─────────────────────────────────────────────────────────────

## Thin drag handle strip (left side of each row).
## MOUSE_FILTER_STOP when idle (catches clicks for drag initiation).
## Switches to MOUSE_FILTER_IGNORE while a drag is in progress so the drop
## can pass through to the parent _DropColumn.
class _DragHandle extends Control:
	var drag_data: Dictionary = {}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_vertical = Control.SIZE_EXPAND_FILL

		var lbl := Label.new()
		lbl.text = "⠿"
		lbl.add_theme_font_size_override("font_size", Global.fs(10))
		lbl.add_theme_color_override("font_color", Color(0.45, 0.50, 0.55, 0.7))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		add_child(lbl)

	func _process(_dt: float) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE if get_viewport().gui_is_dragging() \
			else Control.MOUSE_FILTER_STOP

	func _get_drag_data(_pos: Vector2) -> Variant:
		var preview := PanelContainer.new()
		var sty := StyleBoxFlat.new()
		sty.bg_color     = Color(0.08, 0.12, 0.16, 0.96)
		sty.border_color = Color(0.20, 0.90, 0.90, 0.70)
		sty.set_border_width_all(1)
		sty.set_corner_radius_all(3)
		preview.add_theme_stylebox_override("panel", sty)

		var lbl := Label.new()
		lbl.text = " %s " % drag_data.get("item", {}).get("name", "?")
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		lbl.add_theme_color_override("font_color", Color(0.20, 0.90, 0.90))
		preview.add_child(lbl)

		set_drag_preview(preview)
		return drag_data.duplicate(true)


## Drop-zone column. Always MOUSE_FILTER_STOP so it intercepts drops once
## row children (MOUSE_FILTER_PASS) and handle overlays (IGNORE) let them through.
class _DropColumn extends VBoxContainer:
	var accept_from: String   = ""
	var on_drop:     Callable = Callable()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("from", "") == accept_from

	func _drop_data(_pos: Vector2, data: Variant) -> void:
		if on_drop.is_valid():
			on_drop.call(data)
