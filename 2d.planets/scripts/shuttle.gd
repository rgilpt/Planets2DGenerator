extends Node2D

## Action name used by the player interaction system.
## When the player presses the action key near the shuttle,
## parent_interaction.open_shuttle_panel() is called, which shows
## the BOARD / CARGO panel rather than immediately ascending.
var action: String = "open_shuttle_panel"

func _ready() -> void:
	var area := $Area2D
	# Add a collision shape matching the shuttle sprite size (64×32 px)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(64.0, 32.0)
	shape.shape = rect
	area.add_child(shape)
	area.add_to_group("Interactable")
	area.body_entered.connect(func(body: Node2D) -> void:
		if body.is_in_group("Player"):
			body.set("near_shuttle", true))
	area.body_exited.connect(func(body: Node2D) -> void:
		if body.is_in_group("Player"):
			body.set("near_shuttle", false))
