extends Node2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func start():
	
	for c in self.get_children():
		c.init()
		c.start()
		
	pass

func set_get_next_action():
	for c in self.get_children():
		c.set_get_next_action = true
