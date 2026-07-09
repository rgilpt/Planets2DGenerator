extends Control

signal close_requested
signal board_requested

enum ViewMode { LIST, SLOTS }

const COLOR_CYAN    := Color(0.2,  0.9,  0.9,  1.0)   # equipment
const COLOR_CAUTION := Color(1.0,  0.85, 0.1,  1.0)   # personnel / amber
const COLOR_VALUE   := Color(0.2,  1.0,  0.4,  1.0)   # resources / green
const COLOR_DANGER  := Color(1.0,  0.25, 0.2,  1.0)   # red
const COLOR_KEY     := Color(0.55, 0.65, 0.6,  1.0)   # dim label
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)   # near-white text

# Container-type accent colours
const COLOR_LIQUID  := Color(0.25, 0.65, 1.0,  1.0)   # blue
const COLOR_SOLID   := Color(0.85, 0.60, 0.25, 1.0)   # amber-brown
const COLOR_GAS     := Color(0.45, 0.90, 0.55, 1.0)   # pale green

# ── active / inactive button tint
const TINT_ACTIVE   := Color(1.0,  1.0,  1.0,  1.0)
const TINT_INACTIVE := Color(0.45, 0.45, 0.45, 1.0)

# ── slot card dimensions (pixels)
const SLOT_W  := 80.0    # width of every slot card
const SLOT_H  := 80.0    # height for 1×1 items
const SLOT_H2 := 168.0   # height for 1×2 items (e.g. EVA Suit)

var _current_view: ViewMode = ViewMode.LIST
var _godot_icon: Texture2D  = null

@onready var list_view_btn: Button         = $PanelContainer/MarginContainer/VBoxContainer/ViewToggle/ListViewBtn
@onready var slot_view_btn: Button         = $PanelContainer/MarginContainer/VBoxContainer/ViewToggle/SlotViewBtn
@onready var content_box: HBoxContainer    = $PanelContainer/MarginContainer/VBoxContainer/ContentBox
@onready var slot_scroll: ScrollContainer  = $PanelContainer/MarginContainer/VBoxContainer/SlotScroll
@onready var slot_grid: GridContainer      = $PanelContainer/MarginContainer/VBoxContainer/SlotScroll/SlotGrid
@onready var equipment_list: VBoxContainer = $PanelContainer/MarginContainer/VBoxContainer/ContentBox/EquipmentCol/EquipmentList
@onready var personnel_list: VBoxContainer = $PanelContainer/MarginContainer/VBoxContainer/ContentBox/PersonnelCol/PersonnelList
@onready var resources_list: VBoxContainer = $PanelContainer/MarginContainer/VBoxContainer/ContentBox/ResourcesCol/ResourcesList
@onready var capacity_label: Label         = $PanelContainer/MarginContainer/VBoxContainer/CapacityLabel
@onready var capacity_bar: ProgressBar     = $PanelContainer/MarginContainer/VBoxContainer/CapacityBar
@onready var _gas_giant_warn: Label        = $PanelContainer/MarginContainer/VBoxContainer/GasGiantWarn
@onready var _board_button: Button         = $PanelContainer/MarginContainer/VBoxContainer/ButtonRow/BoardButton


func _ready() -> void:
	_godot_icon = load("res://icon.svg")
	_set_view(ViewMode.LIST)
	populate()


## Refresh all content from Global.shuttle_inventory.
## Pass can_land=false to block boarding (e.g. current planet is a gas giant).
func populate(can_land: bool = true) -> void:
	_fill_category(equipment_list, "EQUIPMENT")
	_fill_category(personnel_list, "PERSONNEL")
	_fill_category(resources_list, "RESOURCES")
	_fill_slots()
	_update_capacity()
	_board_button.disabled    = not can_land
	_gas_giant_warn.visible   = not can_land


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


# ── Slot view (Kenshi-style) ───────────────────────────────────────────────────
#
# Layout:
#   [ EQUIPMENT (flow grid, left) ] | [ CARGO CONTAINERS (liquid/solid/gas) ]
#
# slot_grid (GridContainer) is repurposed as a single-cell wrapper so we can
# build the layout entirely in code without touching the scene file.

func _fill_slots() -> void:
	for child in slot_grid.get_children():
		child.queue_free()
	slot_grid.columns                  = 1
	slot_grid.size_flags_horizontal    = Control.SIZE_EXPAND_FILL
	slot_grid.size_flags_vertical      = Control.SIZE_EXPAND_FILL

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left",   12)
	pad.add_theme_constant_override("margin_right",  12)
	pad.add_theme_constant_override("margin_top",    12)
	pad.add_theme_constant_override("margin_bottom", 12)
	slot_grid.add_child(pad)

	var main_hbox := HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 20)
	pad.add_child(main_hbox)

	# Left: equipment slots
	main_hbox.add_child(_make_equip_section())

	# Vertical divider
	var divider := VSeparator.new()
	divider.add_theme_color_override("color", Color(0.3, 0.35, 0.4, 0.7))
	main_hbox.add_child(divider)

	# Right: liquid / solid / gas containers
	var cargo := _make_cargo_section()
	cargo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_hbox.add_child(cargo)


# ── Equipment section (left panel) ────────────────────────────────────────────

func _make_equip_section() -> Control:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(_section_header("EQUIPMENT", COLOR_CYAN))

	# HFlowContainer lets items wrap naturally; tall (1×2) cards just take
	# more vertical space without forcing neighbours to match their height.
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	vbox.add_child(flow)

	for item: Dictionary in Global.shuttle_inventory:
		if item.category == "EQUIPMENT":
			flow.add_child(_make_item_slot(item, COLOR_CYAN))

	return vbox


# ── Cargo containers section (right panel) ────────────────────────────────────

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
	bg.content_margin_left = 8.0 
	bg.content_margin_right  = 8.0
	bg.content_margin_top  = 8.0
	bg.content_margin_bottom = 8.0
	outer.add_theme_stylebox_override("panel", bg)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	outer.add_child(vbox)

	# Container-type label
	var type_lbl := Label.new()
	type_lbl.text = ctype.to_upper()
	type_lbl.add_theme_color_override("font_color", color)
	type_lbl.add_theme_font_size_override("font_size", 9)
	type_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(type_lbl)

	# Divider line
	var line := ColorRect.new()
	line.color = Color(color.r, color.g, color.b, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(line)

	# Filter resources by container type
	var items := Global.shuttle_inventory.filter(
		func(i: Dictionary) -> bool:
			return i.get("category") == "RESOURCES" \
			   and i.get("container_type", "") == ctype
	)

	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "EMPTY"
		empty_lbl.add_theme_color_override("font_color", Color(color.r, color.g, color.b, 0.25))
		empty_lbl.add_theme_font_size_override("font_size", 8)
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


# ── Item slot card ─────────────────────────────────────────────────────────────
#
# Uses a Panel (not PanelContainer) as root so we can absolutely-position a
# stack-count badge in the top-right corner for stackable items.

func _make_item_slot(item: Dictionary, accent: Color) -> Control:
	var is_tall:   bool  = item.get("slot_size", [1, 1])[1] >= 2
	var stackable: bool  = item.get("stackable", false)
	var slot_h:    float = SLOT_H2 if is_tall else SLOT_H

	# Root: Panel (supports "panel" stylebox + free child positioning for badge)
	var root := Panel.new()
	root.custom_minimum_size = Vector2(SLOT_W, slot_h)

	var style := StyleBoxFlat.new()
	style.bg_color     = Color(0.08, 0.10, 0.14, 1.0)
	style.border_color = accent
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	root.add_theme_stylebox_override("panel", style)

	# VBoxContainer fills the panel
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(vbox)

	# Accent strip at top
	var strip := ColorRect.new()
	strip.color = Color(accent.r, accent.g, accent.b, 0.25)
	strip.custom_minimum_size = Vector2(0, 4)
	vbox.add_child(strip)

	# Icon area — Godot logo tinted by accent colour (placeholder until real assets)
	var icon_margin := MarginContainer.new()
	icon_margin.add_theme_constant_override("margin_left",   6)
	icon_margin.add_theme_constant_override("margin_right",  6)
	icon_margin.add_theme_constant_override("margin_top",    6)
	icon_margin.add_theme_constant_override("margin_bottom", 3)
	icon_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(icon_margin)

	if _godot_icon:
		var icon_rect := TextureRect.new()
		icon_rect.texture      = _godot_icon
		icon_rect.expand_mode  = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.modulate     = Color(accent.r, accent.g, accent.b, 0.55)
		icon_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		icon_rect.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		icon_margin.add_child(icon_rect)
	else:
		var ph := Label.new()
		ph.text = "◈"
		ph.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.5))
		ph.add_theme_font_size_override("font_size", 26)
		ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		ph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ph.size_flags_vertical   = Control.SIZE_EXPAND_FILL
		icon_margin.add_child(ph)

	# Footer: name + quantity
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
	name_lbl.add_theme_font_size_override("font_size", 8)
	name_lbl.autowrap_mode         = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.horizontal_alignment  = HORIZONTAL_ALIGNMENT_CENTER
	footer_vbox.add_child(name_lbl)

	var qty_lbl := Label.new()
	if stackable:
		qty_lbl.text = "×%d" % item.quantity
		qty_lbl.add_theme_color_override("font_color", COLOR_CAUTION)
		qty_lbl.add_theme_font_size_override("font_size", 11)
	else:
		qty_lbl.text = "%d %s" % [item.quantity, item.unit]
		qty_lbl.add_theme_color_override("font_color", accent)
		qty_lbl.add_theme_font_size_override("font_size", 9)
	qty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer_vbox.add_child(qty_lbl)

	# Stack-count badge in top-right corner (stackable items only)
	if stackable and item.quantity > 1:
		var badge_bg := Panel.new()
		badge_bg.size = Vector2(28, 18)
		badge_bg.position = Vector2(SLOT_W - 30, 6)

		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color = Color(0.12, 0.10, 0.02, 0.9)
		badge_style.border_color = COLOR_CAUTION
		badge_style.set_border_width_all(1)
		badge_style.set_corner_radius_all(2)
		badge_bg.add_theme_stylebox_override("panel", badge_style)

		var badge_lbl := Label.new()
		badge_lbl.text = "×%d" % item.quantity
		badge_lbl.add_theme_color_override("font_color", COLOR_CAUTION)
		badge_lbl.add_theme_font_size_override("font_size", 9)
		badge_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
		badge_bg.add_child(badge_lbl)

		root.add_child(badge_bg)

	return root


# ── Shared helpers ─────────────────────────────────────────────────────────────

func _section_header(title: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", 10)
	return lbl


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
	capacity_bar.value = minf(pct, 100.0)
	capacity_label.text = "CARGO LOAD:  %d / %d UNITS   (%.0f%%)" % [
		used, Global.SHUTTLE_MAX_CAPACITY, pct
	]
	if pct < 50.0:
		capacity_bar.modulate = COLOR_VALUE
	elif pct < 80.0:
		capacity_bar.modulate = COLOR_CAUTION
	else:
		capacity_bar.modulate = COLOR_DANGER


# ── View toggle ────────────────────────────────────────────────────────────────

func _set_view(mode: ViewMode) -> void:
	_current_view       = mode
	content_box.visible = (mode == ViewMode.LIST)
	slot_scroll.visible = (mode == ViewMode.SLOTS)
	list_view_btn.modulate = TINT_ACTIVE   if mode == ViewMode.LIST  else TINT_INACTIVE
	slot_view_btn.modulate = TINT_ACTIVE   if mode == ViewMode.SLOTS else TINT_INACTIVE


func _on_list_view_btn_pressed() -> void:
	_set_view(ViewMode.LIST)


func _on_slot_view_btn_pressed() -> void:
	_set_view(ViewMode.SLOTS)


# ── Footer buttons ─────────────────────────────────────────────────────────────

func _on_board_button_pressed() -> void:
	board_requested.emit()


func _on_close_button_pressed() -> void:
	close_requested.emit()
