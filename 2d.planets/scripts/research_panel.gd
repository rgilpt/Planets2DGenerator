class_name ResearchPanel
extends Control

## Puzzle-based research panel.
## Player converts reports → papers, places papers on a grid board,
## links them via matching connectors, then discovers a tech when
## the largest connected-chain value ≥ tech's research_points.
##
## Connection rule: an OUT port connects to an IN port of the same type,
## or either side is GENERAL (wildcard).
##
## Paper orientation: each paper has a fixed WEST input port (always present).
## N / E / S ports are generated randomly per tier.
## Rotation (R key) shifts which board edge each port faces.

signal close_requested
signal tech_discovered(tech_id: String)

# ── Science types (mirrors ScienceLink.science_link_types order) ───────────────
const GEOLOGY       := 0
const FLORA         := 1
const FAUNA         := 2
const THERMODYNAMIC := 3
const MICROBIOLOGY  := 4
const GENERAL       := 5

const TYPE_NAMES: Array = [
	"Geology", "Flora", "Fauna", "Thermodynamic", "Microbiology", "General"
]

## Maps report item id → science_type index.
const REPORT_TYPES: Dictionary = {
	"geological_report":    GEOLOGY,
	"thermodynamic_report": THERMODYNAMIC,
	"fauna_report":         FAUNA,
	"flora_report":         FLORA,
	"virus_bacteria_report": MICROBIOLOGY,
}

## Per-type colours used for connectors, card borders, and connection lines.
const LINK_COLORS: Array = [
	Color(0.80, 0.55, 0.20),  # geology       — amber
	Color(0.30, 0.88, 0.35),  # flora         — green
	Color(0.30, 0.55, 1.00),  # fauna         — blue
	Color(1.00, 0.35, 0.20),  # thermodynamic — red
	Color(0.75, 0.28, 0.95),  # microbiology  — purple
	Color(0.72, 0.72, 0.72),  # general       — grey
]

# ── Board ──────────────────────────────────────────────────────────────────────
const COLS := 16
const ROWS := 11
const CELL := 96        # pixels per grid cell in SubViewport space
const PAPER_SCALE := 2.0  # scale applied to SciencePaper2D nodes (16 px → 32 px sprites)

# Adjacency: [delta, dir_on_A, opposite_dir_on_B]
# Directions: 0=North 1=East 2=South 3=West
# (var instead of const — GDScript 4 disallows Vector2i constructors in const)
var ADJ: Array = [
	[Vector2i( 0,-1), 0, 2],
	[Vector2i( 1, 0), 1, 3],
	[Vector2i( 0, 1), 2, 0],
	[Vector2i(-1, 0), 3, 1],
]

# Start paper anchored near the centre of the board
const START_COL := 7
const START_ROW := 5

## Maps tech category → science_type index for the start paper.
const CATEGORY_TYPES: Dictionary = {
	"planetary_science":  GEOLOGY,
	"atmospheric_science": THERMODYNAMIC,
	"xenobiology":        MICROBIOLOGY,
	"astrophysics":       THERMODYNAMIC,
	"probe_engineering":  GENERAL,
	"materials_science":  GEOLOGY,
	"xenoarchaeology":    GENERAL,
}

# ── Palette ────────────────────────────────────────────────────────────────────
const COLOR_BG    := Color(0.06, 0.08, 0.11, 0.97)
const COLOR_CYAN  := Color(0.20, 0.90, 0.90)
const COLOR_LIGHT := Color(0.88, 0.88, 0.88)
const COLOR_DIM   := Color(0.35, 0.40, 0.45)
const COLOR_GREEN := Color(0.25, 1.00, 0.40)
const COLOR_WARN  := Color(1.00, 0.70, 0.20)

# ── Zoom / pan ─────────────────────────────────────────────────────────────────
const ZOOM_MIN  := 0.3
const ZOOM_MAX  := 5.0

# ── State ──────────────────────────────────────────────────────────────────────
var _selected_tech: Dictionary = {}
var _board: Dictionary = {}       # Vector2i → paper dict (with "rotation" key)
var _held_paper: Dictionary = {}  # empty = not holding
## Stores the generated start paper per tech id so it never changes after first generation.
var _tech_start_papers: Dictionary = {}  # tech_id → paper dict
var _held_rotation: int = 0
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _sum: int = 0
var _paper_scene: PackedScene = null
var _is_panning: bool = false
var _pan_origin_svp: Vector2 = Vector2.ZERO
var _pan_origin_node: Vector2 = Vector2.ZERO

# ── UI refs ────────────────────────────────────────────────────────────────────
var _board_svc: SubViewportContainer = null   # container receiving mouse events
var _board_svp: SubViewport = null            # viewport that renders Node2D content
var _world_node: Node2D = null               # zoom/pan root (scale & position drive zoom)
var _board_bg: Node2D = null                  # draws grid, hover, connection lines
var _board_node: Node2D = null                # parent of all SciencePaper2D instances
var _board_paper_nodes: Dictionary = {}       # Vector2i → SciencePaper2D node
var _ghost_node = null                        # SciencePaper2D preview for held paper
var _hand_box: VBoxContainer = null
var _cvt_box: VBoxContainer = null
var _tech_box: VBoxContainer = null
var _sum_lbl: Label = null
var _target_lbl: Label = null
var _discover_btn: Button = null
var _status_lbl: Label = null
var _hint_lbl: Label = null


func _ready() -> void:
	_paper_scene = load("res://scenes/Science/science_paper.tscn")
	_build_ui()
	_populate_tech_list()
	_populate_hand()


## Call this every time the panel becomes visible so lists are always fresh.
func refresh() -> void:
	_populate_tech_list()
	_populate_hand()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_R:
		_rotate_interaction(1)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and not _held_paper.is_empty():
		_cancel_hold()
		get_viewport().set_input_as_handled()


# ── Build UI ───────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bd := ColorRect.new()
	bd.color = Color(0.0, 0.0, 0.0, 0.72)
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bd)

	var card := PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sbox := StyleBoxFlat.new()
	sbox.bg_color = COLOR_BG
	sbox.set_border_width_all(1)
	sbox.border_color = Color(COLOR_CYAN, 0.28)
	sbox.set_corner_radius_all(4)
	card.add_theme_stylebox_override("panel", sbox)
	add_child(card)

	var margin := MarginContainer.new()
	for s: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + s, 12)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	margin.add_child(vbox)

	# Header
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "RESEARCH  —  PUZZLE BOARD"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", COLOR_CYAN)
	title.add_theme_font_size_override("font_size", Global.fs(14))
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "  X  "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", COLOR_DIM)
	close_btn.add_theme_font_size_override("font_size", Global.fs(18))
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	hdr.add_child(close_btn)

	vbox.add_child(_hsep())

	_hint_lbl = Label.new()
	_hint_lbl.text = "Place papers on board. Scroll / R = rotate held paper, or zoom when none held. Middle drag = pan. Right-click = cancel."
	_hint_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	_hint_lbl.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(_hint_lbl)

	# 3-column body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	vbox.add_child(body)

	# ── Left column: tech list ────────────────────────────────────────────────
	var left_vbox := VBoxContainer.new()
	left_vbox.custom_minimum_size = Vector2(210, 0)
	left_vbox.add_theme_constant_override("separation", 4)
	body.add_child(left_vbox)

	_add_col_header(left_vbox, "SELECT TECH")

	var tech_scroll := ScrollContainer.new()
	tech_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tech_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vbox.add_child(tech_scroll)

	_tech_box = VBoxContainer.new()
	_tech_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tech_box.add_theme_constant_override("separation", 3)
	tech_scroll.add_child(_tech_box)

	body.add_child(_vsep())

	# ── Centre column: board + footer ─────────────────────────────────────────
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", 6)
	body.add_child(centre)

	var board_hdr_row := HBoxContainer.new()
	centre.add_child(board_hdr_row)

	_add_col_header(board_hdr_row, "BOARD")

	var clear_btn := Button.new()
	clear_btn.text = "Clear"
	clear_btn.add_theme_font_size_override("font_size", Global.fs(9))
	clear_btn.pressed.connect(_on_clear_board)
	board_hdr_row.add_child(clear_btn)

	# SubViewport board — hosts actual SciencePaper2D Node2D scenes
	_board_svc = SubViewportContainer.new()
	_board_svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_svc.mouse_filter = Control.MOUSE_FILTER_STOP
	_board_svc.stretch = true   # scales SubViewport to fill container; no clipping
	_board_svc.gui_input.connect(_on_board_gui_input)
	_board_svc.mouse_exited.connect(func() -> void:
		_hover_cell = Vector2i(-1, -1)
		_update_ghost()
		_board_bg.queue_redraw())
	centre.add_child(_board_svc)

	_board_svp = SubViewport.new()
	_board_svp.size = Vector2i(COLS * CELL, ROWS * CELL)  # world-space canvas
	_board_svp.transparent_bg = true
	_board_svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_board_svc.add_child(_board_svp)

	# _world_node is the zoom/pan root; scaling it transforms everything inside
	_world_node = Node2D.new()
	_board_svp.add_child(_world_node)

	# Node2D draws grid, hover, and connection lines (transformed by _world_node)
	_board_bg = Node2D.new()
	_board_bg.draw.connect(_draw_board)
	_world_node.add_child(_board_bg)

	# Node2D hosts the paper scene instances
	_board_node = Node2D.new()
	_world_node.add_child(_board_node)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	centre.add_child(footer)

	_target_lbl = Label.new()
	_target_lbl.text = "< Select a tech"
	_target_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	_target_lbl.add_theme_color_override("font_color", COLOR_DIM)
	footer.add_child(_target_lbl)

	_sum_lbl = Label.new()
	_sum_lbl.text = "Chain: 0 pts"
	_sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sum_lbl.add_theme_font_size_override("font_size", Global.fs(11))
	_sum_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	footer.add_child(_sum_lbl)

	_discover_btn = Button.new()
	_discover_btn.text = "▶  Discover Tech"
	_discover_btn.disabled = true
	_discover_btn.add_theme_color_override("font_color", COLOR_CYAN)
	_discover_btn.pressed.connect(_on_discover)
	footer.add_child(_discover_btn)

	body.add_child(_vsep())

	# ── Right column: hand + convert ──────────────────────────────────────────
	var right_vbox := VBoxContainer.new()
	right_vbox.custom_minimum_size = Vector2(210, 0)
	right_vbox.add_theme_constant_override("separation", 4)
	body.add_child(right_vbox)

	_add_col_header(right_vbox, "PAPER HAND")

	var hand_scroll := ScrollContainer.new()
	hand_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_vbox.add_child(hand_scroll)

	var hand_vbox := VBoxContainer.new()
	hand_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_vbox.add_theme_constant_override("separation", 4)
	hand_scroll.add_child(hand_vbox)

	_hand_box = VBoxContainer.new()
	_hand_box.add_theme_constant_override("separation", 4)
	hand_vbox.add_child(_hand_box)

	hand_vbox.add_child(_hsep())

	_add_col_header(hand_vbox, "CONVERT REPORTS")

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	_status_lbl.add_theme_color_override("font_color", COLOR_DIM)
	_status_lbl.custom_minimum_size = Vector2(0, 20)
	hand_vbox.add_child(_status_lbl)

	_cvt_box = VBoxContainer.new()
	_cvt_box.add_theme_constant_override("separation", 3)
	hand_vbox.add_child(_cvt_box)


# ── Tech list ──────────────────────────────────────────────────────────────────

func _populate_tech_list() -> void:
	if _tech_box == null:
		return
	for c in _tech_box.get_children():
		c.queue_free()

	# While a tech is active, lock the list to just that tech + abandon button
	if not _selected_tech.is_empty():
		var tid: String = _selected_tech.get("id", "")
		var pts: int    = int(_selected_tech.get("research_points", 0))

		var active_lbl := Label.new()
		active_lbl.text = "ACTIVE RESEARCH"
		active_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		active_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		_tech_box.add_child(active_lbl)

		var info := Button.new()
		info.text = "%s\n%d pts" % [_selected_tech.get("name", tid), pts]
		info.custom_minimum_size = Vector2(190, 40)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", Global.fs(9))
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_color_override("font_color", COLOR_CYAN)
		info.disabled = true
		_tech_box.add_child(info)

		_tech_box.add_child(_hsep())

		var abandon := Button.new()
		abandon.text = "Abandon Research"
		abandon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		abandon.add_theme_font_size_override("font_size", Global.fs(9))
		abandon.add_theme_color_override("font_color", Color(1.0, 0.45, 0.20))
		abandon.pressed.connect(_abandon_research)
		_tech_box.add_child(abandon)
		return

	# No active tech — show all available ones
	var count := 0
	for tech: Dictionary in Global.tech_tree:
		var tid: String = tech.get("id", "")
		if tid.is_empty() or Global.completed_research.has(tid):
			continue
		var locked := false
		for pid: String in tech.get("prerequisites", []):
			if not Global.completed_research.has(pid):
				locked = true
				break
		if locked:
			continue

		count += 1
		var pts: int = int(tech.get("research_points", 0))
		var btn := Button.new()
		btn.text = "%s\n%d pts" % [tech.get("name", tid), pts]
		btn.custom_minimum_size = Vector2(190, 38)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", Global.fs(9))
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var cap_tech := tech
		btn.pressed.connect(func() -> void: _select_tech(cap_tech))
		_tech_box.add_child(btn)

	if count == 0:
		var lbl := Label.new()
		lbl.text = "No techs available."
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		lbl.add_theme_color_override("font_color", COLOR_DIM)
		_tech_box.add_child(lbl)


func _select_tech(tech: Dictionary) -> void:
	if not _selected_tech.is_empty():
		return  # already locked to a tech
	_selected_tech = tech
	var pts: int = int(tech.get("research_points", 0))
	_target_lbl.text = "%s — need %d pts" % [tech.get("name", ""), pts]
	_populate_tech_list()
	_place_start_paper(tech)
	_center_on_start_paper()
	_update_sum()


func _center_on_start_paper() -> void:
	var svp_center := Vector2(_board_svp.size) * 0.5
	var paper_world := Vector2(START_COL * CELL + CELL * 0.5, START_ROW * CELL + CELL * 0.5)
	_world_node.position = svp_center - paper_world * _world_node.scale.x
	_board_bg.queue_redraw()


func _abandon_research() -> void:
	_selected_tech = {}
	_target_lbl.text = "< Select a tech"
	_discover_btn.disabled = true
	_on_clear_board()      # returns all papers to hand, frees start paper
	_populate_tech_list()  # shows full selectable list again
	_update_hint("Pick a paper from hand, place on board.")


# ── Paper hand ─────────────────────────────────────────────────────────────────

func _populate_hand() -> void:
	if _hand_box == null:
		return
	for c in _hand_box.get_children():
		c.queue_free()

	if Global.science_papers.is_empty():
		var lbl := Label.new()
		lbl.text = "No papers.\nConvert reports below:"
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		lbl.add_theme_color_override("font_color", COLOR_DIM)
		_hand_box.add_child(lbl)
	else:
		for paper: Dictionary in Global.science_papers:
			_hand_box.add_child(_make_hand_card(paper))

	_populate_convert_box()


func _make_hand_card(paper: Dictionary) -> Control:
	var sidx: int = clampi(paper.get("science_type", 0), 0, LINK_COLORS.size() - 1)
	var tier: int = paper.get("tier", 1)
	var val:  int = paper.get("value", 0)
	var tc: Color = LINK_COLORS[sidx]

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(190, 54)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var sbox := StyleBoxFlat.new()
	sbox.bg_color = tc.darkened(0.80)
	sbox.border_color = tc
	sbox.set_border_width_all(1)
	sbox.set_corner_radius_all(3)
	sbox.content_margin_left   = 6
	sbox.content_margin_right  = 6
	sbox.content_margin_top    = 4
	sbox.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", sbox)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)

	# Mini visual: 42×42 paper sketch
	var preview := Control.new()
	preview.custom_minimum_size = Vector2(42, 42)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_paper := paper
	preview.draw.connect(func() -> void: _draw_mini_paper(preview, cap_paper))
	row.add_child(preview)

	var txt := VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.add_theme_constant_override("separation", 2)
	row.add_child(txt)

	var name_lbl := Label.new()
	name_lbl.text = "T%d  %s" % [tier, TYPE_NAMES[sidx]]
	name_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	name_lbl.add_theme_color_override("font_color", tc)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.add_child(name_lbl)

	var val_lbl := Label.new()
	val_lbl.text = "%d pts" % val
	val_lbl.add_theme_font_size_override("font_size", Global.fs(12))
	val_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.add_child(val_lbl)

	var links_lbl := Label.new()
	links_lbl.text = _paper_link_summary(paper)
	links_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	links_lbl.add_theme_color_override("font_color", Color(tc, 0.60))
	links_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt.add_child(links_lbl)

	var uid = paper.get("uid", 0)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			_pick_up_from_hand(uid))

	return card


func _paper_link_summary(paper: Dictionary) -> String:
	var parts: Array[String] = []
	var wtype: int = paper.get("west_type", GENERAL)
	var w_io: String = ">" if paper.get("west_out", false) else "<"
	parts.append("W%s[%s]" % [w_io, TYPE_NAMES[clampi(wtype, 0, 5)]])
	for lk: Dictionary in paper.get("links", []):
		var dir_s = ["N","E","S"][clampi(int(lk["direction"]), 0, 2)]
		var io_s  = ">" if bool(lk.get("out", false)) else "<"
		parts.append(dir_s + io_s + TYPE_NAMES[clampi(int(lk.get("type", GENERAL)), 0, 5)].left(3))
	return " ".join(parts)


# ── Convert reports ────────────────────────────────────────────────────────────

func _populate_convert_box() -> void:
	if _cvt_box == null:
		return
	for c in _cvt_box.get_children():
		c.queue_free()

	var found := false
	for item: Dictionary in Global.ship_storage:
		var rid: String = item.get("id", "")
		if not REPORT_TYPES.has(rid):
			continue
		var qty: int = int(item.get("quantity", 0))
		if qty <= 0:
			continue
		found = true
		var tier: int    = int(item.get("tier", 1))
		var sidx: int    = REPORT_TYPES[rid]
		var tc: Color    = LINK_COLORS[clampi(sidx, 0, LINK_COLORS.size() - 1)]

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_cvt_box.add_child(row)

		var lbl := Label.new()
		lbl.text = "T%d %s x%d" % [tier, item.get("name", rid).left(16), qty]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		lbl.add_theme_color_override("font_color", tc)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)

		var btn := Button.new()
		btn.text = "+ Paper"
		btn.add_theme_font_size_override("font_size", Global.fs(8))
		btn.custom_minimum_size = Vector2(60, 0)
		var cap_rid  := rid
		var cap_tier := tier
		var cap_sidx := sidx
		btn.pressed.connect(func() -> void:
			_convert_report(cap_rid, cap_tier, cap_sidx))
		row.add_child(btn)

	if not found:
		var lbl := Label.new()
		lbl.text = "No reports in ship storage."
		lbl.add_theme_font_size_override("font_size", Global.fs(9))
		lbl.add_theme_color_override("font_color", COLOR_DIM)
		_cvt_box.add_child(lbl)


func _convert_report(report_id: String, tier: int, science_type: int) -> void:
	for i in range(Global.ship_storage.size()):
		var item: Dictionary = Global.ship_storage[i]
		if item.get("id", "") != report_id:
			continue
		var qty: int = int(item.get("quantity", 1))
		if qty <= 1:
			Global.ship_storage.remove_at(i)
		else:
			Global.ship_storage[i]["quantity"] = qty - 1
		break

	var paper := _gen_paper(tier, science_type)
	Global.science_papers.append(paper)
	_show_status("Generated T%d %s paper." % [tier, TYPE_NAMES[clampi(science_type, 0, 5)]])
	_populate_hand()


# ── Paper generation ───────────────────────────────────────────────────────────

func _gen_paper(tier: int, science_type: int) -> Dictionary:
	var paper: Dictionary = {
		"uid":          randi(),
		"tier":         tier,
		"science_type": science_type,
		"links":        [],
	}
	paper["west_type"] = GENERAL if randi() % 100 < 80 else science_type
	paper["west_out"]  = randi() % 100 < 40

	match tier:
		1:
			_add_link(paper, randi() % 3, science_type)
			paper["value"] = randi_range(1, 10)
		2:
			var d: int = randi() % 3
			_add_link(paper, d, science_type)
			_add_link(paper, (d + 1) % 3, science_type)
			paper["value"] = randi_range(10, 50)
		_:
			for d in 3:
				_add_link(paper, d, science_type)
			paper["value"] = randi_range(50, 500)
	return paper


func _add_link(paper: Dictionary, direction: int, science_type: int) -> void:
	var is_out: bool = randi() % 2 == 1
	var dice: int    = randi() % 100
	var ltype: int
	if dice < 50:
		ltype = science_type
	elif dice < 70:
		ltype = GENERAL
	else:
		ltype = randi() % 5
	paper["links"].append({"direction": direction, "out": is_out, "type": ltype})


## Generates a start paper dict (is_start=true) with randomised links.
## Only called once per tech; result is cached in _tech_start_papers.
func _gen_start_paper(science_type: int) -> Dictionary:
	var paper: Dictionary = {
		"uid":          randi(),
		"tier":         0,
		"science_type": science_type,
		"links":        [],
		"value":        0,
		"is_start":     true,
	}
	_add_link(paper, 0, science_type)  # North
	_add_link(paper, 1, science_type)  # East
	_add_link(paper, 2, science_type)  # South
	return paper


## Places the start paper for the given tech, replacing any previous one.
## The paper is generated once per tech and cached — re-selecting the same tech
## always produces the same start paper.
func _place_start_paper(tech: Dictionary) -> void:
	var tid: String    = tech.get("id", "")
	var start_cell     := Vector2i(START_COL, START_ROW)
	# Remove any start paper currently on the board
	for cell: Vector2i in _board.keys():
		if _board[cell].get("is_start", false):
			if _board_paper_nodes.has(cell):
				_board_paper_nodes[cell].hide()
				_board_paper_nodes[cell].queue_free()
				_board_paper_nodes.erase(cell)
			_board.erase(cell)
			break
	# Generate the paper the first time; reuse on subsequent selections
	if not _tech_start_papers.has(tid):
		var cat: String = tech.get("category", "")
		var stype: int  = CATEGORY_TYPES.get(cat, GENERAL)
		var p           := _gen_start_paper(stype)
		p["rotation"]   = 0
		_tech_start_papers[tid] = p
	var paper = _tech_start_papers[tid].duplicate(true)
	_board[start_cell] = paper
	_spawn_board_paper(start_cell, paper)
	_board_bg.queue_redraw()


# ── Hold / place / pick up ─────────────────────────────────────────────────────

func _pick_up_from_hand(uid: int) -> void:
	if not _held_paper.is_empty():
		return
	for i in range(Global.science_papers.size()):
		if Global.science_papers[i].get("uid", -1) != uid:
			continue
		_held_paper    = Global.science_papers[i].duplicate(true)
		_held_rotation = 0
		Global.science_papers.remove_at(i)
		_populate_hand()
		_update_hint("Holding T%d %s — click board to place  |  R = rotate  |  Esc / right-click = cancel" % [
			_held_paper.get("tier", 1),
			TYPE_NAMES[clampi(_held_paper.get("science_type", 0), 0, 5)]])
		return


func _cancel_hold() -> void:
	if _held_paper.is_empty():
		return
	_held_paper.erase("rotation")
	Global.science_papers.append(_held_paper)
	_held_paper    = {}
	_held_rotation = 0
	_update_hint("Pick up a paper from the hand [>], place it on the board.")
	_populate_hand()
	_update_ghost()
	_board_bg.queue_redraw()


func _place_paper(cell: Vector2i) -> void:
	if _held_paper.is_empty() or _board.has(cell):
		return
	var placed := _held_paper.duplicate(true)
	placed["rotation"] = _held_rotation
	_board[cell]   = placed
	_held_paper    = {}
	_held_rotation = 0
	_update_hint("Pick up a paper from the hand [>], place it on the board.")
	_spawn_board_paper(cell, placed)
	_update_sum()
	_update_ghost()
	_board_bg.queue_redraw()


func _pick_up_from_board(cell: Vector2i) -> void:
	if not _board.has(cell) or not _held_paper.is_empty():
		return
	var paper: Dictionary = _board[cell]
	if paper.get("is_start", false):
		return
	_held_paper    = paper.duplicate(true)
	_held_rotation = paper.get("rotation", 0)
	_board.erase(cell)
	if _board_paper_nodes.has(cell):
		_board_paper_nodes[cell].queue_free()
		_board_paper_nodes.erase(cell)
	_update_hint("Holding T%d %s — R = rotate  |  Esc = cancel" % [
		_held_paper.get("tier", 1),
		TYPE_NAMES[clampi(_held_paper.get("science_type", 0), 0, 5)]])
	_update_sum()
	_board_bg.queue_redraw()


func _on_clear_board() -> void:
	# Return non-start papers to hand; discard start paper (generated, not from inventory)
	for cell: Vector2i in _board:
		if not _board[cell].get("is_start", false):
			var p: Dictionary = _board[cell].duplicate(true)
			p.erase("rotation")
			Global.science_papers.append(p)
	# Hide immediately so there is no one-frame visual ghost
	for node in _board_paper_nodes.values():
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	_board.clear()
	_board_paper_nodes.clear()
	# If holding the start paper, discard it; if holding a normal paper, return to hand
	if not _held_paper.is_empty():
		if _held_paper.get("is_start", false):
			_held_paper    = {}
			_held_rotation = 0
			_update_ghost()
		else:
			_cancel_hold()
	# Re-place start paper at default position if a tech is still active
	if not _selected_tech.is_empty():
		_place_start_paper(_selected_tech)
	else:
		_update_ghost()
		_update_sum()
		_board_bg.queue_redraw()
		_populate_hand()


## Called before the scene changes (e.g. player goes to surface).
## Puts all non-start board papers and any held paper back into Global.science_papers
## so they are not lost when this node is freed.
func save_board_to_hand() -> void:
	for cell: Vector2i in _board:
		if not _board[cell].get("is_start", false):
			var p: Dictionary = _board[cell].duplicate(true)
			p.erase("rotation")
			Global.science_papers.append(p)
	if not _held_paper.is_empty() and not _held_paper.get("is_start", false):
		var p: Dictionary = _held_paper.duplicate(true)
		p.erase("rotation")
		Global.science_papers.append(p)


# ── Board input ────────────────────────────────────────────────────────────────

func _on_board_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _is_panning:
			_world_node.position = _pan_origin_node + (_to_svp(event.position) - _pan_origin_svp)
			_board_bg.queue_redraw()
			_update_ghost()
			return
		var nc := _pos_to_cell(event.position)
		if nc != _hover_cell:
			_hover_cell = nc
			_update_ghost()
			_board_bg.queue_redraw()
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_MIDDLE:
				_is_panning = event.pressed
				if event.pressed:
					_pan_origin_svp = _to_svp(event.position)
					_pan_origin_node = _world_node.position
				return
		if not event.pressed:
			return
		var cell := _pos_to_cell(event.position)
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if not _cell_valid(cell):
					return
				if not _held_paper.is_empty():
					_place_paper(cell)
				else:
					_pick_up_from_board(cell)
			MOUSE_BUTTON_RIGHT:
				if not _held_paper.is_empty():
					_cancel_hold()
				elif _cell_valid(cell):
					_pick_up_from_board(cell)
			MOUSE_BUTTON_WHEEL_UP:
				if not _held_paper.is_empty():
					_rotate_interaction(1)
				else:
					_do_zoom(1, event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if not _held_paper.is_empty():
					_rotate_interaction(-1)
				else:
					_do_zoom(-1, event.position)


## Container mouse pos → SubViewport pixel pos (accounts for stretch scaling).
func _to_svp(container_pos: Vector2) -> Vector2:
	if _board_svc.size.x <= 0 or _board_svc.size.y <= 0:
		return container_pos
	return container_pos * Vector2(_board_svp.size) / Vector2(_board_svc.size)


## SubViewport pixel pos → board world space.
func _svp_to_world(svp_pos: Vector2) -> Vector2:
	return (svp_pos - _world_node.position) / _world_node.scale.x


func _pos_to_cell(pos: Vector2) -> Vector2i:
	var w := _svp_to_world(_to_svp(pos))
	return Vector2i(int(floorf(w.x / CELL)), int(floorf(w.y / CELL)))


func _cell_valid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < COLS and cell.y >= 0 and cell.y < ROWS


## Zoom in (delta=+1) or out (delta=-1), keeping the point under cursor fixed.
func _do_zoom(delta: int, container_pos: Vector2) -> void:
	var svp_pos := _to_svp(container_pos)
	var old_z := _world_node.scale.x
	var new_z := clampf(old_z * (1.0 + delta * 0.18), ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(old_z, new_z):
		return
	_world_node.position = svp_pos - ((svp_pos - _world_node.position) / old_z) * new_z
	_world_node.scale = Vector2(new_z, new_z)
	_board_bg.queue_redraw()
	_update_ghost()


## Rotate +1 (CW) or -1 (CCW).
## While holding: rotates the held paper.
## Otherwise: rotates the placed paper at the current hover cell in-place.
func _rotate_interaction(delta: int) -> void:
	if not _held_paper.is_empty():
		_held_rotation = (_held_rotation + delta + 4) % 4
		_update_hint("Holding T%d %s — %d°  (scroll/R=rotate, Esc=cancel)" % [
			_held_paper.get("tier", 1),
			TYPE_NAMES[clampi(_held_paper.get("science_type", 0), 0, 5)],
			_held_rotation * 90])
		_update_ghost()
		_board_bg.queue_redraw()
	elif _cell_valid(_hover_cell) and _board.has(_hover_cell):
		var paper = _board[_hover_cell]
		paper["rotation"] = (paper["rotation"] + delta + 4) % 4
		if _board_paper_nodes.has(_hover_cell):
			_board_paper_nodes[_hover_cell].rotation = paper["rotation"] * (PI / 2.0)
		_update_sum()
		_board_bg.queue_redraw()


# ── Connection logic ───────────────────────────────────────────────────────────

## Returns {is_in, type} for a paper's connector at a given board direction,
## accounting for the paper's rotation. Returns null if no connector there.
func _get_connector(paper: Dictionary, board_dir: int) -> Variant:
	var rot: int     = paper.get("rotation", 0)
	var nat_dir: int = (board_dir - rot + 4) % 4
	if nat_dir == 3:
		return {"is_in": not bool(paper.get("west_out", false)), "type": int(paper.get("west_type", GENERAL))}
	for lk: Dictionary in paper.get("links", []):
		if int(lk["direction"]) == nat_dir:
			return {"is_in": not bool(lk.get("out", false)), "type": int(lk.get("type", GENERAL))}
	return null


## True if two connectors are compatible: one IN + one OUT, types match (or either GENERAL).
func _compatible(ca: Variant, cb: Variant) -> bool:
	if ca == null or cb == null:
		return false
	if bool(ca["is_in"]) == bool(cb["is_in"]):
		return false
	var ta: int = int(ca["type"])
	var tb: int = int(cb["type"])
	return ta == GENERAL or tb == GENERAL or ta == tb


## BFS — returns array of arrays of Vector2i, one per connected component.
func _find_components() -> Array:
	var visited: Dictionary = {}
	var components: Array   = []
	for cell: Vector2i in _board:
		if visited.has(cell):
			continue
		var comp: Array  = []
		var queue: Array = [cell]
		visited[cell] = true
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_front()
			comp.append(cur)
			var pa: Dictionary = _board[cur]
			for adj: Array in ADJ:
				var nb: Vector2i = cur + Vector2i(adj[0])
				if not _board.has(nb) or visited.has(nb):
					continue
				var pb: Dictionary = _board[nb]
				if _compatible(_get_connector(pa, int(adj[1])), _get_connector(pb, int(adj[2]))):
					visited[nb] = true
					queue.append(nb)
		components.append(comp)
	return components


## Returns a set of cells that are in the largest connected component.
func _best_component_cells() -> Dictionary:
	var comps := _find_components()
	var best: Array = []
	for comp: Array in comps:
		if comp.size() > best.size():
			best = comp
	var result: Dictionary = {}
	for cell: Vector2i in best:
		result[cell] = true
	return result


func _update_sum() -> void:
	var comps := _find_components()
	var best := 0
	for comp: Array in comps:
		var s := 0
		for cell: Vector2i in comp:
			s += int(_board.get(cell, {}).get("value", 0))
		if s > best:
			best = s
	_sum = best

	if _sum_lbl != null:
		_sum_lbl.text = "Chain: %d pts" % _sum

	var target: int = int(_selected_tech.get("research_points", 0))
	var can_discover := not _selected_tech.is_empty() and _sum >= target
	if _sum_lbl != null:
		var c := COLOR_GREEN if can_discover else COLOR_LIGHT
		_sum_lbl.add_theme_color_override("font_color", c)
	if _discover_btn != null:
		_discover_btn.disabled = not can_discover

	_update_chain_highlights()
	_board_bg.queue_redraw()


# ── Discovery ──────────────────────────────────────────────────────────────────

func _on_discover() -> void:
	var tid: String = _selected_tech.get("id", "")
	if tid.is_empty() or _sum < int(_selected_tech.get("research_points", 9999)):
		return
	if not Global.completed_research.has(tid):
		Global.completed_research.append(tid)
	tech_discovered.emit(tid)
	_show_status("%s DISCOVERED!" % _selected_tech.get("name", tid), COLOR_GREEN)
	_selected_tech = {}
	_target_lbl.text = "< Select a tech"
	_discover_btn.disabled = true
	_consume_board_papers()  # papers are spent — not returned to hand
	_populate_tech_list()
	_populate_hand()


## Clears the board after a successful discovery. Board papers are consumed
## (not returned to Global.science_papers) — only the start paper is freed.
func _consume_board_papers() -> void:
	for node in _board_paper_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	_board.clear()
	_board_paper_nodes.clear()
	if not _held_paper.is_empty():
		_cancel_hold()
	else:
		_update_ghost()
		_update_sum()
		_board_bg.queue_redraw()


# ── Paper node management ──────────────────────────────────────────────────────

func _spawn_board_paper(cell: Vector2i, paper: Dictionary) -> void:
	if _paper_scene == null:
		return
	var node: SciencePaper2D = _paper_scene.instantiate()
	_board_node.add_child(node)
	node.set_process(false)
	node.set_physics_process(false)
	node.position = Vector2(cell.x * CELL + CELL * 0.5, cell.y * CELL + CELL * 0.5)
	node.scale    = Vector2(PAPER_SCALE, PAPER_SCALE)
	node.rotation = paper.get("rotation", 0) * (PI / 2.0)
	_apply_paper_to_node(paper, node)
	_board_paper_nodes[cell] = node


## Applies stored paper dict data to a SciencePaper2D node's sprites.
## Must be called after the node has entered the scene tree (so @onready vars are set).
func _apply_paper_to_node(paper: Dictionary, node: SciencePaper2D) -> void:
	node.label_value.text  = str(paper.get("value", 0))
	node.paper_type.frame  = paper.get("science_type", 0)

	# West connector: start papers use frame 18 (origin indicator)
	if paper.get("is_start", false):
		node.west_in.frame = 18
	elif paper.get("west_out", false):
		node.west_out.frame = 6 + int(paper.get("west_type", GENERAL))
		node.west_in.frame  = 21
	else:
		node.west_in.frame  = 12 + int(paper.get("west_type", GENERAL))
		node.west_out.frame = 22

	# Reset N / E / S to scene defaults: closed passive line (18) + invisible OUT (22)
	node.north_in.frame  = 18
	node.north_out.frame = 22
	node.east_in.frame   = 18
	node.east_out.frame  = 22
	node.south_in.frame  = 18
	node.south_out.frame = 22

	# Apply stored links
	for lk: Dictionary in paper.get("links", []):
		var dir: int     = int(lk["direction"])
		var is_out: bool = bool(lk.get("out", false))
		var ltype: int   = int(lk.get("type", GENERAL))
		if is_out:
			# OUT active (frame 6+type), pair IN side hidden (21)
			match dir:
				0: node.north_out.frame = 6 + ltype; node.north_in.frame = 21
				1: node.east_out.frame  = 6 + ltype; node.east_in.frame  = 21
				2: node.south_out.frame = 6 + ltype; node.south_in.frame = 21
		else:
			# IN active (frame 12+type), OUT side already 22 from reset
			match dir:
				0: node.north_in.frame = 12 + ltype
				1: node.east_in.frame  = 12 + ltype
				2: node.south_in.frame = 12 + ltype


func _update_ghost() -> void:
	if _ghost_node != null and is_instance_valid(_ghost_node):
		_ghost_node.queue_free()
	_ghost_node = null

	if _held_paper.is_empty() or not _cell_valid(_hover_cell) or _board.has(_hover_cell):
		return
	if _paper_scene == null:
		return

	var ghost_paper := _held_paper.duplicate(true)
	ghost_paper["rotation"] = _held_rotation

	_ghost_node = _paper_scene.instantiate()
	_board_node.add_child(_ghost_node)
	_ghost_node.set_process(false)
	_ghost_node.set_physics_process(false)
	_ghost_node.position    = Vector2(_hover_cell.x * CELL + CELL * 0.5, _hover_cell.y * CELL + CELL * 0.5)
	_ghost_node.scale       = Vector2(PAPER_SCALE, PAPER_SCALE)
	_ghost_node.modulate.a  = 0.50
	_ghost_node.rotation    = _held_rotation * (PI / 2.0)
	_apply_paper_to_node(ghost_paper, _ghost_node)


## Dim papers that are not part of the best connected chain.
func _update_chain_highlights() -> void:
	if _board_paper_nodes.is_empty():
		return
	var best_cells := _best_component_cells()
	var has_chain  := not best_cells.is_empty()
	for cell: Vector2i in _board_paper_nodes:
		var node: SciencePaper2D = _board_paper_nodes[cell]
		if not has_chain or best_cells.has(cell):
			node.modulate = Color.WHITE
		else:
			node.modulate = Color(0.50, 0.50, 0.55, 1.0)


# ── Board drawing (grid background, hover, connection lines) ───────────────────

func _draw_board() -> void:
	# Checkerboard grid
	for r in ROWS:
		for c in COLS:
			var tl := Vector2(c * CELL, r * CELL)
			var bg: Color = Color(0.09, 0.11, 0.14) if (c + r) % 2 == 0 else Color(0.11, 0.13, 0.16)
			_board_bg.draw_rect(Rect2(tl, Vector2(CELL, CELL)), bg)
			_board_bg.draw_rect(Rect2(tl, Vector2(CELL, CELL)), Color(0.18, 0.21, 0.25), false, 0.5)

	# Start cell glow (visible even when empty, disappears without a selected tech)
	if not _selected_tech.is_empty():
		var stl := Vector2(START_COL * CELL, START_ROW * CELL)
		_board_bg.draw_rect(Rect2(stl, Vector2(CELL, CELL)), Color(COLOR_CYAN, 0.06))
		_board_bg.draw_rect(Rect2(stl, Vector2(CELL, CELL)), Color(COLOR_CYAN, 0.35), false, 1.0)

	# Hover highlight
	if _cell_valid(_hover_cell):
		var htl := Vector2(_hover_cell.x * CELL, _hover_cell.y * CELL)
		if not _held_paper.is_empty():
			var col: Color = Color(0.90, 0.25, 0.10, 0.15) if _board.has(_hover_cell) \
							 else Color(COLOR_CYAN, 0.12)
			_board_bg.draw_rect(Rect2(htl, Vector2(CELL, CELL)), col)
		elif _board.has(_hover_cell):
			_board_bg.draw_rect(Rect2(htl, Vector2(CELL, CELL)), Color(COLOR_CYAN, 0.07))

	# Connection lines between compatible adjacent paper pairs
	var drawn_edges: Dictionary = {}
	for cell: Vector2i in _board:
		for adj: Array in ADJ:
			var nb: Vector2i = cell + Vector2i(adj[0])
			if not _board.has(nb):
				continue
			var edge_key := "%s_%s" % [str(mini(cell.x * 100 + cell.y, nb.x * 100 + nb.y)),
									   str(maxi(cell.x * 100 + cell.y, nb.x * 100 + nb.y))]
			if drawn_edges.has(edge_key):
				continue
			var ca = _get_connector(_board[cell], int(adj[1]))
			var cb = _get_connector(_board[nb], int(adj[2]))
			if not _compatible(ca, cb):
				continue
			drawn_edges[edge_key] = true
			var out_conn = ca if not bool(ca.get("is_in", true)) else cb
			var ltype: int = clampi(int(out_conn.get("type", GENERAL)), 0, LINK_COLORS.size() - 1)
			var tla := Vector2(cell.x * CELL, cell.y * CELL)
			var tlb := Vector2(nb.x * CELL, nb.y * CELL)
			_board_bg.draw_line(
				_connector_pos(tla, int(adj[1])),
				_connector_pos(tlb, int(adj[2])),
				Color(LINK_COLORS[ltype], 0.85), 3.0)


## Returns the inner connector sprite position in SubViewport space.
## Inner connector = 16 px from paper center in the scene, scaled by PAPER_SCALE.
func _connector_pos(paper_tl: Vector2, dir: int) -> Vector2:
	var ctr := paper_tl + Vector2(CELL * 0.5, CELL * 0.5)
	var d   := 16.0 * PAPER_SCALE
	match dir:
		0: return ctr + Vector2(0.0, -d)   # North
		1: return ctr + Vector2(d,   0.0)  # East
		2: return ctr + Vector2(0.0,  d)   # South
		_: return ctr + Vector2(-d,  0.0)  # West


# ── Mini paper preview (hand card) ────────────────────────────────────────────

func _draw_mini_paper(ctrl: Control, paper: Dictionary) -> void:
	var s := ctrl.size
	var sidx: int = clampi(paper.get("science_type", 0), 0, LINK_COLORS.size() - 1)
	var tc: Color = LINK_COLORS[sidx]

	ctrl.draw_rect(Rect2(Vector2.ZERO, s), tc.darkened(0.70))
	ctrl.draw_rect(Rect2(Vector2.ZERO, s), tc, false, 1.0)

	var h := s / 2.0
	var wc: Color = LINK_COLORS[clampi(paper.get("west_type", GENERAL), 0, 5)]
	if paper.get("west_out", false):
		ctrl.draw_circle(Vector2(3.0, h.y), 4.0, wc)
	else:
		ctrl.draw_arc(Vector2(3.0, h.y), 4.0, 0.0, TAU, 12, wc, 1.5)
	for lk: Dictionary in paper.get("links", []):
		var lpos: Vector2
		match int(lk["direction"]):
			0: lpos = Vector2(h.x, 3.0)
			1: lpos = Vector2(s.x - 3.0, h.y)
			_: lpos = Vector2(h.x, s.y - 3.0)
		var lc: Color = LINK_COLORS[clampi(int(lk.get("type", GENERAL)), 0, LINK_COLORS.size() - 1)]
		if bool(lk.get("out", false)):
			ctrl.draw_circle(lpos, 4.0, lc)
		else:
			ctrl.draw_arc(lpos, 4.0, 0.0, TAU, 12, lc, 1.5)


# ── UI helpers ─────────────────────────────────────────────────────────────────

func _update_hint(text: String) -> void:
	if _hint_lbl != null:
		_hint_lbl.text = text
		_hint_lbl.add_theme_color_override("font_color",
			COLOR_CYAN if not _held_paper.is_empty() else COLOR_DIM)


func _show_status(text: String, color: Color = COLOR_DIM) -> void:
	if _status_lbl != null:
		_status_lbl.text = text
		_status_lbl.add_theme_color_override("font_color", color)


func _add_col_header(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", Global.fs(9))
	lbl.add_theme_color_override("font_color", COLOR_DIM)
	parent.add_child(lbl)


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep


func _vsep() -> VSeparator:
	var sep := VSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep
