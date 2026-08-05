
class_name SciencePaper2D
extends Node2D

var tier_level = 0
var is_a_start = false
var value = 0
var science_type = ScienceLink.science_link_types.geology
var west_type_in = ScienceLink.science_link_types.general

var north_type_in = null
var north_type_out = null

var east_type_in = null
var east_type_out = null

var south_type_in = null
var south_type_out = null

var links = []

enum my_links{
	north,
	east,
	south,
	west
}
@onready var east_in: Sprite2D = $EastIn
@onready var east_out: Sprite2D = $EastOut

@onready var south_in: Sprite2D = $SouthIn
@onready var south_out: Sprite2D = $SouthOut

@onready var north_in: Sprite2D = $NorthIn
@onready var north_out: Sprite2D = $NorthOut

@onready var west_in: Sprite2D = $WestIn
@onready var west_out: Sprite2D = $WestOut

@onready var paper_type: Sprite2D = $PaperType

@onready var label_value: Label = $LabelValue

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func create_tier_science_type_value(tier, science_type_in, is_start_in=false):
	#if north_in == null:
		#await ready
	tier_level = tier
	science_type = science_type_in
	is_a_start = is_start_in
	paper_type.frame = science_type_in
	var in_or_out = randi_range(0,1)
	var link_name = ""
	var link_other = ""
	if is_a_start:
		west_in.frame = 18
		#create_link(my_links.west, in_or_out)
		for l in range(3):
			create_link(l, in_or_out)
		return


	if tier_level == 1:
		var type_dice = randi_range(0, 100)
		#if type_dice < 30:
			#west_in.frame = 17
			#
		#else:
			#west_in.frame = 12 + science_type
		create_link(my_links.west, randi_range(0,1))
		
		var direction = randi_range(0,2)
		create_link(direction, randi_range(0,1))
		value = randi_range(1, 10)
	elif  tier_level == 2:
		var type_dice = randi_range(0, 100)
		#if type_dice < 80:
			#west_in.frame = 17
			#
		#else:
			#west_in.frame = 12 + science_type
		create_link(my_links.west, randi_range(0,1))
		
		var direction = randi_range(0,2)
		create_link(direction, randi_range(0,1))
		direction += 1
		if direction > 2:
			direction = 0
		create_link(direction, randi_range(0,1))
		value = randi_range(10, 50)
	elif  tier_level >= 3:
		var type_dice = randi_range(0, 100)
		#if type_dice < 80:
			#west_in.frame = 17
			#
		#else:
			#west_in.frame = 12 + science_type
		create_link(my_links.west, randi_range(0,1))
		
		var direction = 0
		create_link(direction, randi_range(0,1))
		direction += 1
		create_link(direction, randi_range(0,1))
		direction += 1
		create_link(direction, randi_range(0,1))
		value = randi_range(50, 500)
	
	
	label_value.set_text(str(value))
	label_value.tooltip_text = str(value)
	
func create_link(l, in_or_out):
	var link_name = my_links.keys()[l]
	var link_other = link_name
	in_or_out = randi_range(0,1)
	if in_or_out:
		link_name += "_out"
		link_other += "_in"
	else:
		link_name += "_in"
		link_other += "_out"
	
	
	var link_node = get(link_name)
	var other_node = get(link_other)
	
	#50% for the current science type 20% for general and 30% other
	var type_dice = randi_range(0, 100)
	if type_dice < 50:
		if in_or_out:
			link_node.frame = 6 + science_type
			other_node.frame = 21
		else:
			link_node.frame = 12 + science_type
			other_node.frame = 22
		links.append({'direction': l, 'out': in_or_out, 'type':science_type})
	elif type_dice >=50 and type_dice < 70:
		if in_or_out:
			link_node.frame = 11
			other_node.frame = 21
			
		else:
			link_node.frame = 17
			other_node.frame = 22
		links.append({'direction': l, 'out': in_or_out, 'type':ScienceLink.science_link_types.general})
	elif type_dice >= 70:
		if in_or_out:
			var link_type = randi_range(0, 4)
			link_node.frame = 6 + link_type
			other_node.frame = 21
			links.append({'direction': l, 'out': in_or_out, 'type': link_type})
		else:
			var link_type = randi_range(0, 4)
			link_node.frame = 12 + link_type
			other_node.frame = 22
			links.append({'direction': l, 'out': in_or_out, 'type':link_type})
