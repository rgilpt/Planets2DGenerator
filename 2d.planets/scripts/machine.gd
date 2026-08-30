class_name Machine
extends Node2D

## A single interactable machine on a spacecraft.
## Loaded from data/interactables.json and instantiated as a scene.

## Machine display name from JSON.
var machine_name: String = ""

## Action identifier (e.g. "check_status", "open_chute").
var action: String = ""

## Broad category from interactables.json "type" field (e.g. "work").
## Empty string means uncategorised.
var machine_type: String = ""

## Specialisation within a type (e.g. "science", "engineering", "medicine").
## Empty string means no subtype assigned.
var machine_subtype: String = ""

## Associated file/resource path.
var file: String = ""

## Rectangle to render as the sprite's collision box (world-space).
var x_pos: float = 0.0
var y_pos: float = 0.0
var width: float = 0.0
var height: float = 0.0

## Position relative to the spacecraft's center (from JSON).
var spacecraft_x_pos: float = 0.0
var spacecraft_y_pos: float = 0.0

var offset_x:float = 0.0
var offset_y:float = 0.0

## Maximum number of actors (player + NPCs) that may use this machine simultaneously.
var actor_limit: int = 1

## Actors currently registered as using this machine.
var _actors: Array = []

## Register an actor as using this machine.
## Returns false if the machine is already at capacity (caller should find another).
func register_actor(actor) -> bool:
	if _actors.has(actor):
		return true   # already registered — idempotent
	if _actors.size() >= actor_limit:
		return false
	_actors.append(actor)
	return true

## Release the actor's slot.  Safe to call even if the actor is not registered.
func unregister_actor(actor) -> void:
	_actors.erase(actor)

## True when at least one more actor can be accepted.
func is_available() -> bool:
	return _actors.size() < actor_limit

## How many actors are currently registered.
func actor_count() -> int:
	return _actors.size()

## The current Sprite2D child node (used for texture offset).
@onready var sprite: Sprite2D = $Sprite2D

## The Area2D child for player proximity detection.
@onready var area: Area2D = $Area2D

var _label:        Label       = null
var _label_canvas: CanvasLayer = null
# World-space position to anchor the tooltip above (set in set_area).
var _tooltip_world_anchor: Vector2 = Vector2.ZERO

## Optional callable returning fresh tooltip text (e.g. EatingChair's live
## ration count — see spacecraft_base.gd's _eating_chair_tooltip()). Falls
## back to the plain machine_name when unset/invalid. Recomputed on hover
## start and every frame while visible so it can't go stale mid-hover.
var tooltip_fn: Callable = Callable()


func _ready() -> void:
	pass
	#_setup_area()
	#_setup_sprite()


func _process(_delta: float) -> void:
	# Keep the screen-space CanvasLayer positioned over the machine every frame.
	if _label_canvas == null or _label == null or not _label.visible:
		return
	_refresh_tooltip_text()
	var vp := get_viewport()
	if vp == null:
		return
	var screen_pos: Vector2 = vp.get_canvas_transform() * to_global(_tooltip_world_anchor)
	_label_canvas.offset = screen_pos


func _refresh_tooltip_text() -> void:
	if _label == null:
		return
	_label.text = String(tooltip_fn.call()) if tooltip_fn.is_valid() else machine_name


func set_area(width, height, x_pos=0, y_pos=0) -> void:
	var shape := CollisionShape2D.new()

	var rect_shape = RectangleShape2D.new()
	rect_shape.size = Vector2(float(width), float(height))

	shape.shape = rect_shape
	area.add_child(shape)
	area.position = Vector2(x_pos, y_pos)
	area.add_to_group("Interactable")

	# Anchor is the top edge of the area in local space, with a small gap.
	_tooltip_world_anchor = Vector2(x_pos, y_pos - height / 2.0 - 6.0)

	# CanvasLayer renders in screen space — unaffected by camera zoom/blur.
	_label_canvas = CanvasLayer.new()
	_label_canvas.layer                  = 10
	_label_canvas.follow_viewport_enabled = false
	add_child(_label_canvas)

	_label = Label.new()
	_label.text                 = machine_name
	_label.add_theme_font_size_override("font_size", Global.fs(12))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size  = Vector2(120.0, 0.0)
	# Centre the label horizontally on the anchor.
	_label.position             = Vector2(-60.0, -_label.get_minimum_size().y - 2.0)
	_label.mouse_filter         = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.95))
	_label.visible              = false
	_label_canvas.add_child(_label)

	area.mouse_entered.connect(func() -> void:
		if _label != null:
			_refresh_tooltip_text()
			_label.visible = true)
	area.mouse_exited.connect(func() -> void:
		if _label != null:
			_label.visible = false)

## Configure the Area2D with a CollisionShape2D matching the machine's rect.
func setup_area() -> void:
	# Remove default shape from collision child, add our own.
	var curent_children = area.get_children()
	if curent_children.size() > 0:
		for child in area.get_children():
			if child is CollisionShape2D:
				child.queue_free()

	var shape := CollisionShape2D.new()
	var rect := Rect2(
		Vector2(x_pos, y_pos),
		Vector2(width, height)
	)
	var center_x: float = x_pos + width / 2.0
	var center_y: float = y_pos + height / 2.0
	#area.position = Vector2(center_x, center_y)

	var rect_shape = RectangleShape2D.new()
	rect_shape.extents = Vector2(width / 2.0, height / 2.0)
	
	shape.shape = rect_shape
	area.add_child(shape)


## Configure the Sprite2D with atlas texture settings.
func setup_sprite(texture) -> void:
	if sprite:
		sprite.texture = texture
	
	sprite.position = Vector2(offset_x, offset_y)
