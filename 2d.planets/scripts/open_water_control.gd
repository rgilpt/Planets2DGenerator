class_name OpenWaterControl
extends Node2D

## Water system controller for the hydroponics bay.
## Manages starting/stopping water flow, monitoring water levels, and integrating with the hydroponics production system.

signal water_toggled(is_active: bool)
signal water_on
signal water_off
signal water_level_changed(level: float)
signal system_status_changed(status: String)

var water_active: bool = false
var water_level: float = 100.0  # 0-100%
var max_water_capacity: float = 100.0

var _flow_rate: float = 5.0  # Units per second when active
var _depletion_rate: float = 2.0  # Units per second when hydroponics operating
var _refill_source: bool = true  # Is there a water source available?

## Main water supply (Global.ship_storage "Water" entry, litres) required
## before the system can be switched on.
const MIN_STORAGE_WATER := 100.0

## Litres/sec drained from Global.ship_storage's "Water" entry while the
## system is running AND the hydroponics bay has taken hull damage — a
## breach with the water on wastes the ship's actual water supply, not just
## the local hydroponics gauge. Scales with damage severity (0-1).
const LEAK_RATE_PER_DAMAGE := 4.0

var _label: Label = null
var _label_canvas: CanvasLayer = null
var _tooltip_anchor: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("WaterControl")
	_setup_area_2d()
	_setup_ui()

	# Restore water state from save
	water_active = Global.water_active
	print("[OpenWaterControl] Ready and registered, water_active: ", water_active)


func _process(delta: float) -> void:
	_update_water_level(delta)
	_update_label_position()
	_tick_hull_breach_leak(delta)


func _setup_area_2d() -> void:
	# Hover-only area for the floating status label — deliberately NOT in the
	# "Interactable" group. The Machine entry in interactables.json ("Water
	# control") is the single E-press interaction point; it calls
	# spacecraft_base.open_water_control() to show the overlay, and only the
	# overlay's switch button may call toggle_water(). Without this, pressing
	# E anywhere near this node toggled the water directly, bypassing the UI.
	var area := Area2D.new()
	area.name = "HoverArea"

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(40, 40)
	shape.shape = rect

	area.add_child(shape)
	area.mouse_entered.connect(_on_mouse_entered)
	area.mouse_exited.connect(_on_mouse_exited)
	add_child(area)


func _setup_ui() -> void:
	_label_canvas = CanvasLayer.new()
	_label_canvas.layer = 10
	_label_canvas.follow_viewport_enabled = false
	add_child(_label_canvas)

	_label = Label.new()
	_label.text = "Water System"
	_label.add_theme_font_size_override("font_size", Global.fs(12))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size = Vector2(140.0, 0.0)
	_label.position = Vector2(-70.0, -50.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(0.50, 0.80, 1.0, 0.95))
	_label.visible = false
	_label_canvas.add_child(_label)


func _update_label_position() -> void:
	if _label_canvas == null or _label == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var screen_pos: Vector2 = vp.get_canvas_transform() * to_global(_tooltip_anchor)
	_label_canvas.offset = screen_pos
	_update_label_text()


func _update_label_text() -> void:
	if _label == null:
		return
	var status_text = "ON" if water_active else "OFF"
	var level_text = "%.0f%%" % water_level
	_label.text = "Water: %s [%s]" % [status_text, level_text]


func _update_water_level(delta: float) -> void:
	var old_level = water_level

	if water_active and _refill_source:
		water_level = minf(water_level + _flow_rate * delta, max_water_capacity)
	elif Global.hydroponics_active and water_level > 0:
		water_level = maxf(water_level - _depletion_rate * delta, 0.0)

	if not is_equal_approx(old_level, water_level):
		water_level_changed.emit(water_level)


func toggle_water() -> void:
	if not water_active and _storage_water_quantity() < MIN_STORAGE_WATER:
		system_status_changed.emit(
			"Not enough water in main storage (need %.0f L)." % MIN_STORAGE_WATER)
		print("[Water Control] Cannot activate — main storage below %.0f L." % MIN_STORAGE_WATER)
		return

	water_active = !water_active
	Global.water_active = water_active
	water_toggled.emit(water_active)

	if water_active:
		water_on.emit()
		system_status_changed.emit("Water system activated")
		print("[Water Control] Water system activated")
	else:
		water_off.emit()
		system_status_changed.emit("Water system deactivated")
		print("[Water Control] Water system deactivated")


## Drains the ship's main water supply while running through a hydroponics
## bay hull breach — this is why leaving the water on during a hole matters:
## it's not just the local gauge, it's the ship's actual water reserves.
func _tick_hull_breach_leak(delta: float) -> void:
	if not water_active:
		return
	var damage: float = Global.room_damage.get("hydroponics_bay", 0.0)
	if damage <= 0.0:
		return
	_drain_storage_water(LEAK_RATE_PER_DAMAGE * damage * delta)


func _storage_water_quantity() -> float:
	for entry: Dictionary in Global.ship_storage:
		if entry.get("name", "") == "Water":
			return float(entry.get("quantity", 0.0))
	return 0.0


func _drain_storage_water(amount: float) -> void:
	for entry: Dictionary in Global.ship_storage:
		if entry.get("name", "") == "Water":
			entry["quantity"] = maxf(0.0, float(entry.get("quantity", 0.0)) - amount)
			return


func start_water() -> void:
	if not water_active:
		toggle_water()


func stop_water() -> void:
	if water_active:
		toggle_water()


func set_water_level(level: float) -> void:
	water_level = clampf(level, 0.0, max_water_capacity)
	water_level_changed.emit(water_level)


func add_water(amount: float) -> void:
	set_water_level(water_level + amount)


func refill_water() -> void:
	set_water_level(max_water_capacity)


func get_water_percentage() -> float:
	return (water_level / max_water_capacity) * 100.0


func is_water_available() -> bool:
	return water_level > 0.0


func set_refill_source_available(available: bool) -> void:
	_refill_source = available


func _on_mouse_entered() -> void:
	if _label != null:
		_label.visible = true


func _on_mouse_exited() -> void:
	if _label != null:
		_label.visible = false


func setup_area(width: float, height: float, x_pos: float = 0.0, y_pos: float = 0.0) -> void:
	_tooltip_anchor = Vector2(x_pos, y_pos - height / 2.0 - 6.0)
