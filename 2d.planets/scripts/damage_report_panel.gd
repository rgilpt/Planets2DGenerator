class_name DamageReportPanel
extends Control

## Panel showing current hull-damage state per room.
## Opened from the Damage Control Panel machine in the Engineering Bay.
##
## Caller wires:
##   panel.repair_requested.connect(_on_repair_requested)
##   panel.close_requested.connect(...)
## Then calls panel.refresh(active_repairs) whenever state changes.

signal close_requested
signal repair_requested(room_id: String)

# Shared semantic colors and card chrome live in UITheme (scripts/ui_theme.gd)
# — use UITheme.COLOR_*. Former local COLOR_RED/COLOR_GREEN are now
# UITheme.COLOR_DANGER/UITheme.COLOR_VALUE.

const ROOM_DISPLAY_NAMES: Dictionary = {
	"corridor_bay":    "Corridor",
	"science_bay":     "Science Bay",
	"medical_bay":     "Medical Bay",
	"hydroponics_bay": "Hydroponics Bay",
	"supply_bay":      "Supply Bay",
	"shuttle_bay":     "Shuttle Bay",
	"galley":          "Galley",
}

var _list_box:   VBoxContainer = null
var _status_lbl: Label         = null

## room_id → NPC currently assigned (may be freed); managed by SpacecraftBase.
var _active_repairs: Dictionary = {}


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	add_child(UITheme.make_backdrop())

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := UITheme.make_card(Vector2(450, 0))
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# ── Header ────────────────────────────────────────────────────────────────
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "DAMAGE REPORT"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", Global.fs(13))
	title.add_theme_color_override("font_color", UITheme.COLOR_CYAN)
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_btn)

	vbox.add_child(_hsep())

	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_list_box)

	vbox.add_child(_hsep())

	_status_lbl = Label.new()
	_status_lbl.text = "Scanning ship systems…"
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	_status_lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.custom_minimum_size = Vector2(0, 28)
	vbox.add_child(_status_lbl)


## Rebuild the room list. active_repairs: room_id → NPC (or null if slot empty).
func refresh(active_repairs: Dictionary) -> void:
	_active_repairs = active_repairs
	_rebuild_list()


func _rebuild_list() -> void:
	for c in _list_box.get_children():
		c.queue_free()

	# Collect rooms with actual damage.
	var damaged: Array[String] = []
	for rid: String in Global.room_damage:
		if Global.room_damage[rid] > 0.0:
			damaged.append(rid)

	if damaged.is_empty():
		var ok_lbl := Label.new()
		ok_lbl.text = "All systems nominal. No structural damage detected."
		ok_lbl.add_theme_font_size_override("font_size", Global.fs(11))
		ok_lbl.add_theme_color_override("font_color", UITheme.COLOR_VALUE)
		ok_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list_box.add_child(ok_lbl)
		_set_status("All systems nominal.", UITheme.COLOR_VALUE)
		return

	# Column headers
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	_list_box.add_child(hdr)

	for col_text: String in ["Room", "Damage", "", "Action"]:
		var h := Label.new()
		h.text = col_text
		h.add_theme_font_size_override("font_size", Global.fs(9))
		h.add_theme_color_override("font_color", UITheme.COLOR_DIM)
		if col_text == "Room":
			h.custom_minimum_size = Vector2(140, 0)
		elif col_text == "":
			h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif col_text == "Damage":
			h.custom_minimum_size = Vector2(44, 0)
			h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		else:
			h.custom_minimum_size = Vector2(130, 0)
		hdr.add_child(h)

	_list_box.add_child(_hsep())

	for room_id: String in damaged:
		_add_room_row(room_id)

	var count := damaged.size()
	_set_status(
		"%d room%s damaged. Assign an engineer from the crew to each." % [
			count, "s" if count != 1 else ""],
		UITheme.COLOR_WARN)


func _add_room_row(room_id: String) -> void:
	var hp = Global.room_damage.get(room_id, 0.0)
	var room_name: String = ROOM_DISPLAY_NAMES.get(
		room_id, room_id.replace("_", " ").capitalize())
	var is_repairing: bool = _active_repairs.has(room_id) \
		and is_instance_valid(_active_repairs.get(room_id))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_list_box.add_child(row)

	# Room name
	var name_lbl := Label.new()
	name_lbl.text = room_name
	name_lbl.custom_minimum_size = Vector2(140, 0)
	name_lbl.add_theme_font_size_override("font_size", Global.fs(11))
	name_lbl.add_theme_color_override("font_color", UITheme.COLOR_LIGHT)
	row.add_child(name_lbl)

	# Damage % number
	var pct_lbl := Label.new()
	pct_lbl.text = "%.0f%%" % (hp * 100.0)
	pct_lbl.custom_minimum_size = Vector2(44, 0)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	pct_lbl.add_theme_color_override("font_color", UITheme.COLOR_DANGER if hp >= 0.6 else UITheme.COLOR_WARN)
	row.add_child(pct_lbl)

	# Damage bar
	var bar_wrap := PanelContainer.new()
	bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_wrap.custom_minimum_size   = Vector2(0, 14)
	row.add_child(bar_wrap)

	var bar_bg := ColorRect.new()
	bar_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar_bg.color = Color(0.08, 0.04, 0.04, 0.90)
	bar_wrap.add_child(bar_bg)

	var bar_fill := ColorRect.new()
	bar_fill.anchor_left   = 0.0
	bar_fill.anchor_top    = 0.0
	bar_fill.anchor_bottom = 1.0
	bar_fill.anchor_right  = hp
	bar_fill.offset_right  = 0.0
	bar_fill.color = Color(lerpf(0.45, 1.0, hp), 0.10, 0.05, 0.85)
	bar_wrap.add_child(bar_fill)

	# Action button
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(130, 0)
	btn.add_theme_font_size_override("font_size", Global.fs(10))
	if is_repairing:
		btn.text     = "↺ Repairing…"
		btn.disabled = true
		btn.add_theme_color_override("font_color", UITheme.COLOR_VALUE)
	else:
		btn.text     = "Assign Engineer"
		btn.disabled = false
		var _rid := room_id
		btn.pressed.connect(func() -> void: repair_requested.emit(_rid))
	row.add_child(btn)


func _set_status(msg: String, color: Color) -> void:
	if _status_lbl == null:
		return
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", color)


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep
