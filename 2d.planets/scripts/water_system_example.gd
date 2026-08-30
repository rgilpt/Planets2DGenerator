## Example: Setting up the Water Control System with UI Overlay
##
## This shows how to integrate OpenWaterControl and OpenWaterOverlay together.
## Add this to your scene and customize as needed.

extends Node2D

func _ready() -> void:
	setup_water_system()


func setup_water_system() -> void:
	# Find existing water control (from scene tree) or create new one
	var water_control: OpenWaterControl = null
	for child in get_children():
		if child is OpenWaterControl:
			water_control = child
			break

	if water_control == null:
		# Fallback: create one if not in scene
		water_control = preload("res://scenes/open_water_control.tscn").instantiate()
		water_control.position = Vector2(100, 200)
		add_child(water_control)

	# Find existing water overlay (from scene tree) or create new one
	var water_overlay: OpenWaterOverlay = null
	for child in get_tree().root.get_children():
		if child is OpenWaterOverlay:
			water_overlay = child
			break

	if water_overlay == null:
		water_overlay = preload("res://scenes/open_water_overlay.tscn").instantiate()
		get_tree().root.add_child(water_overlay)

	# Connect them
	water_overlay.set_water_control(water_control)

	print("[Water System] Initialized successfully")
	print("[Water System] Water Control: ", water_control)
	print("[Water System] Water Overlay: ", water_overlay)
	print("[Water System] Overlay visible: ", water_overlay.visible)
	print("[Water System] Ready to test - press E near water control")
