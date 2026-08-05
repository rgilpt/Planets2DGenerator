class_name ScienceLink
extends Node

enum science_link_types{
	geology,
	flora,
	fauna,
	thermodynamic,
	microbiology,
	general,
}


@export var type: science_link_types
@export var is_in:bool

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
