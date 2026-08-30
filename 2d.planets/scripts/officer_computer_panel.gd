class_name OfficerComputerPanel
extends Control

## Officer Computer — two-tab panel.
## Tab 0: Damage Control  (default, opened from Damage Control Panel machine)
## Tab 1: Mission Control (opened from Officer Computer machine)

signal close_requested
signal repair_requested(room_id: String)
signal mission_requested(crew: Array, goal_id: String, goal_target: String)

## Colors and card chrome now live in UITheme (scripts/ui_theme.gd), shared
## with every other spacecraft overlay panel — use UITheme.COLOR_* directly.
## This file's former local COLOR_RED/COLOR_GREEN are now
## UITheme.COLOR_DANGER/UITheme.COLOR_VALUE below.

const ROOM_DISPLAY_NAMES: Dictionary = {
	"corridor_bay":    "Corridor",
	"science_bay":     "Science Bay",
	"medical_bay":     "Medical Bay",
	"hydroponics_bay": "Hydroponics Bay",
	"supply_bay":      "Supply Bay",
	"shuttle_bay":     "Shuttle Bay",
	"galley":          "Galley",
}

var _tabs: TabContainer = null

# ── Damage Control state ───────────────────────────────────────────────────────
var _dmg_list_box:   VBoxContainer = null
var _dmg_status_lbl: Label         = null
var _active_repairs: Dictionary    = {}

# ── Mission Control state ──────────────────────────────────────────────────────
var _missions_ref: Array       = []
var _selected:     Dictionary  = {}
var _crew_box:     VBoxContainer = null
var _mission_box:  VBoxContainer = null
var _send_btn:     Button       = null
var _timer_lbls:   Array        = []

var _goal_option:      OptionButton = null
var _ore_option:       OptionButton = null
var _goal_ids:         Array[String] = []
var _ore_names:        Array[String] = []
var _mission_goals_cfg: Dictionary   = {}


func _ready() -> void:
	_build_ui()


func _process(_delta: float) -> void:
	for entry: Dictionary in _timer_lbls:
		var idx: int = entry["idx"]
		if idx >= _missions_ref.size():
			continue
		var secs: float = maxf(_missions_ref[idx].get("timer", 0.0), 0.0)
		entry["lbl"].text = _fmt_time(secs)


func open_tab(idx: int) -> void:
	if _tabs != null:
		_tabs.current_tab = idx


# ── Build ──────────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	add_child(UITheme.make_backdrop())

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := UITheme.make_card(Vector2(550, 0))
	center.add_child(card)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "OFFICER COMPUTER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", Global.fs(13))
	title.add_theme_color_override("font_color", UITheme.COLOR_CYAN)
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	hdr.add_child(close_btn)

	vbox.add_child(_hsep())

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_tabs)

	_build_damage_tab()
	_build_mission_tab()


func _build_damage_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "Damage Control"
	tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(tab)

	_dmg_list_box = VBoxContainer.new()
	_dmg_list_box.add_theme_constant_override("separation", 8)
	tab.add_child(_dmg_list_box)

	tab.add_child(_hsep())

	_dmg_status_lbl = Label.new()
	_dmg_status_lbl.text = "Scanning ship systems…"
	_dmg_status_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	_dmg_status_lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	_dmg_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dmg_status_lbl.custom_minimum_size = Vector2(0, 28)
	tab.add_child(_dmg_status_lbl)


func _build_mission_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "Mission Control"
	tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(tab)

	var goal_hdr := Label.new()
	goal_hdr.text = "MISSION GOAL"
	goal_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	goal_hdr.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	tab.add_child(goal_hdr)

	var goal_row := HBoxContainer.new()
	goal_row.add_theme_constant_override("separation", 8)
	tab.add_child(goal_row)

	_goal_option = OptionButton.new()
	_goal_option.custom_minimum_size = Vector2(160, 0)
	_goal_option.item_selected.connect(_on_goal_selected)
	goal_row.add_child(_goal_option)

	_ore_option = OptionButton.new()
	_ore_option.custom_minimum_size = Vector2(160, 0)
	_ore_option.visible = false
	goal_row.add_child(_ore_option)

	tab.add_child(_hsep())

	var crew_hdr := Label.new()
	crew_hdr.text = "SELECT CREW"
	crew_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	crew_hdr.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	tab.add_child(crew_hdr)

	_crew_box = VBoxContainer.new()
	_crew_box.add_theme_constant_override("separation", 4)
	tab.add_child(_crew_box)

	tab.add_child(_hsep())

	var mis_hdr := Label.new()
	mis_hdr.text = "ACTIVE MISSIONS"
	mis_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	mis_hdr.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	tab.add_child(mis_hdr)

	_mission_box = VBoxContainer.new()
	_mission_box.add_theme_constant_override("separation", 4)
	tab.add_child(_mission_box)

	tab.add_child(_hsep())

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	tab.add_child(footer)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_send_btn = Button.new()
	_send_btn.text = "Send Team"
	_send_btn.custom_minimum_size = Vector2(120, 0)
	_send_btn.add_theme_color_override("font_color", UITheme.COLOR_CYAN)
	_send_btn.pressed.connect(_on_send)
	footer.add_child(_send_btn)


# ── Damage Control API ─────────────────────────────────────────────────────────

func refresh_damage(active_repairs: Dictionary) -> void:
	_active_repairs = active_repairs
	_rebuild_damage_list()


func _rebuild_damage_list() -> void:
	if _dmg_list_box == null:
		return
	for c in _dmg_list_box.get_children():
		c.queue_free()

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
		_dmg_list_box.add_child(ok_lbl)
		_set_dmg_status("All systems nominal.", UITheme.COLOR_VALUE)
		return

	var col_hdr := HBoxContainer.new()
	col_hdr.add_theme_constant_override("separation", 8)
	_dmg_list_box.add_child(col_hdr)
	for col_text: String in ["Room", "Damage", "", "Action"]:
		var h := Label.new()
		h.text = col_text
		h.add_theme_font_size_override("font_size", Global.fs(9))
		h.add_theme_color_override("font_color", UITheme.COLOR_DIM)
		match col_text:
			"Room":   h.custom_minimum_size = Vector2(140, 0)
			"Damage": h.custom_minimum_size = Vector2(44, 0); h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			"":       h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			"Action": h.custom_minimum_size = Vector2(130, 0)
		col_hdr.add_child(h)

	_dmg_list_box.add_child(_hsep())

	for room_id: String in damaged:
		_add_room_row(room_id)

	var count := damaged.size()
	_set_dmg_status(
		"%d room%s damaged — assign engineers to repair." % [count, "s" if count != 1 else ""],
		UITheme.COLOR_WARN)


func _add_room_row(room_id: String) -> void:
	var hp: float = Global.room_damage.get(room_id, 0.0)
	var room_name: String = ROOM_DISPLAY_NAMES.get(
		room_id, room_id.replace("_", " ").capitalize())
	var repairing: bool = _active_repairs.has(room_id) \
		and is_instance_valid(_active_repairs.get(room_id))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_dmg_list_box.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = room_name
	name_lbl.custom_minimum_size = Vector2(140, 0)
	name_lbl.add_theme_font_size_override("font_size", Global.fs(11))
	name_lbl.add_theme_color_override("font_color", UITheme.COLOR_LIGHT)
	row.add_child(name_lbl)

	var pct_lbl := Label.new()
	pct_lbl.text = "%.0f%%" % (hp * 100.0)
	pct_lbl.custom_minimum_size = Vector2(44, 0)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	pct_lbl.add_theme_color_override("font_color", UITheme.COLOR_DANGER if hp >= 0.6 else UITheme.COLOR_WARN)
	row.add_child(pct_lbl)

	var bar_wrap := PanelContainer.new()
	bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_wrap.custom_minimum_size   = Vector2(0, 14)
	row.add_child(bar_wrap)

	var bar_bg := ColorRect.new()
	bar_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar_bg.color = Color(0.08, 0.04, 0.04, 0.90)
	bar_wrap.add_child(bar_bg)

	var bar_fill := ColorRect.new()
	bar_fill.anchor_left = 0.0; bar_fill.anchor_top = 0.0
	bar_fill.anchor_bottom = 1.0; bar_fill.anchor_right = hp
	bar_fill.offset_right = 0.0
	bar_fill.color = Color(lerpf(0.45, 1.0, hp), 0.10, 0.05, 0.85)
	bar_wrap.add_child(bar_fill)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(130, 0)
	btn.add_theme_font_size_override("font_size", Global.fs(10))
	if repairing:
		btn.text = "↺ Repairing…"; btn.disabled = true
		btn.add_theme_color_override("font_color", UITheme.COLOR_VALUE)
	else:
		btn.text = "Assign Engineer"; btn.disabled = false
		var _rid := room_id
		btn.pressed.connect(func() -> void: repair_requested.emit(_rid))
	row.add_child(btn)


func _set_dmg_status(msg: String, color: Color) -> void:
	if _dmg_status_lbl == null:
		return
	_dmg_status_lbl.text = msg
	_dmg_status_lbl.add_theme_color_override("font_color", color)


# ── Mission Control API ────────────────────────────────────────────────────────

func populate_missions(crew_all: Array, missions: Array) -> void:
	_missions_ref = missions
	_rebuild_crew(crew_all)
	_rebuild_missions()


## goals_cfg: the "mission_goals" balance dict (id → {display_name, base_risk, ...}).
## ore_choices: surveyed resource names available on the current planet ([] if not surveyed).
func set_mission_goals(goals_cfg: Dictionary, ore_choices: Array) -> void:
	_mission_goals_cfg = goals_cfg
	_ore_names.clear()
	for entry: Variant in ore_choices:
		_ore_names.append(String(entry))

	if _goal_option == null:
		return
	_goal_option.clear()
	_goal_ids.clear()
	for goal_id: String in goals_cfg.keys():
		if goal_id == "ore" and _ore_names.is_empty():
			continue   # nothing to mine — hide until the planet is surveyed
		var display: String = goals_cfg[goal_id].get("display_name", goal_id)
		_goal_option.add_item(display)
		_goal_ids.append(goal_id)
	_on_goal_selected(_goal_option.selected)


func _on_goal_selected(idx: int) -> void:
	if _ore_option == null:
		return
	var goal_id: String = _goal_ids[idx] if idx >= 0 and idx < _goal_ids.size() else ""
	if goal_id != "ore":
		_ore_option.visible = false
		return
	_ore_option.visible = true
	_ore_option.clear()
	for ore_name: String in _ore_names:
		_ore_option.add_item(ore_name)


func _rebuild_crew(crew_all: Array) -> void:
	if _crew_box == null:
		return
	for c in _crew_box.get_children():
		c.queue_free()
	_selected.clear()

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

		var toggle := CheckButton.new()
		toggle.button_pressed = false
		toggle.disabled = busy
		_selected[npc] = false
		var _npc = npc
		toggle.toggled.connect(func(pressed: bool) -> void:
			_selected[_npc] = pressed
			_refresh_send_btn())
		row.add_child(toggle)

		var name_lbl := Label.new()
		name_lbl.text = npc.npc_name
		name_lbl.custom_minimum_size = Vector2(100, 0)
		name_lbl.add_theme_font_size_override("font_size", Global.fs(11))
		name_lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM if busy else UITheme.COLOR_LIGHT)
		row.add_child(name_lbl)

		if npc.get("skills") != null:
			for pair: Array in [
				["Bio", SkillComponent.BIOLOGY],
				["Sci", SkillComponent.SCIENCE],
				["Eng", SkillComponent.ENGINEERING],
			]:
				var lbl := Label.new()
				lbl.text = "%s:%d" % [pair[0], npc.skills.get_level(pair[1])]
				lbl.add_theme_font_size_override("font_size", Global.fs(10))
				lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM)
				row.add_child(lbl)

		if busy:
			var status_lbl := Label.new()
			status_lbl.text = "ON MISSION"
			status_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			status_lbl.add_theme_color_override("font_color", UITheme.COLOR_WARN)
			row.add_child(status_lbl)

	_refresh_send_btn()


func _rebuild_missions() -> void:
	if _mission_box == null:
		return
	for c in _mission_box.get_children():
		c.queue_free()
	_timer_lbls.clear()

	if _missions_ref.is_empty():
		var none_lbl := Label.new()
		none_lbl.text = "No active missions."
		none_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		none_lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM)
		_mission_box.add_child(none_lbl)
		return

	for idx: int in range(_missions_ref.size()):
		var mission: Dictionary = _missions_ref[idx]
		var names: Array[String] = []
		for npc in mission.get("crew", []):
			if is_instance_valid(npc):
				names.append(npc.npc_name)
		var duration: float = float(mission.get("duration", 1.0))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_mission_box.add_child(row)

		var crew_lbl := Label.new()
		crew_lbl.text = ", ".join(names)
		crew_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		crew_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		crew_lbl.add_theme_color_override("font_color", UITheme.COLOR_LIGHT)
		row.add_child(crew_lbl)

		var timer_lbl := Label.new()
		timer_lbl.custom_minimum_size = Vector2(70, 0)
		timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		timer_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		timer_lbl.add_theme_color_override("font_color", UITheme.COLOR_CYAN)
		row.add_child(timer_lbl)
		_timer_lbls.append({ "lbl": timer_lbl, "idx": idx })

		var prog_wrap := PanelContainer.new()
		prog_wrap.custom_minimum_size = Vector2(100, 8)
		_mission_box.add_child(prog_wrap)

		var prog_bg := ColorRect.new()
		prog_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		prog_bg.color = Color(0.08, 0.08, 0.12, 0.90)
		prog_wrap.add_child(prog_bg)

		var elapsed := duration - maxf(float(mission.get("timer", 0.0)), 0.0)
		var prog_fill := ColorRect.new()
		prog_fill.anchor_left = 0.0; prog_fill.anchor_top = 0.0
		prog_fill.anchor_bottom = 1.0
		prog_fill.anchor_right = clampf(elapsed / duration, 0.0, 1.0)
		prog_fill.color = Color(0.20, 0.65, 0.90, 0.80)
		prog_wrap.add_child(prog_fill)


func _on_send() -> void:
	var crew: Array = []
	for npc in _selected:
		if _selected[npc]:
			crew.append(npc)
	if crew.is_empty():
		return
	var sel: int = _goal_option.selected if _goal_option != null else -1
	var goal_id: String = _goal_ids[sel] if sel >= 0 and sel < _goal_ids.size() else "samples"
	var goal_target: String = ""
	if goal_id == "ore" and _ore_option != null and _ore_option.selected >= 0:
		goal_target = _ore_option.get_item_text(_ore_option.selected)
	mission_requested.emit(crew, goal_id, goal_target)


func _refresh_send_btn() -> void:
	if _send_btn == null:
		return
	var count := 0
	for npc in _selected:
		if _selected[npc]:
			count += 1
	_send_btn.disabled = count == 0
	_send_btn.text = "Send Team (%d)" % count if count > 0 else "Send Team"


# ── Shared helpers ─────────────────────────────────────────────────────────────

func _fmt_time(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep
