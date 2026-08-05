class_name OfficerPanel
extends Control

## Panel for dispatching crew on surface missions from the Officer Computer.
##
## Caller wires:
##   panel.mission_requested.connect(_launch_mission)
##   panel.close_requested.connect(...)
## Then calls panel.populate(crew_npcs, active_missions) to refresh state.

signal close_requested
signal mission_requested(crew: Array)

const COLOR_CYAN  := Color(0.20, 0.90, 0.90)
const COLOR_LIGHT := Color(0.88, 0.88, 0.88)
const COLOR_DIM   := Color(0.40, 0.45, 0.50)
const COLOR_GREEN := Color(0.20, 1.00, 0.40)
const COLOR_WARN  := Color(1.00, 0.70, 0.20)
const COLOR_RED   := Color(1.00, 0.30, 0.15)

## Holds a reference to spacecraft_base's _active_missions array so
## _process() can update countdown labels without a full repopulate.
var _missions_ref: Array = []

## Toggle buttons keyed by NPC node — true = selected for mission.
var _selected: Dictionary = {}

var _crew_box:    VBoxContainer = null
var _mission_box: VBoxContainer = null
var _send_btn:    Button        = null
var _timer_lbls:  Array         = []   # [{ "lbl": Label, "idx": int }]


func _ready() -> void:
	_build_ui()


func _process(_delta: float) -> void:
	# Update countdowns every frame so the labels stay live.
	for entry: Dictionary in _timer_lbls:
		var idx: int = entry["idx"]
		if idx >= _missions_ref.size():
			continue
		var secs: float = maxf(_missions_ref[idx].get("timer", 0.0), 0.0)
		entry["lbl"].text = _fmt_time(secs)


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# ── Header ────────────────────────────────────────────────────────────────
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "MISSION CONTROL"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", Global.fs(13))
	title.add_theme_color_override("font_color", COLOR_CYAN)
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", COLOR_DIM)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	hdr.add_child(close_btn)

	vbox.add_child(_hsep())

	# ── Crew selection ────────────────────────────────────────────────────────
	var crew_hdr := Label.new()
	crew_hdr.text = "SELECT CREW"
	crew_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	crew_hdr.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(crew_hdr)

	_crew_box = VBoxContainer.new()
	_crew_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_crew_box)

	vbox.add_child(_hsep())

	# ── Active missions ───────────────────────────────────────────────────────
	var mis_hdr := Label.new()
	mis_hdr.text = "ACTIVE MISSIONS"
	mis_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	mis_hdr.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(mis_hdr)

	_mission_box = VBoxContainer.new()
	_mission_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_mission_box)

	vbox.add_child(_hsep())

	# ── Footer ────────────────────────────────────────────────────────────────
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	vbox.add_child(footer)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_send_btn = Button.new()
	_send_btn.text = "Send Team"
	_send_btn.custom_minimum_size = Vector2(120, 0)
	_send_btn.add_theme_color_override("font_color", COLOR_CYAN)
	_send_btn.pressed.connect(_on_send)
	footer.add_child(_send_btn)


## Refresh both the crew list and the active missions section.
## crew_all  : spacecraft_base.crew_npcs (all crew node refs)
## missions  : spacecraft_base._active_missions (array of mission dicts — kept as reference)
func populate(crew_all: Array, missions: Array) -> void:
	_missions_ref = missions
	_rebuild_crew(crew_all)
	_rebuild_missions()


func _rebuild_crew(crew_all: Array) -> void:
	for c in _crew_box.get_children():
		c.queue_free()
	_selected.clear()
	_timer_lbls.clear()

	# Collect NPCs currently on a mission so we can mark them.
	var on_mission: Dictionary = {}
	for mission: Dictionary in _missions_ref:
		for npc in mission.get("crew", []):
			if is_instance_valid(npc):
				on_mission[npc] = true

	for npc in crew_all:
		if not is_instance_valid(npc):
			continue
		var busy: bool = on_mission.has(npc)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_crew_box.add_child(row)

		# Select toggle
		var toggle := CheckButton.new()
		toggle.button_pressed = false
		toggle.disabled = busy
		_selected[npc] = false
		var _npc = npc
		toggle.toggled.connect(func(pressed: bool) -> void:
			_selected[_npc] = pressed
			_refresh_send_btn())
		row.add_child(toggle)

		# Name
		var name_lbl := Label.new()
		name_lbl.text = npc.npc_name
		name_lbl.custom_minimum_size = Vector2(100, 0)
		name_lbl.add_theme_font_size_override("font_size", Global.fs(11))
		name_lbl.add_theme_color_override("font_color",
			COLOR_DIM if busy else COLOR_LIGHT)
		row.add_child(name_lbl)

		# Skills
		if npc.get("skills") != null:
			var sk: SkillComponent = npc.skills
			for pair: Array in [
				["Bio", SkillComponent.BIOLOGY],
				["Sci", SkillComponent.SCIENCE],
				["Eng", SkillComponent.ENGINEERING],
			]:
				var lbl := Label.new()
				lbl.text = "%s:%d" % [pair[0], sk.get_level(pair[1])]
				lbl.add_theme_font_size_override("font_size", Global.fs(10))
				lbl.add_theme_color_override("font_color", COLOR_DIM)
				row.add_child(lbl)

		# Status tag
		if busy:
			var status_lbl := Label.new()
			status_lbl.text = "ON MISSION"
			status_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			status_lbl.add_theme_color_override("font_color", COLOR_WARN)
			row.add_child(status_lbl)

	_refresh_send_btn()


func _rebuild_missions() -> void:
	for c in _mission_box.get_children():
		c.queue_free()
	_timer_lbls.clear()

	if _missions_ref.is_empty():
		var none_lbl := Label.new()
		none_lbl.text = "No active missions."
		none_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		none_lbl.add_theme_color_override("font_color", COLOR_DIM)
		_mission_box.add_child(none_lbl)
		return

	for idx: int in range(_missions_ref.size()):
		var mission: Dictionary = _missions_ref[idx]
		var crew: Array = mission.get("crew", [])

		var names: Array[String] = []
		for npc in crew:
			if is_instance_valid(npc):
				names.append(npc.npc_name)

		var duration: float = mission.get("duration", 1.0)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_mission_box.add_child(row)

		var crew_lbl := Label.new()
		crew_lbl.text = ", ".join(names)
		crew_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		crew_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		crew_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
		row.add_child(crew_lbl)

		var timer_lbl := Label.new()
		timer_lbl.custom_minimum_size = Vector2(70, 0)
		timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		timer_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		timer_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		row.add_child(timer_lbl)
		_timer_lbls.append({ "lbl": timer_lbl, "idx": idx })

		var prog_wrap := PanelContainer.new()
		prog_wrap.custom_minimum_size = Vector2(100, 8)
		_mission_box.add_child(prog_wrap)

		var prog_bg := ColorRect.new()
		prog_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		prog_bg.color = Color(0.08, 0.08, 0.12, 0.90)
		prog_wrap.add_child(prog_bg)

		var prog_fill := ColorRect.new()
		var elapsed := duration - maxf(mission.get("timer", 0.0), 0.0)
		prog_fill.anchor_left   = 0.0
		prog_fill.anchor_top    = 0.0
		prog_fill.anchor_bottom = 1.0
		prog_fill.anchor_right  = clampf(elapsed / duration, 0.0, 1.0)
		prog_fill.color = Color(0.20, 0.65, 0.90, 0.80)
		prog_wrap.add_child(prog_fill)


func _on_send() -> void:
	var crew: Array = []
	for npc in _selected:
		if _selected[npc]:
			crew.append(npc)
	if crew.is_empty():
		return
	mission_requested.emit(crew)


func _refresh_send_btn() -> void:
	if _send_btn == null:
		return
	var count := 0
	for npc in _selected:
		if _selected[npc]:
			count += 1
	_send_btn.disabled = count == 0
	_send_btn.text = "Send Team (%d)" % count if count > 0 else "Send Team"


func _fmt_time(secs: float) -> String:
	var m := int(secs) / 60
	var s := int(secs) % 60
	return "%d:%02d" % [m, s]


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep
