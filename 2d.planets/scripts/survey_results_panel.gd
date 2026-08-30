class_name SurveyResultsPanel
extends Control

signal close_requested

# ── Section colors ─────────────────────────────────────────────────────────────
const COLOR_ATMO  := Color(0.92, 0.96, 0.92)   # white  — atmosphere / environment
const COLOR_GEO   := Color(1.00, 0.88, 0.15)   # yellow — geological minerals
const COLOR_FLORA := Color(0.30, 0.90, 0.40)   # green  — flora
const COLOR_FAUNA := Color(0.40, 0.72, 1.00)   # blue   — fauna
const COLOR_MICRO := Color(0.18, 0.55, 0.26)   # dark green — bacteria / virus
const COLOR_DIM   := Color(0.28, 0.40, 0.28)   # dim    — empty / notes

# ── Geological level colors ────────────────────────────────────────────────────
const LEVEL_COLORS: Array[Color] = [
	Color(0.30, 0.90, 0.45),   # L1 — green  (portable miner)
	Color(0.90, 0.80, 0.20),   # L2 — yellow (mid-depth)
	Color(0.90, 0.35, 0.20),   # L3 — red    (deep crust)
]
const LEVEL_LABELS: Array[String] = ["SURFACE  [L1]", "MID-DEPTH  [L2]", "DEEP CRUST  [L3]"]
const LEVEL_NOTES:  Array[String] = ["Portable Miner", "Full Miner req.", "Full Miner req."]

var _content_box: VBoxContainer


func _ready() -> void:
	_build_ui()


## Call each time before showing the panel.
func populate(resources: Array, planet_type_name: String, scan_range: float = 0.0, stats: Dictionary = {}) -> void:
	for child in _content_box.get_children():
		child.queue_free()

	# ── Print header ──────────────────────────────────────────────────────────
	_add_print_header(planet_type_name, scan_range, resources.size())

	# ── Atmosphere / Environment (white) ──────────────────────────────────────
	_content_box.add_child(_make_section("ATMOSPHERE / ENVIRONMENT", COLOR_ATMO,
		_derive_atmo_entries(stats), "No atmospheric data"))

	_content_box.add_child(_dash_sep())

	# ── Geological minerals (yellow) ──────────────────────────────────────────
	_content_box.add_child(_make_geo_section(resources))

	_content_box.add_child(_dash_sep())

	# ── Flora (green) ─────────────────────────────────────────────────────────
	_content_box.add_child(_make_section("FLORA", COLOR_FLORA,
		_derive_flora_entries(stats), "No vegetation detected"))

	_content_box.add_child(_dash_sep())

	# ── Fauna (blue) ──────────────────────────────────────────────────────────
	_content_box.add_child(_make_section("FAUNA", COLOR_FAUNA,
		_derive_fauna_entries(stats), "No fauna signatures"))

	_content_box.add_child(_dash_sep())

	# ── Microbial — bacteria / virus (dark green) ─────────────────────────────
	_content_box.add_child(_make_section("MICROBIAL SCAN", COLOR_MICRO,
		_derive_microbial_entries(stats), "No microbial activity detected"))

	# ── Update title label ────────────────────────────────────────────────────
	var title := get_node_or_null("__title") as Label
	if title != null:
		title.text = "TERRAIN SURVEY  -  %s" % planet_type_name


# ── Print-style doc header ────────────────────────────────────────────────────

func _add_print_header(planet_type_name: String, scan_range: float, resource_count: int) -> void:
	var top := Label.new()
	top.text = "+---- GEOLOGICAL SCAN REPORT ------------+"
	top.add_theme_font_size_override("font_size", Global.fs(8))
	top.add_theme_color_override("font_color", COLOR_GEO)
	_content_box.add_child(top)

	var type_lbl := Label.new()
	type_lbl.text = "|  Planet class : %-28s|" % planet_type_name
	type_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	type_lbl.add_theme_color_override("font_color", COLOR_GEO.lightened(0.05))
	_content_box.add_child(type_lbl)

	if scan_range > 0.0:
		var info := Label.new()
		info.text = "|  Scan range   : %.0f m  /  %d resource(s)    |" % [scan_range, resource_count]
		info.add_theme_font_size_override("font_size", Global.fs(8))
		info.add_theme_color_override("font_color", COLOR_GEO.darkened(0.15))
		_content_box.add_child(info)

	var bot := Label.new()
	bot.text = "+------------------------------------------+"
	bot.add_theme_font_size_override("font_size", Global.fs(8))
	bot.add_theme_color_override("font_color", COLOR_GEO)
	_content_box.add_child(bot)


# ── Dash separator ────────────────────────────────────────────────────────────

func _dash_sep() -> Label:
	var sep := Label.new()
	sep.text = "- - - - - - - - - - - - - - - - - - - - -"
	sep.add_theme_font_size_override("font_size", Global.fs(7))
	sep.add_theme_color_override("font_color", Color(0.20, 0.32, 0.20))
	return sep


# ── Generic colored section ───────────────────────────────────────────────────

func _make_section(title: String, color: Color, entries: Array, empty_text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)

	# Section header row
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 5)
	var badge := ColorRect.new()
	badge.custom_minimum_size = Vector2(3, 12)
	badge.color = color
	hrow.add_child(badge)
	var hdr := Label.new()
	hdr.text = "> %s" % title
	hdr.add_theme_font_size_override("font_size", Global.fs(9))
	hdr.add_theme_color_override("font_color", color)
	hrow.add_child(hdr)
	box.add_child(hrow)

	if entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "   -- %s --" % empty_text
		empty_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		empty_lbl.add_theme_color_override("font_color", COLOR_DIM)
		box.add_child(empty_lbl)
	else:
		for entry_str: String in entries:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var dot := Label.new()
			dot.text = "  *"
			dot.add_theme_font_size_override("font_size", Global.fs(7))
			dot.add_theme_color_override("font_color", color.darkened(0.25))
			row.add_child(dot)
			var lbl := Label.new()
			lbl.text = entry_str
			lbl.add_theme_font_size_override("font_size", Global.fs(8))
			lbl.add_theme_color_override("font_color", color.lightened(0.08))
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl)
			box.add_child(row)

	return box


# ── Geological section (multi-level) ──────────────────────────────────────────

func _make_geo_section(resources: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)

	# Header
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 5)
	var badge := ColorRect.new()
	badge.custom_minimum_size = Vector2(3, 12)
	badge.color = COLOR_GEO
	hrow.add_child(badge)
	var hdr := Label.new()
	hdr.text = "> GEOLOGICAL MINERALS"
	hdr.add_theme_font_size_override("font_size", Global.fs(9))
	hdr.add_theme_color_override("font_color", COLOR_GEO)
	hrow.add_child(hdr)
	box.add_child(hrow)

	# Group by level
	var by_level: Dictionary = {1: [], 2: [], 3: []}
	for entry: Variant in resources:
		var lv: int = int(entry.get("level", 1))
		if by_level.has(lv):
			(by_level[lv] as Array).append(entry.get("name", "?"))

	for level in [1, 2, 3]:
		var names: Array = by_level[level]
		var col: Color   = LEVEL_COLORS[level - 1]

		var sub := Label.new()
		sub.text = "   %s" % LEVEL_LABELS[level - 1]
		sub.add_theme_font_size_override("font_size", Global.fs(8))
		sub.add_theme_color_override("font_color", col)
		box.add_child(sub)

		if names.is_empty():
			var e := Label.new()
			e.text = "      -- none detected --"
			e.add_theme_font_size_override("font_size", Global.fs(7))
			e.add_theme_color_override("font_color", COLOR_DIM)
			box.add_child(e)
		else:
			for name_str: String in names:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 4)
				var dot := Label.new()
				dot.text = "     *"
				dot.add_theme_font_size_override("font_size", Global.fs(7))
				dot.add_theme_color_override("font_color", col.darkened(0.15))
				row.add_child(dot)
				var res_lbl := Label.new()
				res_lbl.text = name_str
				res_lbl.add_theme_font_size_override("font_size", Global.fs(8))
				res_lbl.add_theme_color_override("font_color", COLOR_GEO.lightened(0.05))
				res_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(res_lbl)
				var tag := Label.new()
				tag.text = "L%d" % level
				tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				tag.add_theme_font_size_override("font_size", Global.fs(7))
				tag.add_theme_color_override("font_color", col.darkened(0.20))
				row.add_child(tag)
				box.add_child(row)

	return box


# ── Data derivation ───────────────────────────────────────────────────────────

func _make_rng(salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%s" % [Global.system_seed, Global.current_planet_index, salt])
	return rng


func _derive_atmo_entries(stats: Dictionary) -> Array:
	var entries: Array = []
	var atmo: String = stats.get("atmosphere", "")
	if not atmo.is_empty() and atmo != "None":
		entries.append("Atmosphere  : %s" % atmo)
	else:
		entries.append("Atmosphere  : None")
	var temp: String = stats.get("temperature", "")
	if not temp.is_empty():
		entries.append("Temperature : %s" % temp)
	entries.append("Pressure    : %s" % _derive_pressure(stats))
	var water: int = stats.get("water_coverage", -1)
	if water >= 0:
		entries.append("Water cover : %d%%" % water)
	var hazard: String = stats.get("hazard_level", "")
	if not hazard.is_empty():
		entries.append("Hazard level: %s" % hazard)
	var gravity: float = stats.get("gravity", -1.0)
	if gravity >= 0.0:
		entries.append("Gravity     : %.2f g" % gravity)
	return entries


func _derive_pressure(stats: Dictionary) -> String:
	match stats.get("planet_type_name", ""):
		"GAS GIANT":    return "CRUSHING   (>500 bar)"
		"VOLCANIC":     return "VERY HIGH  (~80 bar)"
		"TERRESTRIAL":  return "NOMINAL    (~1.0 bar)"
		"OCEANIC":      return "NOMINAL    (~1.0 bar)"
		"DESERT":       return "LOW        (~0.5 bar)"
		"ARID":         return "THIN       (~0.3 bar)"
		"FROZEN":       return "THIN       (~0.2 bar)"
		"MOON", "DWARF PLANET": return "TRACE      (~0.0 bar)"
	return "UNKNOWN"


func _derive_flora_entries(stats: Dictionary) -> Array:
	var life: bool     = stats.get("life_detected", false)
	var fertility: int = int(stats.get("fertility", 0))
	var pool: Array    = []

	match stats.get("planet_type_name", ""):
		"TERRESTRIAL":
			pool = ["Broad-leaf forest growth", "Ground cover (ferns/moss)", "Tall grass species", "Root network systems", "Flowering undergrowth", "Canopy vegetation"]
		"OCEANIC":
			pool = ["Kelp forest (dense)", "Sea grass beds", "Algae colonies", "Micro-algae bloom", "Coastal marsh plants", "Benthic plant mat"]
		"DESERT":
			if fertility >= 15:
				pool = ["Succulent growth (sparse)", "Drought-resistant shrubs", "Deep-root networks", "Lichen patches"]
			elif fertility >= 5:
				pool = ["Trace lichen (extreme sparse)", "Micro-flora (dormant)"]
		"ARID":
			if fertility >= 8:
				pool = ["Mineral-stained lichen", "Extremophile micro-growth"]
		"FROZEN":
			if life:
				pool = ["Cryo-resistant lichen", "Sub-ice micro-flora", "Frost-adapted moss (trace)"]
		_:
			if fertility >= 20 and life:
				pool = ["Unclassified vegetation", "Surface organic growth"]

	if pool.is_empty():
		return []

	var rng   := _make_rng("flora")
	var count := clampi(rng.randi_range(2, 4), 0, pool.size())
	if fertility < 30:
		count = mini(count, 2)
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi() % (i + 1)
		var tmp: Variant = pool[i]; pool[i] = pool[j]; pool[j] = tmp
	return pool.slice(0, count)


func _derive_fauna_entries(stats: Dictionary) -> Array:
	if not stats.get("life_detected", false):
		return []

	var pool: Array = []
	match stats.get("planet_type_name", ""):
		"TERRESTRIAL":
			pool = ["Aerial organisms (large)", "Ground-dwelling fauna", "Subterranean species", "Aquatic life forms", "Ground predators", "Arboreal creatures"]
		"OCEANIC":
			pool = ["Marine megafauna", "Surface-dwelling creatures", "Deep-water species", "Bioluminescent organisms", "Pelagic filter-feeders"]
		"DESERT":
			pool = ["Desert-adapted fauna", "Burrowing organisms", "Nocturnal ground fauna", "Heat-resistant invertebrates"]
		"FROZEN":
			pool = ["Cold-adapted fauna", "Sub-ice dwellers", "Cryogenic dormancy organisms"]
		"ARID":
			pool = ["Extremophile fauna (trace)", "Lithic-dwelling invertebrates"]
		_:
			pool = ["Unclassified life signatures"]

	var rng   := _make_rng("fauna")
	var count := clampi(rng.randi_range(2, 3), 0, pool.size())
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi() % (i + 1)
		var tmp: Variant = pool[i]; pool[i] = pool[j]; pool[j] = tmp
	return pool.slice(0, count)


func _derive_microbial_entries(stats: Dictionary) -> Array:
	var life: bool     = stats.get("life_detected", false)
	var fertility: int = int(stats.get("fertility", 0))
	if not life and fertility < 10:
		return []

	var pool: Array = []
	match stats.get("planet_type_name", ""):
		"TERRESTRIAL":
			pool = ["Aerobic bacterial colonies", "Soil microbiome (active)", "Spore-bearing organisms", "Viral markers: LOW risk", "Fungal network detected"]
		"OCEANIC":
			pool = ["Marine bacterial mats", "Aquatic microbiome (dense)", "Viral signatures: MODERATE", "Chemosynthetic bacteria", "Protist colonies"]
		"DESERT":
			pool = ["Halophile bacteria", "Crypto-spores detected", "Viral markers: TRACE", "Endolithic microbes"]
		"FROZEN":
			pool = ["Permafrost microbiome", "Cryophilic bacteria", "Viral markers: DORMANT", "Psychrophile colonies"]
		"ARID":
			pool = ["Lithotropic bacteria (trace)", "Endolithic microbes", "Spore-forming bacteria"]
		"VOLCANIC":
			pool = ["Thermophile bacteria", "Chemolithotroph colonies", "Acidophile strains", "Hyperthermophile archaea"]
		_:
			if life:
				pool = ["Unclassified microbial signatures", "Unknown biological markers"]

	if pool.is_empty():
		return []

	var rng   := _make_rng("micro")
	var count := clampi(rng.randi_range(2, 3), 0, pool.size())
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi() % (i + 1)
		var tmp: Variant = pool[i]; pool[i] = pool[j]; pool[j] = tmp
	return pool.slice(0, count)


# ── UI construction ───────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Dim backdrop shared with every other overlay — see UITheme. This panel
	# keeps its own deliberate green "terminal printout" card style below
	# rather than the standard dark-cyan chrome.
	add_child(UITheme.make_backdrop())

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# Terminal-style panel
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(430, 500)
	var style := StyleBoxFlat.new()
	style.bg_color                   = Color(0.03, 0.06, 0.03)
	style.border_color               = Color(0.28, 0.52, 0.28)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(0.0)
	style.content_margin_left   = 12.0
	style.content_margin_right  = 12.0
	style.content_margin_top    = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	panel.add_child(outer)

	# Title
	var title := Label.new()
	title.name                 = "__title"
	title.text                 = "TERRAIN SURVEY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(12))
	title.add_theme_color_override("font_color", COLOR_GEO)
	outer.add_child(title)

	# Top double-rule
	var rule_top := Label.new()
	rule_top.text = "=========================================="
	rule_top.add_theme_font_size_override("font_size", Global.fs(8))
	rule_top.add_theme_color_override("font_color", Color(0.28, 0.48, 0.28))
	outer.add_child(rule_top)

	# Scrollable content area
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size    = Vector2(0, 370)
	scroll.size_flags_vertical    = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 7)
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content_box)

	# Bottom double-rule
	var rule_bot := Label.new()
	rule_bot.text = "=========================================="
	rule_bot.add_theme_font_size_override("font_size", Global.fs(8))
	rule_bot.add_theme_color_override("font_color", Color(0.28, 0.48, 0.28))
	outer.add_child(rule_bot)

	# Close button styled as terminal command
	var close_btn := Button.new()
	close_btn.text                  = "[ CLOSE ]"
	close_btn.custom_minimum_size   = Vector2(100, 28)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	var btn_n := StyleBoxFlat.new()
	btn_n.bg_color = Color(0.06, 0.13, 0.06)
	btn_n.border_color = Color(0.28, 0.52, 0.28)
	btn_n.set_border_width_all(1)
	var btn_h := StyleBoxFlat.new()
	btn_h.bg_color = Color(0.10, 0.22, 0.10)
	btn_h.border_color = Color(0.50, 0.85, 0.50)
	btn_h.set_border_width_all(1)
	close_btn.add_theme_stylebox_override("normal",   btn_n)
	close_btn.add_theme_stylebox_override("hover",    btn_h)
	close_btn.add_theme_stylebox_override("pressed",  btn_h)
	close_btn.add_theme_color_override("font_color",       COLOR_GEO)
	close_btn.add_theme_color_override("font_hover_color", COLOR_GEO.lightened(0.2))
	outer.add_child(close_btn)
