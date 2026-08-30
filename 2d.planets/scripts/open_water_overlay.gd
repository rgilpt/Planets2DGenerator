class_name OpenWaterOverlay
extends Control

## Visual overlay UI for water system control.
## Displays water status and provides an interactive switch button.

signal close_requested

const COLOR_BG         := Color(0.06, 0.08, 0.11, 0.97)
const COLOR_HEADER     := Color(0.20, 0.90, 0.90, 1.00)
const COLOR_TEXT       := Color(0.88, 0.88, 0.88, 1.00)
const COLOR_ACTIVE     := Color(0.20, 1.00, 0.40, 1.00)
const COLOR_INACTIVE   := Color(0.60, 0.60, 0.65, 1.00)
const COLOR_WATER      := Color(0.35, 0.72, 0.95, 1.00)
const COLOR_DEPLETED   := Color(1.00, 0.40, 0.20, 1.00)

var _water_control: OpenWaterControl = null

var _main_panel: PanelContainer = null
var _status_label: Label = null
var _level_label: Label = null
var _switch_button: Button = null
var _level_bar: ProgressBar = null
var _info_label: Label = null

## True while a temporary rejection message (e.g. "not enough water") is
## being shown — _update_ui() would otherwise overwrite it almost instantly,
## since water_level_changed fires continuously while the gauge ticks.
var _showing_temp_message: bool = false


func _ready() -> void:
	_build_ui()
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	print("[Water Overlay] Built UI, visible: ", visible)

	if _water_control == null:
		_water_control = _find_water_control()
	if _water_control != null:
		_water_control.water_toggled.connect(_on_water_toggled)
		_water_control.water_level_changed.connect(_on_water_level_changed)
		_water_control.system_status_changed.connect(_on_status_message)
		print("[Water Overlay] Connected to water control")
		_update_ui()
	else:
		print("[Water Overlay] Warning: No water control found")

	_setup_close_button()


func _build_ui() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = 16.0
	offset_top = 16.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(300, 240)

	# Main panel container
	_main_panel = PanelContainer.new()
	_main_panel.custom_minimum_size = Vector2(280, 220)
	_main_panel.visible = true
	add_child(_main_panel)

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = COLOR_BG
	panel_style.border_color = COLOR_HEADER
	panel_style.border_width_left = 2
	panel_style.border_width_right = 2
	panel_style.border_width_top = 2
	panel_style.border_width_bottom = 2
	var theme := Theme.new()
	theme.set_stylebox("panel", "PanelContainer", panel_style)
	_main_panel.set_theme(theme)

	# Header
	var header = Label.new()
	header.text = "WATER SYSTEM"
	header.add_theme_font_size_override("font_size", Global.fs(14))
	header.add_theme_color_override("font_color", COLOR_HEADER)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_panel.add_child(header)

	# Main content vbox
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_main_panel.add_child(vbox)

	# Status line
	_status_label = Label.new()
	_status_label.text = "Status: OFFLINE"
	_status_label.add_theme_font_size_override("font_size", Global.fs(11))
	_status_label.add_theme_color_override("font_color", COLOR_INACTIVE)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_status_label)

	# Water level display
	_level_label = Label.new()
	_level_label.text = "Level: 0%"
	_level_label.add_theme_font_size_override("font_size", Global.fs(10))
	_level_label.add_theme_color_override("font_color", COLOR_TEXT)
	vbox.add_child(_level_label)

	# Progress bar
	_level_bar = ProgressBar.new()
	_level_bar.custom_minimum_size = Vector2(240, 16)
	_level_bar.min_value = 0.0
	_level_bar.max_value = 100.0
	_level_bar.value = 0.0
	_level_bar.show_percentage = false

	var progress_style := StyleBoxFlat.new()
	progress_style.bg_color = Color(0.15, 0.15, 0.18, 0.8)
	progress_style.border_color = COLOR_WATER
	progress_style.border_width_left = 1
	progress_style.border_width_right = 1
	progress_style.border_width_top = 1
	progress_style.border_width_bottom = 1

	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = COLOR_WATER
	fill_style.corner_radius_top_left = 2
	fill_style.corner_radius_top_right = 2
	fill_style.corner_radius_bottom_right = 2
	fill_style.corner_radius_bottom_left = 2

	var progress_theme := Theme.new()
	progress_theme.set_stylebox("background", "ProgressBar", progress_style)
	progress_theme.set_stylebox("fill", "ProgressBar", fill_style)
	_level_bar.set_theme(progress_theme)
	vbox.add_child(_level_bar)

	# Spacer
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(spacer)

	# Switch button
	_switch_button = Button.new()
	_switch_button.text = "TURN ON"
	_switch_button.custom_minimum_size = Vector2(240, 32)
	_switch_button.add_theme_font_size_override("font_size", Global.fs(12))

	var button_style_normal := StyleBoxFlat.new()
	button_style_normal.bg_color = COLOR_INACTIVE
	button_style_normal.corner_radius_top_left = 4
	button_style_normal.corner_radius_top_right = 4
	button_style_normal.corner_radius_bottom_right = 4
	button_style_normal.corner_radius_bottom_left = 4

	var button_style_hover := StyleBoxFlat.new()
	button_style_hover.bg_color = COLOR_INACTIVE.lightened(0.2)
	button_style_hover.corner_radius_top_left = 4
	button_style_hover.corner_radius_top_right = 4
	button_style_hover.corner_radius_bottom_right = 4
	button_style_hover.corner_radius_bottom_left = 4

	var button_style_pressed := StyleBoxFlat.new()
	button_style_pressed.bg_color = COLOR_ACTIVE
	button_style_pressed.corner_radius_top_left = 4
	button_style_pressed.corner_radius_top_right = 4
	button_style_pressed.corner_radius_bottom_right = 4
	button_style_pressed.corner_radius_bottom_left = 4

	var button_theme := Theme.new()
	button_theme.set_stylebox("normal", "Button", button_style_normal)
	button_theme.set_stylebox("hover", "Button", button_style_hover)
	button_theme.set_stylebox("pressed", "Button", button_style_pressed)
	button_theme.set_color("font_color", "Button", Color.BLACK)
	_switch_button.set_theme(button_theme)
	_switch_button.pressed.connect(_on_switch_pressed)
	vbox.add_child(_switch_button)

	# Info text
	_info_label = Label.new()
	_info_label.text = "Low water\navailability"
	_info_label.add_theme_font_size_override("font_size", Global.fs(9))
	_info_label.add_theme_color_override("font_color", COLOR_TEXT.darkened(0.3))
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.custom_minimum_size = Vector2(240, 0)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vbox.add_child(_info_label)

	_update_ui()


func set_water_control(water_control: OpenWaterControl) -> void:
	if _water_control != null:
		_water_control.water_toggled.disconnect(_on_water_toggled)
		_water_control.water_level_changed.disconnect(_on_water_level_changed)
		_water_control.system_status_changed.disconnect(_on_status_message)

	_water_control = water_control
	if _water_control != null:
		_water_control.water_toggled.connect(_on_water_toggled)
		_water_control.water_level_changed.connect(_on_water_level_changed)
		_water_control.system_status_changed.connect(_on_status_message)
		_update_ui()


func _find_water_control() -> OpenWaterControl:
	for node in get_tree().get_nodes_in_group("WaterControl"):
		if node is OpenWaterControl:
			return node
	return null


func _on_switch_pressed() -> void:
	if _water_control != null:
		_water_control.toggle_water()


func _setup_close_button() -> void:
	var close_btn = Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.add_theme_font_size_override("font_size", Global.fs(14))
	close_btn.add_theme_color_override("font_color", Color.WHITE)
	close_btn.pressed.connect(_on_close_pressed)

	# Position at top-right of the overlay, inside the panel
	close_btn.anchor_left = 1.0
	close_btn.anchor_top = 0.0
	close_btn.anchor_right = 1.0
	close_btn.anchor_bottom = 0.0
	close_btn.offset_left = -36
	close_btn.offset_top = 12
	close_btn.offset_right = -8
	close_btn.offset_bottom = 40

	add_child(close_btn)
	print("[Water Overlay] Close button added")


func _on_close_pressed() -> void:
	# Hide the entire canvas layer (parent), not just this overlay
	if get_parent() is CanvasLayer:
		get_parent().visible = false
		print("[Water Overlay] Closed - hiding canvas layer")
	else:
		visible = false


func _on_water_toggled(is_active: bool) -> void:
	_update_ui()


func _on_water_level_changed(level: float) -> void:
	_update_ui()


## Surfaces a blocked-toggle reason (e.g. insufficient main storage water)
## for a few seconds — otherwise water_level_changed's constant firing would
## overwrite it with the normal info text almost immediately.
func _on_status_message(status: String) -> void:
	if not status.begins_with("Not enough") or _info_label == null:
		return
	_showing_temp_message = true
	_info_label.text = "⚠ " + status
	_info_label.add_theme_color_override("font_color", COLOR_DEPLETED)
	await get_tree().create_timer(3.0).timeout
	_showing_temp_message = false
	_update_ui()


func _update_ui() -> void:
	if _water_control == null:
		return

	var is_active = _water_control.water_active
	var water_pct = _water_control.get_water_percentage()

	# Update status
	if _status_label != null:
		_status_label.text = "Status: %s" % ("ONLINE" if is_active else "OFFLINE")
		_status_label.add_theme_color_override("font_color",
			COLOR_ACTIVE if is_active else COLOR_INACTIVE)

	# Update level label
	if _level_label != null:
		_level_label.text = "Level: %.1f%%" % water_pct

	# Update progress bar
	if _level_bar != null:
		_level_bar.value = water_pct
		var bar_color = COLOR_WATER
		if water_pct < 25.0:
			bar_color = COLOR_DEPLETED
		elif water_pct < 50.0:
			bar_color = Color(1.00, 0.85, 0.20, 1.00)
		var fill_style := StyleBoxFlat.new()
		fill_style.bg_color = bar_color
		fill_style.corner_radius_top_left = 2
		fill_style.corner_radius_top_right = 2
		fill_style.corner_radius_bottom_right = 2
		fill_style.corner_radius_bottom_left = 2
		var bar_theme := Theme.new()
		bar_theme.set_stylebox("fill", "ProgressBar", fill_style)
		_level_bar.add_theme_stylebox_override("fill", fill_style)

	# Update button
	if _switch_button != null:
		_switch_button.text = "TURN OFF" if is_active else "TURN ON"
		var btn_color = COLOR_ACTIVE if is_active else COLOR_INACTIVE
		var btn_style := StyleBoxFlat.new()
		btn_style.bg_color = btn_color
		btn_style.corner_radius_top_left = 4
		btn_style.corner_radius_top_right = 4
		btn_style.corner_radius_bottom_right = 4
		btn_style.corner_radius_bottom_left = 4
		var btn_hover := StyleBoxFlat.new()
		btn_hover.bg_color = btn_color.lightened(0.2)
		btn_hover.corner_radius_top_left = 4
		btn_hover.corner_radius_top_right = 4
		btn_hover.corner_radius_bottom_right = 4
		btn_hover.corner_radius_bottom_left = 4
		var btn_theme := Theme.new()
		btn_theme.set_stylebox("normal", "Button", btn_style)
		btn_theme.set_stylebox("hover", "Button", btn_hover)
		btn_theme.set_color("font_color", "Button", Color.BLACK)
		_switch_button.set_theme(btn_theme)

	# Update info text
	if _info_label != null and not _showing_temp_message:
		if water_pct < 20.0:
			_info_label.text = "⚠ Critical water\nlevels detected!"
			_info_label.add_theme_color_override("font_color", COLOR_DEPLETED)
		elif water_pct < 50.0:
			_info_label.text = "Warning: Low\nwater supply"
			_info_label.add_theme_color_override("font_color", Color(1.00, 0.85, 0.20, 1.00))
		elif is_active:
			_info_label.text = "Water system\noperational"
			_info_label.add_theme_color_override("font_color", COLOR_ACTIVE)
		else:
			_info_label.text = "System offline.\nPress TURN ON"
			_info_label.add_theme_color_override("font_color", COLOR_TEXT.darkened(0.3))
