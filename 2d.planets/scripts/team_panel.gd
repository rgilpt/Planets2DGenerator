class_name TeamPanel
extends Control

## Top-right team overlay.
## A small "TEAM" button sits below the clock and is always visible.
## Pressing it toggles the dropdown panel that lists current members.
## STOP TEAM clears the team and hides the panel.
##
## Public API (same as before):
##   setup(player_ref)   — call once after adding to HUD layer
##   set_crew(crew)      — called by world.gd after spawning crew
##   refresh()           — called by player.gd after any team change

const COLOR_CYAN    := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_GREEN   := Color(0.20, 0.90, 0.55, 1.0)
const COLOR_DANGER  := Color(1.00, 0.30, 0.25, 1.0)
const COLOR_DIM     := Color(0.45, 0.50, 0.55, 1.0)
const COLOR_LIGHT   := Color(0.85, 0.88, 0.88, 1.0)

var _player: Node       = null
var _crew:   Array[NPC] = []

var _team_btn:    Button        = null
var _overlay:     PanelContainer = null
var _members_box: VBoxContainer = null
var _picker_box:  VBoxContainer = null


func setup(player_ref: Node) -> void:
	_player = player_ref
	_build_ui()


func set_crew(crew: Array[NPC]) -> void:
	_crew = crew
	refresh()


func refresh() -> void:
	_rebuild_members()
	if _picker_box != null and _picker_box.visible:
		_rebuild_picker()


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Outer VBoxContainer anchored to top-right, grows downward with content.
	var col := VBoxContainer.new()
	col.anchor_left    = 1.0;  col.anchor_right  = 1.0
	col.anchor_top     = 0.0;  col.anchor_bottom = 0.0
	col.offset_left    = -110.0
	col.offset_right   = -6.0
	col.offset_top     = 26.0   # just below clock label (clock ends ≈ y 22)
	col.offset_bottom  = 26.0   # grows via GROW_DIRECTION_END
	col.grow_vertical  = Control.GROW_DIRECTION_END
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter   = Control.MOUSE_FILTER_IGNORE
	add_child(col)

	# ── TEAM toggle button ────────────────────────────────────────────────────
	_team_btn = Button.new()
	_team_btn.text = "TEAM"
	_team_btn.flat = true
	_team_btn.custom_minimum_size = Vector2(104, 18)
	_team_btn.add_theme_font_size_override("font_size", Global.fs(9))
	_team_btn.add_theme_color_override("font_color",       COLOR_GREEN)
	_team_btn.add_theme_color_override("font_hover_color", COLOR_CYAN)
	_team_btn.pressed.connect(_toggle_overlay)
	col.add_child(_team_btn)

	# ── Dropdown overlay ──────────────────────────────────────────────────────
	_overlay = PanelContainer.new()
	_overlay.visible = false
	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.04, 0.06, 0.10, 0.93)
	sty.border_color = Color(0.20, 0.90, 0.55, 0.30)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(3)
	sty.content_margin_left   = 6.0
	sty.content_margin_right  = 6.0
	sty.content_margin_top    = 6.0
	sty.content_margin_bottom = 6.0
	_overlay.add_theme_stylebox_override("panel", sty)
	col.add_child(_overlay)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4)
	_overlay.add_child(inner)

	# Members list
	_members_box = VBoxContainer.new()
	_members_box.add_theme_constant_override("separation", 3)
	inner.add_child(_members_box)

	# ── ADD / picker section ──────────────────────────────────────────────────
	var sep1 := _make_sep()
	inner.add_child(sep1)

	var add_btn := Button.new()
	add_btn.text = "+ ADD MEMBER"
	add_btn.flat = true
	add_btn.custom_minimum_size = Vector2(0, 18)
	add_btn.add_theme_font_size_override("font_size", Global.fs(8))
	add_btn.add_theme_color_override("font_color",       COLOR_DIM)
	add_btn.add_theme_color_override("font_hover_color", COLOR_CYAN)
	add_btn.pressed.connect(_toggle_picker)
	inner.add_child(add_btn)

	_picker_box = VBoxContainer.new()
	_picker_box.add_theme_constant_override("separation", 2)
	_picker_box.visible = false
	inner.add_child(_picker_box)

	# ── STOP TEAM ─────────────────────────────────────────────────────────────
	var sep2 := _make_sep()
	inner.add_child(sep2)

	var stop_btn := Button.new()
	stop_btn.text = "STOP TEAM"
	stop_btn.flat = true
	stop_btn.custom_minimum_size = Vector2(0, 18)
	stop_btn.add_theme_font_size_override("font_size", Global.fs(8))
	stop_btn.add_theme_color_override("font_color",       COLOR_DANGER)
	stop_btn.add_theme_color_override("font_hover_color", COLOR_DANGER)
	stop_btn.pressed.connect(_on_stop_team)
	inner.add_child(stop_btn)


func _make_sep() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = Color(0.20, 0.90, 0.55, 0.12)
	sep.custom_minimum_size = Vector2(0, 1)
	return sep


# ── Members list ───────────────────────────────────────────────────────────────

func _rebuild_members() -> void:
	if _members_box == null:
		return
	for child in _members_box.get_children():
		child.queue_free()

	var members: Array = _player.team_members if _player != null else []

	if members.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No team"
		empty_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		empty_lbl.add_theme_color_override("font_color", COLOR_DIM)
		_members_box.add_child(empty_lbl)
		return

	for npc: NPC in members:
		_members_box.add_child(_make_member_row(npc))


func _make_member_row(npc: NPC) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)

	var lbl := Label.new()
	lbl.text = npc.npc_name
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", Global.fs(8))
	lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	var remove_btn := Button.new()
	remove_btn.text = "X"
	remove_btn.flat = true
	remove_btn.custom_minimum_size = Vector2(14, 14)
	remove_btn.add_theme_font_size_override("font_size", Global.fs(9))
	remove_btn.add_theme_color_override("font_color", COLOR_DIM)
	remove_btn.add_theme_color_override("font_hover_color", COLOR_DANGER)
	remove_btn.pressed.connect(func() -> void:
		if _player != null:
			_player.call("remove_from_team", npc))
	row.add_child(remove_btn)

	return row


# ── Picker ─────────────────────────────────────────────────────────────────────

func _rebuild_picker() -> void:
	if _picker_box == null:
		return
	for child in _picker_box.get_children():
		child.queue_free()

	var in_team: Array = _player.team_members if _player != null else []

	for npc: NPC in _crew:
		var btn := Button.new()
		btn.text = npc.npc_name
		btn.flat = true
		btn.custom_minimum_size = Vector2(0, 16)
		btn.add_theme_font_size_override("font_size", Global.fs(8))
		var is_member := npc in in_team
		btn.add_theme_color_override("font_color",
			COLOR_GREEN if is_member else COLOR_DIM)
		btn.pressed.connect(func() -> void:
			if _player == null:
				return
			if npc in (_player.team_members as Array):
				_player.call("remove_from_team", npc)
			else:
				_player.call("add_to_team", npc))
		_picker_box.add_child(btn)


# ── Button handlers ────────────────────────────────────────────────────────────

func _toggle_overlay() -> void:
	if _overlay == null:
		return
	var showing := not _overlay.visible
	_overlay.visible = showing
	if showing:
		_rebuild_members()
		if _picker_box != null and _picker_box.visible:
			_rebuild_picker()


func _toggle_picker() -> void:
	if _picker_box == null:
		return
	_picker_box.visible = not _picker_box.visible
	if _picker_box.visible:
		_rebuild_picker()


func _on_stop_team() -> void:
	if _player != null:
		_player.call("clear_team")
	if _overlay != null:
		_overlay.visible = false
	if _picker_box != null:
		_picker_box.visible = false
