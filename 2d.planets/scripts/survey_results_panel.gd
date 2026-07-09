class_name SurveyResultsPanel
extends Control

signal close_requested

const LEVEL_COLORS: Array[Color] = [
	Color(0.30, 0.90, 0.45),   # L1 — green  (portable miner)
	Color(0.90, 0.80, 0.20),   # L2 — yellow (mid-depth)
	Color(0.90, 0.35, 0.20),   # L3 — red    (deep crust)
]
const LEVEL_LABELS: Array[String] = [
	"SURFACE  [L1]",
	"MID-DEPTH  [L2]",
	"DEEP CRUST  [L3]",
]
const LEVEL_NOTES: Array[String] = [
	"Portable Miner compatible",
	"Full Miner required",
	"Full Miner required",
]

var _content_box: VBoxContainer


func _ready() -> void:
	_build_ui()


## Call each time before showing the panel.
func populate(resources: Array, planet_type_name: String, scan_range: float = 0.0) -> void:
	# Clear previous content rows (everything after the header separator)
	for child in _content_box.get_children():
		child.queue_free()

	# Scan range / detection count header
	if scan_range > 0.0:
		var range_lbl := Label.new()
		range_lbl.text = "Range: %.0f m  ·  %d resource(s) detected" % [scan_range, resources.size()]
		range_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		range_lbl.add_theme_font_size_override("font_size", 7)
		range_lbl.add_theme_color_override("font_color", Color(0.40, 0.80, 0.95))
		_content_box.add_child(range_lbl)
		_content_box.add_child(HSeparator.new())

	# Group by level
	var by_level: Dictionary = {1: [], 2: [], 3: []}
	for entry: Variant in resources:
		var lv: int = int(entry.get("level", 1))
		if by_level.has(lv):
			(by_level[lv] as Array).append(entry.get("name", "?"))

	# Build a section per level
	for level in [1, 2, 3]:
		var names: Array = by_level[level]
		var section := _make_level_section(level, names)
		_content_box.add_child(section)

	_content_box.add_child(HSeparator.new())

	# Mining note
	var note := Label.new()
	note.text = "L1: Portable Miner  ·  L2–L3: Full Miner required"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 7)
	note.add_theme_color_override("font_color", Color(0.50, 0.60, 0.70))
	_content_box.add_child(note)

	# Update title with planet type
	var title := get_node_or_null("__title") as Label
	if title != null:
		title.text = "TERRAIN SURVEY — %s" % planet_type_name


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Dark overlay
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color       = Color(0.0, 0.0, 0.0, 0.60)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(380, 360)
	center.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)

	# Title
	var title := Label.new()
	title.name                 = "__title"
	title.text                 = "TERRAIN SURVEY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	outer.add_child(title)

	outer.add_child(HSeparator.new())

	# Scrollable content
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size   = Vector2(0, 240)
	scroll.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 6)
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content_box)

	outer.add_child(HSeparator.new())

	# Close button
	var close_btn := Button.new()
	close_btn.text                = "CLOSE"
	close_btn.custom_minimum_size = Vector2(100, 30)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	outer.add_child(close_btn)


func _make_level_section(level: int, names: Array) -> VBoxContainer:
	var col: Color  = LEVEL_COLORS[level - 1]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)

	# Level header row
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	box.add_child(header_row)

	var badge := ColorRect.new()
	badge.custom_minimum_size = Vector2(4.0, 14.0)
	badge.color               = col
	header_row.add_child(badge)

	var header := Label.new()
	header.text = LEVEL_LABELS[level - 1]
	header.add_theme_font_size_override("font_size", 10)
	header.add_theme_color_override("font_color", col)
	header_row.add_child(header)

	var note_lbl := Label.new()
	note_lbl.text = "(%s)" % LEVEL_NOTES[level - 1]
	note_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_lbl.horizontal_alignment  = HORIZONTAL_ALIGNMENT_RIGHT
	note_lbl.add_theme_font_size_override("font_size", 7)
	note_lbl.add_theme_color_override("font_color", col.darkened(0.25))
	header_row.add_child(note_lbl)

	# Resource rows
	if names.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "    — none detected —"
		empty_lbl.add_theme_font_size_override("font_size", 8)
		empty_lbl.add_theme_color_override("font_color", Color(0.45, 0.45, 0.45))
		box.add_child(empty_lbl)
	else:
		for name_str: String in names:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			box.add_child(row)

			var dot := Label.new()
			dot.text = "    ●"
			dot.add_theme_font_size_override("font_size", 7)
			dot.add_theme_color_override("font_color", col.darkened(0.15))
			row.add_child(dot)

			var res_lbl := Label.new()
			res_lbl.text = name_str
			res_lbl.add_theme_font_size_override("font_size", 9)
			res_lbl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.95))
			row.add_child(res_lbl)

			var level_tag := Label.new()
			level_tag.text = "L%d" % level
			level_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			level_tag.horizontal_alignment  = HORIZONTAL_ALIGNMENT_RIGHT
			level_tag.add_theme_font_size_override("font_size", 7)
			level_tag.add_theme_color_override("font_color", col.darkened(0.20))
			row.add_child(level_tag)

	return box
