class_name GameOver
extends Control

## Full-screen game over report shown when the Commander's health reaches zero.
## Reads mission statistics from Global and presents a mission summary.

const COLOR_RED    := Color(0.85, 0.18, 0.18, 1.0)
const COLOR_CYAN   := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_DIM    := Color(0.30, 0.35, 0.40, 1.0)
const COLOR_VALUE  := Color(0.20, 1.00, 0.40, 1.0)
const COLOR_LIGHT  := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_WARN   := Color(1.00, 0.70, 0.20, 1.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	# ── Dark background ────────────────────────────────────────────────────────
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.04, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 520)
	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.05, 0.05, 0.08, 0.98)
	sty.border_color = Color(0.85, 0.18, 0.18, 0.45)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", sty)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	card.add_child(vbox)

	# ── Header ─────────────────────────────────────────────────────────────────
	var hdr_box := VBoxContainer.new()
	hdr_box.add_theme_constant_override("separation", 6)
	vbox.add_child(hdr_box)

	var title := Label.new()
	title.text = "MISSION TERMINATED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(22))
	title.add_theme_color_override("font_color", COLOR_RED)
	hdr_box.add_child(title)

	var cause_lbl := Label.new()
	cause_lbl.text = Global.cause_of_death if not Global.cause_of_death.is_empty() \
		else "Unknown cause"
	cause_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cause_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	cause_lbl.add_theme_color_override("font_color", COLOR_WARN)
	hdr_box.add_child(cause_lbl)

	# ── Separator ──────────────────────────────────────────────────────────────
	var sep1 := ColorRect.new()
	sep1.color = Color(0.85, 0.18, 0.18, 0.25)
	sep1.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep1)

	# ── Mission report ─────────────────────────────────────────────────────────
	var report_hdr := Label.new()
	report_hdr.text = "MISSION REPORT"
	report_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	report_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	report_hdr.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(report_hdr)

	var stats_box := VBoxContainer.new()
	stats_box.add_theme_constant_override("separation", 10)
	vbox.add_child(stats_box)

	var days   := int(Global.play_time_seconds / 600.0)
	var hours  := int(fmod(Global.play_time_seconds, 600.0) / 25.0)  # 25s per game hour
	var time_str := "%d day%s, %d hour%s" % [
		days,  "s" if days  != 1 else "",
		hours, "s" if hours != 1 else "",
	]

	var rows: Array = [
		["Star Systems Visited",  str(Global.systems_visited),   COLOR_CYAN],
		["Planets Surveyed",      str(Global.planets_visited),   COLOR_CYAN],
		["Resources Harvested",   str(Global.resources_harvested) + " units", COLOR_VALUE],
		["Time Survived",         time_str,                      COLOR_VALUE],
	]

	for row_data in rows:
		stats_box.add_child(_make_stat_row(row_data[0], row_data[1], row_data[2]))

	# ── Separator ──────────────────────────────────────────────────────────────
	var sep2 := ColorRect.new()
	sep2.color = Color(0.30, 0.35, 0.40, 0.30)
	sep2.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep2)

	# ── Epitaph ────────────────────────────────────────────────────────────────
	var epitaph := Label.new()
	epitaph.text = _pick_epitaph()
	epitaph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	epitaph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	epitaph.custom_minimum_size = Vector2(380, 0)
	epitaph.add_theme_font_size_override("font_size", Global.fs(9))
	epitaph.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(epitaph)

	# ── Buttons ────────────────────────────────────────────────────────────────
	var btn_box := HBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 12)
	btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_box)

	var new_btn := Button.new()
	new_btn.text = "NEW MISSION"
	new_btn.custom_minimum_size = Vector2(160, 36)
	new_btn.add_theme_font_size_override("font_size", Global.fs(11))
	new_btn.add_theme_color_override("font_color", COLOR_CYAN)
	new_btn.pressed.connect(_on_new_mission)
	btn_box.add_child(new_btn)

	var quit_btn := Button.new()
	quit_btn.text = "QUIT"
	quit_btn.custom_minimum_size = Vector2(100, 36)
	quit_btn.add_theme_font_size_override("font_size", Global.fs(11))
	quit_btn.add_theme_color_override("font_color", COLOR_DIM)
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	btn_box.add_child(quit_btn)


func _make_stat_row(label: String, value: String, value_color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var lbl := Label.new()
	lbl.text = label
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", Global.fs(10))
	lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	row.add_child(lbl)

	var val := Label.new()
	val.text = value
	val.add_theme_font_size_override("font_size", Global.fs(10))
	val.add_theme_color_override("font_color", value_color)
	row.add_child(val)

	return row


func _pick_epitaph() -> String:
	var days := int(Global.play_time_seconds / 600.0)
	match Global.cause_of_death:
		"Asphyxiation":
			return "\"The suit ran dry.  Everything that followed was inevitable.\""
		"Starvation":
			return "\"Food was not a luxury they could afford.  In the end, it cost everything.\""
		"Critical fatigue":
			return "\"The body keeps a ledger.  Eventually, it collects.\""
	if days == 0:
		return "\"The universe does not mourn the brief.\"  — Ship's log, final entry"
	elif Global.planets_visited == 0:
		return "\"They never found ground.  The silence was answer enough.\""
	elif Global.systems_visited >= 5:
		return "\"They went further than any crew before them.  That distinction offers little comfort.\""
	return "\"The mission continues.  Someone else will carry the data forward.\""


func _on_new_mission() -> void:
	Global.reset_session_stats()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
