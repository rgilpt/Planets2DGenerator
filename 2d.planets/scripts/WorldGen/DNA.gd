extends Node2D


# Declare member variables here. Examples:
# var a = 2
# var b = "text"
@export var vegetable = 0
@export var mineral = 0
@export var water = 0

@export var red = 0
@export var green = 0
@export var blue = 0

var max_difference_threshold = 100.0

@export var is_terrain := false

var initial_energy := 100
var tile_map_layer:TileMapLayer = null
var tile_id = -1
var tile_coords := Vector2i(-1, -1)
var tile_coords_list: Array = []  # if non-empty, pick randomly on each cell placement
var layer := 0

# Called when the node enters the scene tree for the first time.
func _ready():
	pass # Replace with function body.

func print():
	print("#####################")
	print("vegetable: " + str(vegetable))
	print("mineral: " + str(mineral))
	print("water: " + str(water))
	
	print("red: " + str(red))
	print("green: " + str(green))
	print("blue: " + str(blue))
	

# Called every frame. 'delta' is the elapsed time since the previous frame.
#func _process(delta):
#	pass
