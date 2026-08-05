class_name LabPanel
extends Control

## Shared lab UI for Science Analyser and Biotech.
##
## Caller sets `lab_name`, `report_types`, and optionally `extra_buttons`,
## then calls `populate()`.
##
## Each entry in report_types:
##   {
##     "id":        "geological_report",
##     "name":      "Geological Report",
##     "skill":     "science",
##     "xp":        8,
##     "value":     350,
##     "short_desc":"...",
##     "consumes":  ["mineral_sample"],   ← accepted sample item ids
##   }
##
## Each entry in extra_buttons:
##   { "label": String, "callback": Callable }

signal close_requested

const COLOR_CYAN   := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_LIGHT  := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_DIM    := Color(0.40, 0.45, 0.50, 1.0)
const COLOR_VALUE  := Color(0.20, 1.00, 0.40, 1.0)
const COLOR_WARN   := Color(1.00, 0.70, 0.20, 1.0)

## Human-readable display names for sample item ids.
const SAMPLE_NAMES: Dictionary = {
	"mineral_sample":     "Mineral Sample",
	"atmospheric_sample": "Atmospheric Sample",
}

const TIER_COLORS: Array = [
	Color(0.60, 0.65, 0.70),   # T1 — Standard (grey-blue)
	Color(0.30, 0.80, 0.45),   # T2 — Advanced (green)
	Color(0.85, 0.55, 1.00),   # T3 — Exotic   (purple)
]

var lab_name:     String = "Lab"
var report_types: Array  = []
var extra_buttons: Array = []

var _title_lbl:   Label         = null
var _sample_box:  VBoxContainer = null   # per-type stock lines
var _report_box:  VBoxContainer = null
var _status_lbl:  Label         = null


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   14)
	margin.add_theme_constant_override("margin_right",  14)
	margin.add_theme_constant_override("margin_top",    14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# ── Header ────────────────────────────────────────────────────────────────
	var header := HBoxContainer.new()
	vbox.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.text = lab_name.to_upper()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", Global.fs(13))
	_title_lbl.add_theme_color_override("font_color", COLOR_CYAN)
	header.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", COLOR_DIM)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_btn)

	vbox.add_child(_hsep())

	# ── Sample stock ──────────────────────────────────────────────────────────
	var stock_hdr := Label.new()
	stock_hdr.text = "SAMPLES IN SHUTTLE HOLD"
	stock_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	stock_hdr.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(stock_hdr)

	_sample_box = VBoxContainer.new()
	_sample_box.add_theme_constant_override("separation", 3)
	vbox.add_child(_sample_box)

	vbox.add_child(_hsep())

	# ── Report buttons ────────────────────────────────────────────────────────
	var report_header := Label.new()
	report_header.text = "SELECT ANALYSIS"
	report_header.add_theme_font_size_override("font_size", Global.fs(9))
	report_header.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(report_header)

	_report_box = VBoxContainer.new()
	_report_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_report_box)

	# ── Extra buttons ─────────────────────────────────────────────────────────
	if not extra_buttons.is_empty():
		vbox.add_child(_hsep())
		for eb: Dictionary in extra_buttons:
			var eb_btn := Button.new()
			eb_btn.text = eb.get("label", "Action")
			eb_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			eb_btn.add_theme_font_size_override("font_size", Global.fs(11))
			var cb: Callable = eb.get("callback", Callable())
			if cb.is_valid():
				eb_btn.pressed.connect(cb)
			vbox.add_child(eb_btn)

	vbox.add_child(_hsep())

	# ── Status line ───────────────────────────────────────────────────────────
	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	_status_lbl.add_theme_color_override("font_color", COLOR_VALUE)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.custom_minimum_size = Vector2(0, 32)
	vbox.add_child(_status_lbl)


func populate() -> void:
	if _title_lbl != null:
		_title_lbl.text = lab_name.to_upper()
	_refresh_sample_stock()
	_rebuild_report_buttons()


# ── Sample stock display ───────────────────────────────────────────────────────

func _refresh_sample_stock() -> void:
	if _sample_box == null:
		return
	for c in _sample_box.get_children():
		c.queue_free()

	var relevant: Dictionary = {}
	for rt: Dictionary in report_types:
		for sid: String in rt.get("consumes", []):
			relevant[sid] = true

	if relevant.is_empty():
		return

	for sid: String in relevant:
		var display_name: String = SAMPLE_NAMES.get(sid, sid.capitalize())
		var tier_counts := _tier_counts_by_id(sid)   # tier_id(int) → count; 0 = no tier

		var header_row := HBoxContainer.new()
		header_row.add_theme_constant_override("separation", 8)
		_sample_box.add_child(header_row)

		var name_lbl := Label.new()
		name_lbl.text = display_name + ":"
		name_lbl.add_theme_font_size_override("font_size", Global.fs(10))
		name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_row.add_child(name_lbl)

		if tier_counts.has(0):
			# Sample has no tier — show plain count.
			var qty_lbl := Label.new()
			qty_lbl.text = "x%d" % tier_counts[0]
			qty_lbl.add_theme_font_size_override("font_size", Global.fs(10))
			qty_lbl.add_theme_color_override("font_color",
				COLOR_VALUE if tier_counts[0] > 0 else COLOR_WARN)
			header_row.add_child(qty_lbl)
		else:
			# Show one chip per tier that exists (T1, T2, T3…).
			var chips_row := HBoxContainer.new()
			chips_row.add_theme_constant_override("separation", 6)
			header_row.add_child(chips_row)

			var any_found := false
			for tier_id: int in [1, 2, 3]:
				var qty: int = tier_counts.get(tier_id, 0)
				if qty == 0:
					continue
				any_found = true
				var tier_color: Color = TIER_COLORS[clampi(tier_id - 1, 0, TIER_COLORS.size() - 1)]
				var chip := Label.new()
				chip.text = "T%d x%d" % [tier_id, qty]
				chip.add_theme_font_size_override("font_size", Global.fs(10))
				chip.add_theme_color_override("font_color", tier_color)
				chips_row.add_child(chip)

			if not any_found:
				var none_lbl := Label.new()
				none_lbl.text = "none"
				none_lbl.add_theme_font_size_override("font_size", Global.fs(10))
				none_lbl.add_theme_color_override("font_color", COLOR_WARN)
				chips_row.add_child(none_lbl)


# ── Report buttons ─────────────────────────────────────────────────────────────

func _rebuild_report_buttons() -> void:
	if _report_box == null:
		return
	for c in _report_box.get_children():
		c.queue_free()

	for rt: Dictionary in report_types:
		var consumes: Array = rt.get("consumes", [])
		var available := _count_for_report(consumes)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_report_box.add_child(row)

		var btn := Button.new()
		btn.text                  = rt.get("name", "Report")
		btn.custom_minimum_size   = Vector2(200, 28)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", Global.fs(11))
		btn.disabled = available <= 0
		btn.pressed.connect(func() -> void: _on_analyse(rt))
		row.add_child(btn)

		# "needs X" tag
		var needs_lbl := Label.new()
		var needs_names: Array = []
		for sid: String in consumes:
			needs_names.append(SAMPLE_NAMES.get(sid, sid))
		needs_lbl.text = "needs: " + " or ".join(needs_names)
		needs_lbl.add_theme_font_size_override("font_size", Global.fs(9))
		needs_lbl.add_theme_color_override("font_color",
			COLOR_VALUE if available > 0 else COLOR_WARN)
		row.add_child(needs_lbl)

		# Description line
		if rt.get("short_desc", "") != "":
			var desc_lbl := Label.new()
			desc_lbl.text = rt.get("short_desc", "")
			desc_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			desc_lbl.add_theme_color_override("font_color", COLOR_DIM)
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_report_box.add_child(desc_lbl)


# ── Analysis ───────────────────────────────────────────────────────────────────

func _on_analyse(rt: Dictionary) -> void:
	var consumes: Array = rt.get("consumes", [])
	if _count_for_report(consumes) <= 0:
		var needs_names: Array = []
		for sid: String in consumes:
			needs_names.append(SAMPLE_NAMES.get(sid, sid))
		_show_status("Need: " + " or ".join(needs_names) + " in shuttle hold.", COLOR_WARN)
		return

	_consume_for_report(consumes)

	var report := {
		"id":            rt.get("id", "report"),
		"name":          rt.get("name", "Report"),
		"category":      "RESOURCES",
		"quantity":      1,
		"unit":          "reports",
		"weight":        1,
		"value":         int(rt.get("value", 0)),
		"container_type":"solid",
		"stackable":     true,
		"planet_type":   Global.current_planet_stats.get("planet_type_name", "UNKNOWN"),
	}
	_add_to_ship_storage(report)
	_award_xp(rt.get("skill", "science"), int(rt.get("xp", 5)))
	_show_status("%s generated and stored." % rt.get("name", "Report"), COLOR_VALUE)
	_refresh_sample_stock()
	_rebuild_report_buttons()


# ── Sample helpers ─────────────────────────────────────────────────────────────

func _count_by_id(sample_id: String) -> int:
	var total := 0
	for item: Dictionary in Global.shuttle_inventory:
		if item.get("id", "") == sample_id:
			total += int(item.get("quantity", 0))
	return total


## Returns { tier_id → count } for samples with a tier field, or { 0 → count } for untired samples.
func _tier_counts_by_id(sample_id: String) -> Dictionary:
	var result: Dictionary = {}
	for item: Dictionary in Global.shuttle_inventory:
		if item.get("id", "") != sample_id:
			continue
		var qty: int = int(item.get("quantity", 1))
		if item.has("tier"):
			var t: int = int(item["tier"])
			result[t] = result.get(t, 0) + qty
		else:
			result[0] = result.get(0, 0) + qty
	if result.is_empty():
		# Return empty tier slots so "none" is shown.
		if sample_id == "mineral_sample":
			result[0] = 0
		else:
			for t: int in [1, 2, 3]:
				result[t] = 0
	return result


func _count_for_report(consumes: Array) -> int:
	var total := 0
	for sid: String in consumes:
		total += _count_by_id(sid)
	return total


func _consume_for_report(consumes: Array) -> void:
	# Prefer the type with the highest available count to avoid stranding last units.
	var best_id := ""
	var best_count := 0
	for sid: String in consumes:
		var c := _count_by_id(sid)
		if c > best_count:
			best_count = c
			best_id    = sid
	if best_id.is_empty():
		return
	for i: int in range(Global.shuttle_inventory.size()):
		var item: Dictionary = Global.shuttle_inventory[i]
		if item.get("id", "") == best_id:
			var qty: int = int(item.get("quantity", 1))
			if qty <= 1:
				Global.shuttle_inventory.remove_at(i)
			else:
				Global.shuttle_inventory[i]["quantity"] = qty - 1
			return


func _add_to_ship_storage(report: Dictionary) -> void:
	for existing: Dictionary in Global.ship_storage:
		if existing.get("id", "") == report["id"] \
		and existing.get("planet_type", "") == report.get("planet_type", ""):
			existing["quantity"] = int(existing.get("quantity", 0)) + 1
			return
	Global.ship_storage.append(report)


func _award_xp(skill: String, amount: int) -> void:
	var players := get_tree().get_nodes_in_group("Player")
	if players.is_empty():
		return
	var sk = players[0].get("skills")
	if sk == null:
		return
	match skill:
		"science":     sk.add_xp(SkillComponent.SCIENCE,     amount)
		"biology":     sk.add_xp(SkillComponent.BIOLOGY,     amount)
		"engineering": sk.add_xp(SkillComponent.ENGINEERING, amount)


func _show_status(text: String, color: Color = COLOR_VALUE) -> void:
	if _status_lbl == null:
		return
	_status_lbl.text = text
	_status_lbl.add_theme_color_override("font_color", color)


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep
