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

## Colors and card chrome now live in UITheme (scripts/ui_theme.gd), shared
## with every other spacecraft overlay panel — use UITheme.COLOR_* directly.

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

## Simple item→item recipes, input sourced from the PLAYER's own carried
## inventory — unlike report_types (which consumes shuttle_inventory
## samples). Used by Biotech (produce → seeds) and the Cooking Station
## (produce → Food Rations).
##   {
##     "id": "seeds_from_corn", "name": "Corn → Seeds",
##     "input_id": "corn", "input_name": "Corn",
##     "output_item": { <full item dict — quantity is overwritten> },
##     "output_item_fn": Callable,  ← optional, takes priority over
##                                     output_item when the result depends on
##                                     something that can change between
##                                     panel opens (e.g. cooking skill level)
##     "output_quantity": 10,
##     "output_to": "player" (default) | "ship_storage",
##     "skill": "biology", "xp": 4,
##     "short_desc": "...",
##   }
var conversion_recipes: Array = []

## Optional multi-ingredient "mix" recipe — {} means no mixing UI is built
## (the default; only the Cooking Station sets this). Distinct from
## conversion_recipes because the ingredient set is chosen live by the
## player via checkboxes rather than being one fixed button per recipe.
##   {
##     "ingredient_ids":   ["corn", "carrot", ...],   ← item ids selectable
##     "max_ingredients":  3,
##     "output_fn":        Callable,  ← (Array[String] crop_ids) -> Dictionary
##     "duration_fn":      Callable,  ← (int ingredient_count) -> float
##     "output_to":        "ship_storage" (default) | "player",
##     "skill": "cooking", "xp_per_ingredient": 4,
##   }
var mix_config: Dictionary = {}
var _mix_selected: Array[String] = []

var _title_lbl:      Label         = null
var _sample_box:      VBoxContainer = null   # per-type stock lines
var _report_box:      VBoxContainer = null
var _conversion_box:  VBoxContainer = null
var _mix_box:         VBoxContainer = null
var _status_lbl:      Label         = null


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Dim backdrop + card chrome shared with every other overlay — see
	# UITheme (scripts/ui_theme.gd).
	add_child(UITheme.make_backdrop())

	# Anchored to a vertical band of the viewport (not just centered) so the
	# panel is capped to the screen height instead of growing past it with a
	# long recipe list (the 3D Printer can have 9+ rows) — content beyond
	# that scrolls instead. Width stays fixed, centered horizontally.
	var outer := Control.new()
	outer.anchor_left   = 0.5
	outer.anchor_right  = 0.5
	outer.anchor_top    = 0.06
	outer.anchor_bottom = 0.94
	outer.offset_left   = -240.0
	outer.offset_right  =  240.0
	outer.mouse_filter  = Control.MOUSE_FILTER_IGNORE
	add_child(outer)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", UITheme.make_card_style())
	outer.add_child(panel)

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
	_title_lbl.add_theme_color_override("font_color", UITheme.COLOR_CYAN)
	header.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_btn)

	vbox.add_child(_hsep())

	# A lab with BOTH report_types and conversion_recipes (Biotech) has enough
	# content to feel cluttered as one long scroll, so it gets split into
	# tabs (same TabContainer approach as officer_computer_panel.gd). A lab
	# with only one of the two (Science Analyser: analysis only; Cooking
	# Station / 3D Printer: conversion only) keeps a single-column layout —
	# a lone "Analysis" or "Produce" tab next to nothing would be pointless.
	if not report_types.is_empty() and not conversion_recipes.is_empty():
		var tabs := TabContainer.new()
		tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(tabs)

		var analysis_tab := _make_scroll_tab("Analysis")
		tabs.add_child(analysis_tab)
		_build_analysis_section(_scroll_body(analysis_tab))

		var produce_tab := _make_scroll_tab("Produce")
		tabs.add_child(produce_tab)
		_build_conversion_section(_scroll_body(produce_tab))
	elif not conversion_recipes.is_empty():
		_build_conversion_section(_scroll_body(vbox))
	else:
		_build_analysis_section(_scroll_body(vbox))

	vbox.add_child(_hsep())

	# ── Status line ───────────────────────────────────────────────────────────
	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	_status_lbl.add_theme_color_override("font_color", UITheme.COLOR_VALUE)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.custom_minimum_size = Vector2(0, 32)
	vbox.add_child(_status_lbl)


## Sample stock + report buttons + extra_buttons (Research Papers / Tech
## Tree, Science Analyser only). Appended to `parent`, which is either the
## root vbox directly (no conversion recipes) or the "Analysis" tab.
func _build_analysis_section(parent: VBoxContainer) -> void:
	var stock_hdr := Label.new()
	stock_hdr.text = "SAMPLES IN SHUTTLE HOLD"
	stock_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	stock_hdr.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	parent.add_child(stock_hdr)

	_sample_box = VBoxContainer.new()
	_sample_box.add_theme_constant_override("separation", 3)
	parent.add_child(_sample_box)

	parent.add_child(_hsep())

	var report_header := Label.new()
	report_header.text = "SELECT ANALYSIS"
	report_header.add_theme_font_size_override("font_size", Global.fs(9))
	report_header.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	parent.add_child(report_header)

	_report_box = VBoxContainer.new()
	_report_box.add_theme_constant_override("separation", 6)
	parent.add_child(_report_box)

	if not extra_buttons.is_empty():
		parent.add_child(_hsep())
		for eb: Dictionary in extra_buttons:
			var eb_btn := Button.new()
			eb_btn.text = eb.get("label", "Action")
			eb_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			eb_btn.add_theme_font_size_override("font_size", Global.fs(11))
			var cb: Callable = eb.get("callback", Callable())
			if cb.is_valid():
				eb_btn.pressed.connect(cb)
			parent.add_child(eb_btn)


## Conversion recipe buttons (produce → seeds, etc.). Appended to `parent`,
## the "Produce" tab — only built at all when conversion_recipes is non-empty.
func _build_conversion_section(parent: VBoxContainer) -> void:
	var conv_header := Label.new()
	conv_header.text = "CONVERT PRODUCE"
	conv_header.add_theme_font_size_override("font_size", Global.fs(9))
	conv_header.add_theme_color_override("font_color", UITheme.COLOR_DIM)
	parent.add_child(conv_header)

	_conversion_box = VBoxContainer.new()
	_conversion_box.add_theme_constant_override("separation", 6)
	parent.add_child(_conversion_box)

	if not mix_config.is_empty():
		parent.add_child(_hsep())

		var mix_header := Label.new()
		mix_header.text = "MIX INGREDIENTS"
		mix_header.add_theme_font_size_override("font_size", Global.fs(9))
		mix_header.add_theme_color_override("font_color", UITheme.COLOR_DIM)
		parent.add_child(mix_header)

		var mix_hint := Label.new()
		mix_hint.text = "Combine 2–%d different ingredients for a quality bonus." \
			% int(mix_config.get("max_ingredients", 3))
		mix_hint.add_theme_font_size_override("font_size", Global.fs(9))
		mix_hint.add_theme_color_override("font_color", UITheme.COLOR_DIM)
		mix_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parent.add_child(mix_hint)

		_mix_box = VBoxContainer.new()
		_mix_box.add_theme_constant_override("separation", 6)
		parent.add_child(_mix_box)


func populate() -> void:
	if _title_lbl != null:
		_title_lbl.text = lab_name.to_upper()
	_refresh_sample_stock()
	_rebuild_report_buttons()
	_rebuild_conversion_buttons()
	_rebuild_mix_section()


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
		name_lbl.add_theme_color_override("font_color", UITheme.COLOR_LIGHT)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_row.add_child(name_lbl)

		if tier_counts.has(0):
			# Sample has no tier — show plain count.
			var qty_lbl := Label.new()
			qty_lbl.text = "x%d" % tier_counts[0]
			qty_lbl.add_theme_font_size_override("font_size", Global.fs(10))
			qty_lbl.add_theme_color_override("font_color",
				UITheme.COLOR_VALUE if tier_counts[0] > 0 else UITheme.COLOR_WARN)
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
				none_lbl.add_theme_color_override("font_color", UITheme.COLOR_WARN)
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
			UITheme.COLOR_VALUE if available > 0 else UITheme.COLOR_WARN)
		row.add_child(needs_lbl)

		# Description line
		if rt.get("short_desc", "") != "":
			var desc_lbl := Label.new()
			desc_lbl.text = rt.get("short_desc", "")
			desc_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			desc_lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM)
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_report_box.add_child(desc_lbl)


# ── Analysis ───────────────────────────────────────────────────────────────────

func _on_analyse(rt: Dictionary) -> void:
	var consumes: Array = rt.get("consumes", [])
	if _count_for_report(consumes) <= 0:
		var needs_names: Array = []
		for sid: String in consumes:
			needs_names.append(SAMPLE_NAMES.get(sid, sid))
		_show_status("Need: " + " or ".join(needs_names) + " in shuttle hold.", UITheme.COLOR_WARN)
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
	_show_status("%s generated and stored." % rt.get("name", "Report"), UITheme.COLOR_VALUE)
	_refresh_sample_stock()
	_rebuild_report_buttons()


# ── Conversion recipes ───────────────────────────────────────────────────────

## True while a timed conversion (e.g. cooking) is running — see
## "duration_fn" in the conversion_recipes doc comment. Recipes without a
## duration_fn still complete instantly (e.g. Biotech's seed extraction),
## so this only ever becomes true for recipes that opt into it.
var _cooking_active:   bool       = false
var _cooking_recipe:   Dictionary = {}
var _cooking_elapsed:  float      = 0.0
var _cooking_duration: float      = 0.0

## Returns [{name, qty}] describing a recipe's inputs. Prefers the explicit
## "materials" field (multi-item, qty > 1 — see the 3D Printer's recipes);
## falls back to synthesizing one from input_names/input_name (each
## implicitly qty 1) for Biotech/Cooking Station's existing single-unit
## recipes, so this is fully backward compatible.
func _recipe_materials(rec: Dictionary) -> Array:
	if rec.has("materials"):
		return rec["materials"]
	var names: Array = rec.get("input_names", [])
	if names.is_empty() and rec.get("input_name", "") != "":
		names = [rec["input_name"]]
	var out: Array = []
	for n: String in names:
		out.append({"name": n, "qty": 1})
	return out


func _tech_display_name(tech_id: String) -> String:
	for t: Dictionary in Global.tech_tree:
		if t.get("id", "") == tech_id:
			return t.get("name", tech_id)
	return tech_id


func _rebuild_conversion_buttons() -> void:
	if _conversion_box == null:
		return
	for c in _conversion_box.get_children():
		c.queue_free()

	for rec: Dictionary in conversion_recipes:
		var materials: Array = _recipe_materials(rec)
		var is_this_cooking: bool = _cooking_active and rec.get("id", "") == _cooking_recipe.get("id", "")
		var tech_required: String = rec.get("tech_required", "")
		var locked: bool = tech_required != "" and not Global.completed_research.has(tech_required)

		var have_enough := true
		for m: Dictionary in materials:
			if _player_item_count(m.get("name", "")) < int(m.get("qty", 1)):
				have_enough = false
				break

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_conversion_box.add_child(row)

		var btn := Button.new()
		btn.custom_minimum_size   = Vector2(200, 28)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", Global.fs(11))
		if locked:
			btn.text = "🔒 %s" % rec.get("name", "Manufacture")
			btn.disabled = true
		elif is_this_cooking:
			var remaining: float = maxf(_cooking_duration - _cooking_elapsed, 0.0)
			btn.text = "Manufacturing… %.0fs" % remaining
			btn.disabled = true
		else:
			btn.text = rec.get("name", "Convert")
			btn.disabled = not have_enough or _cooking_active
			btn.pressed.connect(func() -> void: _start_convert(rec))
		row.add_child(btn)

		if locked:
			var lock_lbl := Label.new()
			lock_lbl.text = "requires: %s" % _tech_display_name(tech_required)
			lock_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			lock_lbl.add_theme_color_override("font_color", UITheme.COLOR_WARN)
			row.add_child(lock_lbl)
		else:
			var parts: Array = []
			for m: Dictionary in materials:
				var mname: String = m.get("name", "")
				var need: int = int(m.get("qty", 1))
				parts.append("%s %d/%d" % [mname, _player_item_count(mname), need])
			var have_lbl := Label.new()
			have_lbl.text = "need: " + ", ".join(parts)
			have_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			have_lbl.add_theme_color_override("font_color",
				UITheme.COLOR_VALUE if have_enough else UITheme.COLOR_WARN)
			row.add_child(have_lbl)

		if rec.get("short_desc", "") != "":
			var desc_lbl := Label.new()
			desc_lbl.text = rec.get("short_desc", "")
			desc_lbl.add_theme_font_size_override("font_size", Global.fs(9))
			desc_lbl.add_theme_color_override("font_color", UITheme.COLOR_DIM)
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_conversion_box.add_child(desc_lbl)


## Checkbox picker + "Cook Mix" button for mix_config. No-op if mix_config
## is empty (other labs never build _mix_box, so this returns immediately).
func _rebuild_mix_section() -> void:
	if _mix_box == null or mix_config.is_empty():
		return
	for c in _mix_box.get_children():
		c.queue_free()

	var is_mixing: bool = _cooking_active and _cooking_recipe.get("id", "") == "cook_mix"
	if is_mixing:
		var remaining: float = maxf(_cooking_duration - _cooking_elapsed, 0.0)
		var lbl := Label.new()
		lbl.text = "Preparing mix… %.0fs" % remaining
		lbl.add_theme_font_size_override("font_size", Global.fs(11))
		lbl.add_theme_color_override("font_color", UITheme.COLOR_WARN)
		_mix_box.add_child(lbl)
		return

	var max_n: int = int(mix_config.get("max_ingredients", 3))
	var ids: Array = mix_config.get("ingredient_ids", [])

	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	_mix_box.add_child(chips)

	for id: String in ids:
		var iname: String = _ingredient_name(id)
		var have := _player_item_count(iname)
		if have <= 0 and not _mix_selected.has(id):
			continue   # nothing to offer and not already picked — skip clutter

		var toggle := CheckButton.new()
		toggle.text = "%s (x%d)" % [iname, have]
		toggle.button_pressed = _mix_selected.has(id)
		toggle.disabled = not _mix_selected.has(id) and (_mix_selected.size() >= max_n or have <= 0)
		toggle.add_theme_font_size_override("font_size", Global.fs(10))
		var _id := id
		toggle.toggled.connect(func(pressed: bool) -> void: _on_mix_toggle(_id, pressed))
		chips.add_child(toggle)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	_mix_box.add_child(footer)

	var distinct_n := _mix_selected.size()
	var cook_btn := Button.new()
	cook_btn.text = "Cook Mix (%d/%d)" % [distinct_n, max_n]
	cook_btn.custom_minimum_size = Vector2(160, 28)
	cook_btn.add_theme_font_size_override("font_size", Global.fs(11))
	cook_btn.disabled = distinct_n < 2 or _cooking_active
	cook_btn.pressed.connect(_start_mix_cook)
	footer.add_child(cook_btn)

	if distinct_n >= 2:
		var bonus_lbl := Label.new()
		bonus_lbl.text = "Variety bonus: +%d%% quality" % int(clampf(float(distinct_n - 1) * 8.0, 0.0, 16.0))
		bonus_lbl.add_theme_font_size_override("font_size", Global.fs(9))
		bonus_lbl.add_theme_color_override("font_color", UITheme.COLOR_VALUE)
		footer.add_child(bonus_lbl)


func _ingredient_name(id: String) -> String:
	var item_db: Variant = Global.get_item(id)
	return item_db.get("name", id.capitalize()) if item_db != null else id.capitalize()


func _on_mix_toggle(id: String, pressed: bool) -> void:
	var max_n: int = int(mix_config.get("max_ingredients", 3))
	if pressed:
		if not _mix_selected.has(id) and _mix_selected.size() < max_n:
			_mix_selected.append(id)
	else:
		_mix_selected.erase(id)
	_rebuild_mix_section()


## Builds an ad-hoc recipe from the current checkbox selection and hands it
## to the same timed-conversion machinery as conversion_recipes — mixing
## just needs a wider "input_names" list instead of one fixed input_name.
func _start_mix_cook() -> void:
	if _cooking_active or _mix_selected.size() < 2:
		return
	var ids: Array = _mix_selected.duplicate()
	var names: Array = []
	for id: String in ids:
		names.append(_ingredient_name(id))

	var output_fn: Callable   = mix_config.get("output_fn", Callable())
	var duration_fn: Callable = mix_config.get("duration_fn", Callable())
	var xp_per: int           = int(mix_config.get("xp_per_ingredient", 4))

	var rec := {
		"id":              "cook_mix",
		"name":            "Cook Mix",
		"input_names":     names,
		"output_item_fn":  func() -> Dictionary: return output_fn.call(ids) if output_fn.is_valid() else {},
		"output_quantity": 1,
		"output_to":       mix_config.get("output_to", "ship_storage"),
		"duration_fn":     func() -> float: return float(duration_fn.call(ids.size())) if duration_fn.is_valid() else 8.0,
		"skill":           mix_config.get("skill", "cooking"),
		"xp":              xp_per * ids.size(),
	}
	_mix_selected.clear()
	_start_convert(rec)


## Ticks any in-progress timed conversion. Runs on game time (Global.
## time_scale) like the rest of the game's skill-scaled timers (repairs,
## hydroponics production, plant growth) — time-warp speeds cooking up too.
## Keeps ticking even while this panel is hidden (Control visibility doesn't
## pause _process), so closing the station mid-cook doesn't lose progress.
func _process(delta: float) -> void:
	if not _cooking_active:
		return
	_cooking_elapsed += delta * Global.time_scale
	if _cooking_elapsed < _cooking_duration:
		# Refresh the countdown text — conversion_recipes buttons (e.g. Smelter/
		# Printer) and the Mix Ingredients section (Cooking Station) each show
		# their own timer, so both need refreshing every tick.
		_rebuild_conversion_buttons()
		_rebuild_mix_section()
		return

	var rec := _cooking_recipe
	_cooking_active   = false
	_cooking_recipe   = {}
	_cooking_elapsed  = 0.0
	_cooking_duration = 0.0
	_set_player_movement_locked(false)
	_finish_convert(rec)


## Entry point for a conversion button press. Recipes with a "duration_fn"
## start a timed process instead of completing immediately.
func _start_convert(rec: Dictionary) -> void:
	if _cooking_active:
		return
	var duration_fn: Callable = rec.get("duration_fn", Callable())
	if not duration_fn.is_valid():
		_finish_convert(rec)
		return

	_cooking_active   = true
	_cooking_recipe   = rec
	_cooking_elapsed  = 0.0
	_cooking_duration = maxf(float(duration_fn.call()), 0.1)
	_set_player_movement_locked(true)
	var prep_label: String = rec.get("input_name", "")
	if prep_label == "" and rec.has("materials"):
		var parts: Array = []
		for m: Dictionary in (rec["materials"] as Array):
			parts.append("%s x%d" % [m.get("name", ""), int(m.get("qty", 1))])
		prep_label = ", ".join(parts)
	elif prep_label == "":
		prep_label = ", ".join(rec.get("input_names", ["food"]))
	_show_status("Preparing %s…" % prep_label, UITheme.COLOR_WARN)
	_rebuild_conversion_buttons()
	_rebuild_mix_section()


func _get_player_node() -> Node:
	var players := get_tree().get_nodes_in_group("Player")
	return players[0] if not players.is_empty() else null


func _player_inventory() -> InventoryComponent:
	var player := _get_player_node()
	return player.get("inventory") if player != null else null


## Locks/unlocks player movement for the duration of a timed conversion
## (Cooking Station) — see player.gd's set_movement_locked().
func _set_player_movement_locked(locked: bool) -> void:
	var player := _get_player_node()
	if player != null and player.has_method("set_movement_locked"):
		player.call("set_movement_locked", locked)


## Counts item_name across the player's carried inventory AND the ship's
## shared storage — exact-name stacks plus any stack whose "smelts_as" field
## aliases to item_name (e.g. a themed deposit like "Meteoric Iron Ore" that
## has no bespoke item of its own and borrowed "Iron Ore"'s icon/economy —
## see Global.mined_ore_item()). A fixed station like the Smelter or 3D
## Printer can draw bulk ore straight from ship storage instead of requiring
## it all to be personally carried.
func _player_item_count(item_name: String) -> int:
	var total := 0
	var inv := _player_inventory()
	if inv != null:
		for item: Dictionary in inv.get_items():
			if item.get("name", "") == item_name or item.get("smelts_as", "") == item_name:
				total += int(item.get("quantity", 0))
	for item: Dictionary in Global.ship_storage:
		if item.get("name", "") == item_name or item.get("smelts_as", "") == item_name:
			total += int(item.get("quantity", 0))
	return total


## Removes one unit of material_name — checked in order: an exact-name stack
## in the player's carried inventory, an aliased ("smelts_as") stack there,
## an exact-name stack in Global.ship_storage, then an aliased stack there.
## Returns {"name":.., "weight":.., "source": "player"|"ship_storage"}
## describing what was actually removed (which may differ from
## material_name and may not be the player's own inventory), or {} if
## nothing matched anywhere. Pair with _restore_material() to roll back.
func _remove_one_matching(material_name: String) -> Dictionary:
	var inv := _player_inventory()
	if inv != null:
		for item: Dictionary in inv.get_items():
			if item.get("name", "") == material_name:
				if inv.remove_item(material_name, 1):
					return {"name": material_name, "weight": float(item.get("weight", 1)), "source": "player"}
				return {}
		for item: Dictionary in inv.get_items():
			if item.get("smelts_as", "") == material_name:
				var actual: String = item.get("name", "")
				if inv.remove_item(actual, 1):
					return {"name": actual, "weight": float(item.get("weight", 1)), "source": "player"}
				return {}

	for i in range(Global.ship_storage.size()):
		if Global.ship_storage[i].get("name", "") == material_name:
			return _take_from_ship_storage(i, material_name)
	for i in range(Global.ship_storage.size()):
		if Global.ship_storage[i].get("smelts_as", "") == material_name:
			return _take_from_ship_storage(i, Global.ship_storage[i].get("name", ""))
	return {}


## Decrements (or removes) Global.ship_storage[i] by one unit and returns
## the {"name","weight","source"} dict _remove_one_matching() promises.
func _take_from_ship_storage(i: int, actual_name: String) -> Dictionary:
	var w: float = float(Global.ship_storage[i].get("weight", 1))
	var qty: int = int(Global.ship_storage[i].get("quantity", 1))
	if qty <= 1:
		Global.ship_storage.remove_at(i)
	else:
		Global.ship_storage[i]["quantity"] = qty - 1
	return {"name": actual_name, "weight": w, "source": "ship_storage"}


## Restores one unit of a material previously taken by _remove_one_matching()
## — to the player's carried inventory or back into ship storage, whichever
## it actually came from.
func _restore_material(done: Dictionary) -> void:
	var item := {"name": done.get("name", ""), "category": "RESOURCES", "quantity": 1,
		"weight": done.get("weight", 1.0)}
	if done.get("source", "player") == "ship_storage":
		_add_to_ship_storage_stack(item)
	else:
		var inv := _player_inventory()
		if inv != null:
			inv.add_item(item)


## Consumes the input(s) and produces the output — called immediately for
## recipes without a duration_fn, or after the wait for ones that have it.
## Supports both a single "input_name" (conversion_recipes, unchanged) and a
## multi-item "input_names" array (mix_config recipes — see _start_mix_cook).
func _finish_convert(rec: Dictionary) -> void:
	var inv := _player_inventory()
	if inv == null:
		return

	var input_names: Array = rec.get("input_names", [])
	if input_names.is_empty() and rec.get("input_name", "") != "":
		input_names = [rec["input_name"]]

	# Each entry is what _remove_one_matching() actually took — usually the
	# requested material, but may be an aliased stand-in (see its doc comment)
	# — so a failed later step or a rollback restores the exact item removed.
	var consumed: Array = []
	for iname: String in input_names:
		var removed: Dictionary = _remove_one_matching(iname)
		if removed.is_empty():
			for done: Dictionary in consumed:
				_restore_material(done)
			_show_status("Need 1 %s." % iname, UITheme.COLOR_WARN)
			return
		consumed.append(removed)

	# "output_item_fn" (Callable, returns Dictionary) recomputes the result
	# fresh at conversion time — needed when it depends on something that
	# can change between panel opens, like the player's current skill level
	# (a static "output_item" dict would go stale). Falls back to the
	# static dict when no function is given.
	var output_fn: Callable = rec.get("output_item_fn", Callable())
	var output_item: Dictionary = (output_fn.call() as Dictionary).duplicate() if output_fn.is_valid() \
		else (rec.get("output_item", {}) as Dictionary).duplicate()
	if output_item.is_empty():
		for done: Dictionary in consumed:
			_restore_material(done)
		return
	output_item["quantity"] = int(rec.get("output_quantity", 1))

	# Most conversions (e.g. seeds) go straight to the player's own
	# inventory so the result is immediately usable. Some (e.g. cooked
	# rations) belong in the ship's shared stock instead.
	var to_ship_storage: bool = rec.get("output_to", "player") == "ship_storage"
	var placed: bool = _add_to_ship_storage_stack(output_item) if to_ship_storage \
		else inv.add_item(output_item)

	if not placed:
		# Roll back the consumed input(s) — the result didn't fit.
		for done: Dictionary in consumed:
			_restore_material(done)
		_show_status("Not enough carry capacity for the result.", UITheme.COLOR_WARN)
		return

	if rec.has("xp_map"):
		for skill_key: String in (rec["xp_map"] as Dictionary):
			_award_xp(skill_key, int(rec["xp_map"][skill_key]))
	else:
		_award_xp(rec.get("skill", "biology"), int(rec.get("xp", 4)))
	_show_status("%s converted into %s." % [", ".join(input_names), output_item.get("name", "seeds")], UITheme.COLOR_VALUE)
	_refresh_sample_stock()
	_rebuild_conversion_buttons()
	_rebuild_mix_section()


## Merges into a matching Global.ship_storage stack by name, or appends a
## new one — same convention as ship_storage_panel.gd's take/put logic.
func _add_to_ship_storage_stack(item: Dictionary) -> bool:
	var qty: int = int(item.get("quantity", 1))
	var iname: String = item.get("name", "")
	for entry: Dictionary in Global.ship_storage:
		if entry.get("name", "") == iname:
			entry["quantity"] = int(entry.get("quantity", 0)) + qty
			return true
	Global.ship_storage.append(item.duplicate())
	return true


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
		"cooking":     sk.add_xp(SkillComponent.COOKING,     amount)


func _show_status(text: String, color: Color = UITheme.COLOR_VALUE) -> void:
	if _status_lbl == null:
		return
	_status_lbl.text = text
	_status_lbl.add_theme_color_override("font_color", color)


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	return sep


## Adds a ScrollContainer to `parent` and returns the inner VBoxContainer to
## build a body section into — used for every variable-length body (analysis
## / conversion / a tab page) so a long list (e.g. the 3D Printer's recipes)
## scrolls instead of pushing the panel past the screen. See _build_ui(),
## which caps the panel's own height to a fixed band of the viewport.
func _scroll_body(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical     = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal   = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode  = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)
	return body


## A blank TabContainer page — pair with _scroll_body(page) to fill it.
func _make_scroll_tab(tab_name: String) -> Control:
	var page := VBoxContainer.new()
	page.name = tab_name
	return page
