class_name SleepPanel
extends Control

## Full-screen sleep overlay.  Fills over SLEEP_DURATION seconds, calling
## vitals.sleep() each frame so daily_stamina rises progressively.
## Cannot be closed mid-sleep — E is consumed but does nothing.
## Emits sleep_finished when done and auto-hides.

signal sleep_finished

var SLEEP_DURATION: float = 8.0   # real-time seconds; loaded from balance.json
const COLOR_CYAN     := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_DIM      := Color(0.30, 0.35, 0.40, 1.0)
const COLOR_STAMINA  := Color(0.20, 0.90, 0.55, 1.0)
const COLOR_HP       := Color(0.85, 0.20, 0.20, 1.0)
const COLOR_WARN     := Color(1.00, 0.70, 0.20, 1.0)

var _vitals:         VitalsComponent = null
var _hp_to_restore:  float = 10.0   # total HP gained over the full sleep
var _bed_label:      String = "Standard Bed"
var _elapsed:  float = 0.0
var _done:     bool  = false
var _zzz_time: float = 0.0

var _progress_bar:    ProgressBar = null
var _stamina_bar:     ProgressBar = null
var _hp_bar:          ProgressBar = null
var _stamina_lbl:     Label       = null
var _hp_lbl:          Label       = null
var _zzz_lbl:         Label       = null
var _status_lbl:      Label       = null


func start(vitals: VitalsComponent, hp_to_restore: float = 10.0, bed_label: String = "Standard Bed") -> void:
	_vitals        = vitals
	_hp_to_restore = hp_to_restore
	_bed_label     = bed_label
	_elapsed = 0.0
	_done    = false
	_build_ui()
	set_process(true)
	visible = true


func _ready() -> void:
	SLEEP_DURATION = Global.bget("sleep", "duration", SLEEP_DURATION)
	set_process(false)
	visible = false


func _process(delta: float) -> void:
	if _done or _vitals == null:
		return

	_elapsed  = minf(_elapsed + delta, SLEEP_DURATION)
	_zzz_time += delta

	# Restore stamina and health progressively over the sleep duration
	_vitals.sleep(delta / SLEEP_DURATION * 8.0)
	_vitals.heal(_hp_to_restore * delta / SLEEP_DURATION)

	_update_ui()

	if _elapsed >= SLEEP_DURATION:
		_finish()


func _update_ui() -> void:
	var progress := _elapsed / SLEEP_DURATION
	if _progress_bar != null:
		_progress_bar.value = progress * 100.0

	if _vitals != null:
		var ds := _vitals.daily_stamina
		if _stamina_bar != null:
			_stamina_bar.value = ds
		if _stamina_lbl != null:
			_stamina_lbl.text  = "Daily Stamina  %.0f / 100" % ds

		var hp := _vitals.health
		if _hp_bar != null:
			_hp_bar.value = hp
		if _hp_lbl != null:
			_hp_lbl.text = "Health  %.0f / 100  (+%.0f HP)" % [hp, _hp_to_restore]

	# Animate ZZZ: cycles through z → zZ → zZZ → ZZZ every 0.6 s
	if _zzz_lbl != null:
		var phase := int(_zzz_time / 0.6) % 4
		_zzz_lbl.text = ["z", "zZ", "zZZ", "ZZZ"][phase]


func _finish() -> void:
	_done = true
	set_process(false)
	if _status_lbl != null:
		_status_lbl.text = "Rested."
		_status_lbl.add_theme_color_override("font_color", COLOR_STAMINA)
	if _zzz_lbl != null:
		_zzz_lbl.text = "★"
	# Short pause then hide
	await get_tree().create_timer(1.2).timeout
	sleep_finished.emit()
	visible = false


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	# Clear any previous build
	for child in get_children():
		child.queue_free()
	_progress_bar = null
	_stamina_bar  = null
	_hp_bar       = null
	_stamina_lbl  = null
	_hp_lbl       = null
	_zzz_lbl      = null
	_status_lbl   = null

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # block all input during sleep

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.02, 0.05, 0.88)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 260)
	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.04, 0.06, 0.10, 0.97)
	sty.border_color = Color(0.15, 0.40, 0.60, 0.50)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(6)
	card.add_theme_stylebox_override("panel", sty)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	# ── ZZZ label ─────────────────────────────────────────────────────────────
	_zzz_lbl = Label.new()
	_zzz_lbl.text = "z"
	_zzz_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zzz_lbl.add_theme_font_size_override("font_size", Global.fs(28))
	_zzz_lbl.add_theme_color_override("font_color", Color(0.45, 0.65, 0.85, 0.80))
	vbox.add_child(_zzz_lbl)

	# ── Title ─────────────────────────────────────────────────────────────────
	var title := Label.new()
	title.text = "SLEEPING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(13))
	title.add_theme_color_override("font_color", COLOR_CYAN)
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = _bed_label
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", Global.fs(8))
	subtitle.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(subtitle)

	# ── Sleep progress ────────────────────────────────────────────────────────
	var sleep_lbl := Label.new()
	sleep_lbl.text = "Sleep duration  (8 hours)"
	sleep_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sleep_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	sleep_lbl.add_theme_color_override("font_color", COLOR_DIM)
	vbox.add_child(sleep_lbl)

	_progress_bar = _make_bar(Color(0.25, 0.50, 0.80, 0.80))
	vbox.add_child(_progress_bar)

	# ── Daily stamina ─────────────────────────────────────────────────────────
	var sep := ColorRect.new()
	sep.color = Color(0.15, 0.40, 0.60, 0.25)
	sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep)

	_stamina_lbl = Label.new()
	_stamina_lbl.text = "Daily Stamina  0 / 100"
	_stamina_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamina_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	_stamina_lbl.add_theme_color_override("font_color", COLOR_STAMINA)
	vbox.add_child(_stamina_lbl)

	_stamina_bar = _make_bar(COLOR_STAMINA)
	_stamina_bar.max_value = 100.0
	if _vitals != null:
		_stamina_bar.value = _vitals.daily_stamina
	vbox.add_child(_stamina_bar)

	# ── Health recovery ───────────────────────────────────────────────────────
	var hp_sep := ColorRect.new()
	hp_sep.color = Color(0.15, 0.40, 0.60, 0.25)
	hp_sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(hp_sep)

	_hp_lbl = Label.new()
	var hp_init := _vitals.health if _vitals != null else 0.0
	_hp_lbl.text = "Health  %.0f / 100  (+%.0f HP)" % [hp_init, _hp_to_restore]
	_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	_hp_lbl.add_theme_color_override("font_color", COLOR_HP)
	vbox.add_child(_hp_lbl)

	_hp_bar = _make_bar(COLOR_HP)
	_hp_bar.max_value = 100.0
	if _vitals != null:
		_hp_bar.value = _vitals.health
	vbox.add_child(_hp_bar)

	# ── Warning ───────────────────────────────────────────────────────────────
	_status_lbl = Label.new()
	_status_lbl.text = "Cannot interrupt sleep."
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	_status_lbl.add_theme_color_override("font_color", COLOR_WARN)
	vbox.add_child(_status_lbl)


func _make_bar(color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value          = 0.0
	bar.max_value          = 100.0
	bar.value              = 0.0
	bar.custom_minimum_size = Vector2(280, 10)
	bar.show_percentage    = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(2)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.14, 1.0)
	bg.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill",       fill)
	bar.add_theme_stylebox_override("background", bg)
	return bar
