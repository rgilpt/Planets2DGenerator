class_name MissionBriefingPanel
extends Control

## Emits a Dictionary keyed by npc_id (int):
##   { npc_id: { "high": task_name, "medium": task_name }, ... }
signal tasks_confirmed(assignments: Dictionary)
signal close_requested

# Per-row OptionButton references. Key: npc_id (int)
var _rows: Dictionary = {}  # npc_id -> { "high": OptionButton, "medium": OptionButton }

# Task names extracted from Global.tasks_db at build time.
var _task_names: Array[String] = []


func _ready() -> void:
	_build_ui()


## Restore dropdowns from Global.mission_tasks before showing.
func populate() -> void:
	var saved: Dictionary = Global.mission_tasks
	for npc_id: int in _rows:
		var btns: Dictionary = _rows[npc_id]
		var entry: Variant   = saved.get(npc_id, {})
		var hi := _task_names.find(entry.get("high",   "")) if entry is Dictionary else -1
		var mi := _task_names.find(entry.get("medium", "")) if entry is Dictionary else -1
		(btns["high"]   as OptionButton).selected = hi if hi >= 0 else 0
		(btns["medium"] as OptionButton).selected = mi if mi >= 0 else (1 if _task_names.size() > 1 else 0)


func _build_ui() -> void:
	for entry: Variant in Global.tasks_db:
		_task_names.append(entry.get("name", "") as String)

	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Dim overlay
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color        = Color(0.0, 0.0, 0.0, 0.65)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# CenterContainer fills the screen and centers its child regardless of
	# when the layout is computed — avoids the zero-size anchor trap.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 420)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	# ── Title ──────────────────────────────────────────────────────────────────
	var title := Label.new()
	title.text                 = "MISSION BRIEFING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	vbox.add_child(title)

	var sub := Label.new()
	sub.text                 = "Assign individual orders to each crew member"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 8)
	sub.add_theme_color_override("font_color", Color(0.50, 0.62, 0.72))
	vbox.add_child(sub)

	vbox.add_child(HSeparator.new())

	# ── Column headers ─────────────────────────────────────────────────────────
	vbox.add_child(_make_header_row())
	vbox.add_child(HSeparator.new())

	# ── One row per crew member ────────────────────────────────────────────────
	for entry: Variant in Global.crew:
		var npc_id:   int    = int(entry.get("id",   0))
		var npc_name: String = entry.get("name", "Crew") as String
		var npc_role: String = entry.get("role", "Crew") as String
		vbox.add_child(_make_crew_row(npc_id, npc_name, npc_role))

	vbox.add_child(HSeparator.new())

	# ── Buttons ────────────────────────────────────────────────────────────────
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vbox.add_child(btn_row)

	var confirm_btn := Button.new()
	confirm_btn.text                = "CONFIRM ORDERS"
	confirm_btn.custom_minimum_size = Vector2(150, 32)
	confirm_btn.pressed.connect(_on_confirm)
	btn_row.add_child(confirm_btn)

	var close_btn := Button.new()
	close_btn.text                = "CLOSE"
	close_btn.custom_minimum_size = Vector2(90, 32)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	btn_row.add_child(close_btn)


func _make_header_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var headers := [
		["CREW MEMBER", 120],
		["PROFESSION",   90],
		["HIGH PRIORITY", -1],
		["MEDIUM PRIORITY", -1],
	]
	var colors := [
		Color(0.60, 0.70, 0.80),
		Color(0.60, 0.70, 0.80),
		Color(1.00, 0.45, 0.20),
		Color(0.90, 0.85, 0.25),
	]

	for i: int in headers.size():
		var lbl := Label.new()
		lbl.text = headers[i][0] as String
		var min_w: int = headers[i][1] as int
		if min_w > 0:
			lbl.custom_minimum_size = Vector2(min_w, 0)
		else:
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", colors[i])
		row.add_child(lbl)

	return row


func _make_crew_row(npc_id: int, npc_name: String, npc_role: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	# Name
	var name_lbl := Label.new()
	name_lbl.text               = npc_name
	name_lbl.custom_minimum_size = Vector2(120, 0)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 9)
	name_lbl.add_theme_color_override("font_color", Color(0.90, 0.94, 1.00))
	row.add_child(name_lbl)

	# Role
	var role_lbl := Label.new()
	role_lbl.text               = npc_role
	role_lbl.custom_minimum_size = Vector2(90, 0)
	role_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	role_lbl.add_theme_font_size_override("font_size", 8)
	role_lbl.add_theme_color_override("font_color", Color(0.60, 0.75, 0.65))
	row.add_child(role_lbl)

	# HIGH dropdown
	var high_btn := _make_option_btn()
	row.add_child(high_btn)

	# MEDIUM dropdown
	var med_btn := _make_option_btn()
	med_btn.selected = 1 if _task_names.size() > 1 else 0
	row.add_child(med_btn)

	_rows[npc_id] = {"high": high_btn, "medium": med_btn}
	return row


func _make_option_btn() -> OptionButton:
	var btn := OptionButton.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t: String in _task_names:
		btn.add_item(t)
	return btn


func _on_confirm() -> void:
	var assignments: Dictionary = {}
	for npc_id: int in _rows:
		var btns: Dictionary = _rows[npc_id]
		assignments[npc_id] = {
			"high":   _task_names[(btns["high"]   as OptionButton).selected],
			"medium": _task_names[(btns["medium"] as OptionButton).selected],
		}
	tasks_confirmed.emit(assignments)
