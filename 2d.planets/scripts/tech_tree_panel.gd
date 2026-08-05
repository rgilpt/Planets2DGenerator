class_name TechTreePanel
extends Control

## Spacecraft research tech tree viewer.
## Built entirely in code — no companion .tscn required.
## Opened by the Science Analyser interactable.

signal close_requested

# ── Palette ───────────────────────────────────────────────────────────────────

const COLOR_BG          := Color(0.06, 0.08, 0.11, 0.97)
const COLOR_CYAN        := Color(0.20, 0.90, 0.90, 1.00)
const COLOR_KEY         := Color(0.55, 0.65, 0.60, 1.00)
const COLOR_LIGHT       := Color(0.88, 0.88, 0.88, 1.00)
const COLOR_LOCKED      := Color(0.32, 0.32, 0.35, 1.00)
const COLOR_AVAILABLE   := Color(0.82, 0.86, 0.90, 1.00)
const COLOR_IN_PROGRESS := Color(1.00, 0.85, 0.20, 1.00)
const COLOR_COMPLETE    := Color(0.25, 1.00, 0.45, 1.00)
const COLOR_DANGER      := Color(1.00, 0.40, 0.20, 1.00)

const CATEGORY_COLORS := {
	"planetary_science":  Color(0.85, 0.58, 0.25),
	"atmospheric_science":Color(0.35, 0.72, 0.95),
	"xenobiology":        Color(0.30, 0.88, 0.48),
	"astrophysics":       Color(0.68, 0.42, 0.92),
	"probe_engineering":  Color(0.92, 0.88, 0.28),
	"materials_science":  Color(0.25, 0.82, 0.78),
	"xenoarchaeology":    Color(0.88, 0.35, 0.35),
}

# ── Layout refs ───────────────────────────────────────────────────────────────

var _current_tier: int = 1
var _selected_tech: Dictionary = {}
var _tier_btns: Array = []     # Array[Button]
var _cards_root: Control       # FlowContainer — rebuilt per tier
var _detail_root: VBoxContainer


# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_build_ui()
	_show_tier(1)


func refresh() -> void:
	_show_tier(_current_tier)
	if not _selected_tech.is_empty():
		_show_detail(_selected_tech)


# ── UI construction ───────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Dim backdrop — clicking outside does nothing (panel is modal)
	var bd := ColorRect.new()
	bd.color = Color(0.0, 0.0, 0.0, 0.62)
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bd)

	# Centre wrapper
	var wrap := CenterContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(wrap)

	# Main card
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1020, 610)
	var sbox := StyleBoxFlat.new()
	sbox.bg_color = COLOR_BG
	sbox.set_border_width_all(1)
	sbox.border_color = Color(COLOR_CYAN, 0.35)
	sbox.set_corner_radius_all(5)
	card.add_theme_stylebox_override("panel", sbox)
	wrap.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   16)
	margin.add_theme_constant_override("margin_right",  16)
	margin.add_theme_constant_override("margin_top",    12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Header row
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title_lbl := Label.new()
	title_lbl.text = "RESEARCH  —  TECH TREE"
	title_lbl.add_theme_color_override("font_color", COLOR_CYAN)
	title_lbl.add_theme_font_size_override("font_size", Global.fs(14))
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "  X  "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color",       Color(0.55, 0.55, 0.55))
	close_btn.add_theme_color_override("font_hover_color", COLOR_LIGHT)
	close_btn.add_theme_font_size_override("font_size", Global.fs(18))
	close_btn.pressed.connect(func(): emit_signal("close_requested"))
	hdr.add_child(close_btn)

	var sep_line := ColorRect.new()
	sep_line.color = Color(COLOR_CYAN, 0.18)
	sep_line.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep_line)

	# Tier tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	vbox.add_child(tabs)

	var tier_names := ["I  FOUNDATION", "II  APPLIED", "III  ADVANCED", "IV  DEEP", "V  FRONTIER"]
	for i in 5:
		var t := i + 1
		var btn := Button.new()
		btn.text = tier_names[i]
		btn.custom_minimum_size = Vector2(118, 26)
		btn.add_theme_font_size_override("font_size", Global.fs(9))
		var tier_val := t
		btn.pressed.connect(func(): _show_tier(tier_val))
		tabs.add_child(btn)
		_tier_btns.append(btn)

	var tabs_spacer := Control.new()
	tabs_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(tabs_spacer)

	# Legend
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 10)
	tabs.add_child(legend)
	for pair in [["COMPLETE", COLOR_COMPLETE], ["IN PROGRESS", COLOR_IN_PROGRESS],
				 ["AVAILABLE", COLOR_AVAILABLE], ["LOCKED", COLOR_LOCKED]]:
		var ll := Label.new()
		ll.text = "● " + pair[0]
		ll.add_theme_font_size_override("font_size", Global.fs(8))
		ll.add_theme_color_override("font_color", pair[1])
		legend.add_child(ll)

	# Two-column body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	vbox.add_child(body)

	# Left: scrollable card area
	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(left_scroll)

	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	left_scroll.add_child(flow)
	_cards_root = flow

	# Divider
	var div := ColorRect.new()
	div.color = Color(COLOR_CYAN, 0.12)
	div.custom_minimum_size = Vector2(1, 0)
	body.add_child(div)

	# Right: detail panel
	var right_scroll := ScrollContainer.new()
	right_scroll.custom_minimum_size       = Vector2(290, 0)
	right_scroll.size_flags_vertical       = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode    = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(right_scroll)

	_detail_root = VBoxContainer.new()
	_detail_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_root.add_theme_constant_override("separation", 6)
	right_scroll.add_child(_detail_root)

	_set_detail_placeholder()


# ── Tier display ──────────────────────────────────────────────────────────────

func _show_tier(tier: int) -> void:
	_current_tier = tier

	for i in _tier_btns.size():
		var btn: Button = _tier_btns[i]
		if i + 1 == tier:
			btn.add_theme_color_override("font_color", COLOR_CYAN)
		else:
			btn.remove_theme_color_override("font_color")

	for child in _cards_root.get_children():
		child.queue_free()

	var techs: Array = Global.tech_tree.filter(
		func(t: Dictionary) -> bool: return int(t.get("tier", 0)) == tier)

	if techs.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No techs in this tier yet."
		empty_lbl.add_theme_color_override("font_color", COLOR_LOCKED)
		empty_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		_cards_root.add_child(empty_lbl)
		return

	for tech in techs:
		_cards_root.add_child(_make_card(tech))


# ── Card builder ──────────────────────────────────────────────────────────────

func _make_card(tech: Dictionary) -> Control:
	var tid: String  = tech.get("id", "")
	var status: String = _get_status(tech)
	var cat: String  = tech.get("category", "")
	var cat_col: Color = CATEGORY_COLORS.get(cat, Color.WHITE)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(158, 82)

	var sbox := StyleBoxFlat.new()
	sbox.set_corner_radius_all(3)
	sbox.set_border_width_all(1)
	sbox.content_margin_left   = 8
	sbox.content_margin_right  = 8
	sbox.content_margin_top    = 6
	sbox.content_margin_bottom = 6
	match status:
		"completed":
			sbox.bg_color     = Color(0.04, 0.14, 0.07, 0.97)
			sbox.border_color = Color(COLOR_COMPLETE, 0.70)
		"in_progress":
			sbox.bg_color     = Color(0.14, 0.11, 0.03, 0.97)
			sbox.border_color = Color(COLOR_IN_PROGRESS, 0.80)
		"available":
			sbox.bg_color     = Color(0.07, 0.09, 0.13, 0.97)
			sbox.border_color = Color(cat_col, 0.65)
		_:
			sbox.bg_color     = Color(0.06, 0.06, 0.08, 0.90)
			sbox.border_color = Color(0.22, 0.22, 0.25, 1.0)
	card.add_theme_stylebox_override("panel", sbox)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 3)
	card.add_child(inner)

	# Top row: category pill + status icon
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(top_row)

	var cat_lbl := Label.new()
	cat_lbl.text = _short_cat(cat)
	cat_lbl.add_theme_font_size_override("font_size", Global.fs(7))
	cat_lbl.add_theme_color_override("font_color",
		cat_col if status != "locked" else COLOR_LOCKED)
	cat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(cat_lbl)

	var icon_lbl := Label.new()
	match status:
		"completed":   icon_lbl.text = "✓"
		"in_progress": icon_lbl.text = "▶"
		_:             icon_lbl.text = ""
	icon_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	var icon_color: Color
	match status:
		"completed":   icon_color = COLOR_COMPLETE
		"in_progress": icon_color = COLOR_IN_PROGRESS
		_:             icon_color = COLOR_LOCKED
	icon_lbl.add_theme_color_override("font_color", icon_color)
	icon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(icon_lbl)

	# Tech name
	var name_lbl := Label.new()
	name_lbl.text = tech.get("name", tid)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	name_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var name_color: Color
	match status:
		"completed":   name_color = COLOR_COMPLETE
		"in_progress": name_color = COLOR_IN_PROGRESS
		"available":   name_color = COLOR_AVAILABLE
		_:             name_color = COLOR_LOCKED
	name_lbl.add_theme_color_override("font_color", name_color)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(name_lbl)

	# Research points
	var pts_lbl := Label.new()
	pts_lbl.text = "%d pts" % int(tech.get("research_points", 0))
	pts_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	pts_lbl.add_theme_color_override("font_color", Color(0.45, 0.50, 0.48))
	pts_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(pts_lbl)

	# Click handler
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton \
				and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			_show_detail(tech))

	return card


# ── Detail panel ──────────────────────────────────────────────────────────────

func _set_detail_placeholder() -> void:
	var lbl := Label.new()
	lbl.text = "Select a technology\nto see details."
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color", Color(0.40, 0.42, 0.42))
	lbl.add_theme_font_size_override("font_size", Global.fs(10))
	_detail_root.add_child(lbl)


func _show_detail(tech: Dictionary) -> void:
	_selected_tech = tech
	for child in _detail_root.get_children():
		child.queue_free()

	var tid: String    = tech.get("id", "")
	var status: String = _get_status(tech)
	var cat: String    = tech.get("category", "")
	var cat_col: Color = CATEGORY_COLORS.get(cat, Color.WHITE)

	# Name
	var name_lbl := Label.new()
	name_lbl.text = tech.get("name", tid)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_lbl.add_theme_font_size_override("font_size", Global.fs(13))
	var nc: Color
	match status:
		"completed":   nc = COLOR_COMPLETE
		"in_progress": nc = COLOR_IN_PROGRESS
		"available":   nc = COLOR_AVAILABLE
		_:             nc = COLOR_LOCKED
	name_lbl.add_theme_color_override("font_color", nc)
	_detail_root.add_child(name_lbl)

	# Category + tier
	var meta := Label.new()
	meta.text = "%s  ·  TIER %d" % [cat.replace("_", " ").to_upper(), int(tech.get("tier", 0))]
	meta.add_theme_font_size_override("font_size", Global.fs(8))
	meta.add_theme_color_override("font_color", cat_col)
	_detail_root.add_child(meta)

	# Status
	var status_lbl := Label.new()
	match status:
		"completed":
			status_lbl.text = "● COMPLETED"
			status_lbl.add_theme_color_override("font_color", COLOR_COMPLETE)
		"in_progress":
			var sci_name := ""
			var pct := 0
			for node in get_tree().get_nodes_in_group("crew_npc"):
				if node is NPC:
					var ai := node.get_node_or_null("AI")
					if ai != null and ai.has_method("current_research_id") \
							and ai.current_research_id() == tid:
						sci_name = node.npc_name
						pct = int(ai.research_progress() * 100.0)
			status_lbl.text = "▶ IN PROGRESS  %d%%  —  %s" % [pct, sci_name]
			status_lbl.add_theme_color_override("font_color", COLOR_IN_PROGRESS)
		"available":
			status_lbl.text = "● AVAILABLE"
			status_lbl.add_theme_color_override("font_color", COLOR_AVAILABLE)
		_:
			status_lbl.text = "○ LOCKED"
			status_lbl.add_theme_color_override("font_color", COLOR_LOCKED)
	status_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	_detail_root.add_child(status_lbl)

	_add_div()

	# Description
	var desc := Label.new()
	desc.text = tech.get("description", "")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc.add_theme_font_size_override("font_size", Global.fs(9))
	desc.add_theme_color_override("font_color", Color(0.70, 0.76, 0.74))
	_detail_root.add_child(desc)

	_add_div()

	# Prerequisites
	var prereqs: Array = tech.get("prerequisites", [])
	if not prereqs.is_empty():
		_add_header("PREREQUISITES")
		for pid: String in prereqs:
			var done: bool = Global.completed_research.has(pid)
			var pname: String = _tech_name_for(pid)
			_add_item(("✓ " if done else "✗ ") + pname,
				COLOR_COMPLETE if done else COLOR_LOCKED)

	# Research requirements
	var reqs: Array = tech.get("research_requirements", [])
	if not reqs.is_empty():
		_add_header("REQUIREMENTS")
		for req: Dictionary in reqs:
			var met: bool = _req_met(req)
			_add_item(("✓ " if met else "○ ") + _req_text(req),
				COLOR_COMPLETE if met else Color(0.72, 0.76, 0.72))

	# Research cost + station
	_add_header("RESEARCH COST")
	var sig_cost: float = float(tech.get("profile_signature_cost", 0.0))
	_add_item("%d research points  ·  %s" % [
		int(tech.get("research_points", 0)),
		tech.get("research_station", "").replace("_", " ")],
		Color(0.60, 0.65, 0.63))

	if sig_cost > 0.0:
		_add_item("⚠ PROFILE SIGNATURE  +%.0f%%" % (sig_cost * 100.0), COLOR_DANGER)

	# Effects
	var effects: Array = tech.get("effects", [])
	if not effects.is_empty():
		_add_header("EFFECTS")
		for fx: String in effects:
			_add_item("▸ " + fx, Color(0.72, 0.90, 0.78))

	# Unlocks
	var unlocks: Array = tech.get("unlocks", [])
	if not unlocks.is_empty():
		_add_header("UNLOCKS")
		for u: Dictionary in unlocks:
			var utype: String = u.get("type", "?")
			var uid_: String  = u.get("id", "?").replace("_", " ")
			var extra: String = (" +%s" % str(u["value"])) if u.has("value") else ""
			_add_item("▸ [%s]  %s%s" % [utype, uid_, extra], Color(0.55, 0.78, 0.95))

	# Suggest to scientist (available techs only)
	if status == "available":
		_add_div()
		_add_header("SUGGEST TO SCIENTIST")
		var found := false
		for node in get_tree().get_nodes_in_group("crew_npc"):
			if not (node is NPC) or node.role != "Scientist":
				continue
			found = true
			var ai := node.get_node_or_null("AI")
			var sci_lbl: String = node.npc_name
			var btn := Button.new()
			btn.text = "→  %s" % sci_lbl
			btn.add_theme_font_size_override("font_size", Global.fs(9))
			if ai == null or not ai.has_method("suggest_research"):
				btn.disabled = true
			else:
				var cap_ai := ai
				var cap_tid := tid
				btn.pressed.connect(func(): cap_ai.suggest_research(cap_tid))
			_detail_root.add_child(btn)
		if not found:
			_add_item("No scientists aboard.", COLOR_LOCKED)


# ── Detail helpers ────────────────────────────────────────────────────────────

func _add_div() -> void:
	var cr := ColorRect.new()
	cr.color = Color(COLOR_CYAN, 0.12)
	cr.custom_minimum_size = Vector2(0, 1)
	_detail_root.add_child(cr)


func _add_header(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", Global.fs(8))
	lbl.add_theme_color_override("font_color", Color(0.40, 0.46, 0.46))
	_detail_root.add_child(lbl)


func _add_item(text: String, color: Color) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.add_theme_font_size_override("font_size", Global.fs(9))
	lbl.add_theme_color_override("font_color", color)
	_detail_root.add_child(lbl)


# ── Status logic ──────────────────────────────────────────────────────────────

func _get_status(tech: Dictionary) -> String:
	var tid: String = tech.get("id", "")
	if Global.completed_research.has(tid):
		return "completed"
	for node in get_tree().get_nodes_in_group("crew_npc"):
		if node is NPC:
			var ai := node.get_node_or_null("AI")
			if ai != null and ai.has_method("current_research_id") \
					and ai.current_research_id() == tid:
				return "in_progress"
	for pid: String in tech.get("prerequisites", []):
		if not Global.completed_research.has(pid):
			return "locked"
	return "available"


func _req_met(req: Dictionary) -> bool:
	match req.get("type", ""):
		"item_in_storage":
			return Global.storage_has_item(req.get("item", ""), req.get("count", 1))
		"action_performed":
			return Global.get_action_count(req.get("action", "")) >= req.get("count", 1)
	return false


func _req_text(req: Dictionary) -> String:
	match req.get("type", ""):
		"item_in_storage":
			return "%dx %s in storage" % [req.get("count", 1),
				req.get("item", "?").replace("_", " ")]
		"action_performed":
			return "perform '%s'  ×%d  (done: %d)" % [
				req.get("action", "?").replace("_", " "),
				req.get("count", 1),
				Global.get_action_count(req.get("action", ""))]
		"planet_type_orbited":
			return "orbit a %s planet" % req.get("planet_type", "?")
		"probe_mission_completed":
			return "complete %d probe mission(s)" % req.get("count", 1)
		"tech_completed":
			return "complete: %s" % req.get("tech", "?").replace("_", " ")
	return str(req)


func _tech_name_for(tid: String) -> String:
	for t: Dictionary in Global.tech_tree:
		if t.get("id", "") == tid:
			return t.get("name", tid)
	return tid.replace("_", " ").to_upper()


func _short_cat(cat: String) -> String:
	var map := {
		"planetary_science":   "PLANETARY",
		"atmospheric_science": "ATMOSPHERE",
		"xenobiology":         "XENOBIOLOGY",
		"astrophysics":        "ASTROPHYSICS",
		"probe_engineering":   "PROBES",
		"materials_science":   "MATERIALS",
		"xenoarchaeology":     "XENOARCH",
	}
	return map.get(cat, cat.to_upper())
