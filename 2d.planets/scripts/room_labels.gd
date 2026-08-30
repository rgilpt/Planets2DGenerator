class_name RoomLabels
extends Node2D

## Displays room/area labels on the spacecraft interior
## Loads room data from spacecraft_rooms.json

const ROOMS_DATA_PATH = "res://data/spacecraft_rooms.json"

var _labels_visible: bool = false
var _label_nodes: Array = []
var _camera: Camera2D = null

func _ready() -> void:
	_find_camera()
	_create_room_labels()


func _find_camera() -> void:
	var player = get_tree().get_nodes_in_group("Player")
	if player.size() > 0:
		_camera = player[0].get_node_or_null("Camera2D") as Camera2D


func _create_room_labels() -> void:
	# Load rooms from spacecraft_rooms.json
	var file = FileAccess.open(ROOMS_DATA_PATH, FileAccess.READ)
	if file == null:
		print("[Room Labels] ERROR: Could not load ", ROOMS_DATA_PATH)
		return

	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	if error != OK:
		print("[Room Labels] ERROR: Failed to parse JSON")
		return

	var data = json.data
	var rooms = data.get("rooms", [])

	for room in rooms:
		var name = room.get("name", "Unknown")
		var center = room.get("approximate_center", {})
		var x = center.get("x", 0)
		var y = center.get("y", 0)

		var label = Label.new()
		label.text = name.to_upper()
		label.add_theme_font_size_override("font_size", 7)
		label.add_theme_color_override("font_color", Color(0.0, 1.0, 1.0, 0.9))
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		label.visible = false
		add_child(label)
		# Label.position anchors the top-left corner, not the text's center —
		# without this, "approximate_center" in the JSON doesn't actually mark
		# the label's visual center, just where its top-left corner lands.
		label.reset_size()
		label.position = Vector2(x, y) - label.size / 2.0
		_label_nodes.append(label)

	print("[Room Labels] Loaded ", _label_nodes.size(), " room labels from JSON")


func toggle_labels() -> void:
	_labels_visible = !_labels_visible
	for label in _label_nodes:
		label.visible = _labels_visible
	print("[Room Labels] Toggled to: ", _labels_visible)


func set_labels_visible(visible: bool) -> void:
	_labels_visible = visible
	for label in _label_nodes:
		label.visible = visible
