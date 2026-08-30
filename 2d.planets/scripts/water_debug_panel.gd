class_name WaterDebugPanel
extends CanvasLayer

## Simple debug panel to verify water system is working

var _water_control: OpenWaterControl = null
var _label: Label = null
var _button: Button = null

func _ready() -> void:
	print("[DEBUG] WaterDebugPanel created")
	layer = 100  # High layer to be on top

	# Find water control
	_water_control = _find_water_control()
	print("[DEBUG] Found water control: ", _water_control != null)

	# Create simple UI
	var panel = Panel.new()
	panel.custom_minimum_size = Vector2(300, 150)
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 10
	panel.offset_top = 10

	var style = StyleBoxFlat.new()
	style.bg_color = Color.BLACK
	style.set_border_enabled_all(true)
	style.set_border_color_all(Color.WHITE)
	style.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	panel.add_child(vbox)

	_label = Label.new()
	_label.text = "WATER DEBUG\nNo control found"
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(_label)

	if _water_control != null:
		_button = Button.new()
		_button.text = "Toggle Water"
		_button.pressed.connect(_on_toggle)
		vbox.add_child(_button)
		_update_label()
		_water_control.water_toggled.connect(_update_label)
		_water_control.water_level_changed.connect(_update_label)

	add_child(panel)
	print("[DEBUG] Panel created and added to scene")


func _find_water_control() -> OpenWaterControl:
	for child in get_tree().get_nodes_in_group("WaterControl"):
		if child is OpenWaterControl:
			return child
	# Fallback: search all nodes
	for child in get_tree().root.get_all_children():
		if child is OpenWaterControl:
			return child
	return null


func _update_label() -> void:
	if _water_control == null:
		return
	var status = "ON" if _water_control.water_active else "OFF"
	var level = _water_control.get_water_percentage()
	_label.text = "WATER DEBUG\nStatus: %s\nLevel: %.1f%%" % [status, level]


func _on_toggle() -> void:
	if _water_control != null:
		_water_control.toggle_water()
		print("[DEBUG] Toggled water - now ", "ON" if _water_control.water_active else "OFF")
