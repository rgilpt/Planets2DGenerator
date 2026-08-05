extends Node
class_name MapGeneratorComponent


# Declare member variables here. Examples:
# var a = 2
# var b = "text"

@export var tilemap:TileMapLayer
@export var tilemap_layer_1:TileMapLayer
@export var tilemap_layer_2:TileMapLayer
@onready var tilemap_rect = null

var dna_field = []

@onready var default_tile = null

@onready var dna_proto = preload("res://scripts/WorldGen/DNA.tscn")

enum Grow_type{ GROW_4X4, GROW_8X8}
var my_grow_type = Grow_type.GROW_4X4

enum Grow_number{ SINGLE, DOUBLE, TRIPLE, QUADRUPLE, QUINTUPLE, SEXTUPLE, SEPTUPLE}
var my_grow_number = Grow_number.TRIPLE


var triple_threshold = 80
var double_threshold = 80

var grow_coef = 4.0

var energy_loss_equal = 9000

var my_seeds = []
var my_tileset = null

var map_width = 0
var map_height = 0
var offset = 0

#var offset = 0

# Called when the node enters the scene tree for the first time.
func _ready():
	pass

func my_init():
	tilemap_rect = tilemap.get_used_rect()
	#if tilemap.get_layers_count() == 1:
		#tilemap.add_layer(1)

	my_tileset = tilemap.tile_set
	default_tile = my_tileset.get_source_id(0)
	pass
func get_dna(x, y):
	
	return dna_field[(y - offset) * map_width + x - offset]

func get_dna_old(x, y):
	for dna in dna_field:
		if dna.x == x and dna.y == y:
			return dna
	
	return null
func change_dna(x, y, new_dna):
	dna_field[(y - offset)*map_width + x - offset].DNA = new_dna
	
func change_dna_old(x, y, new_dna):
	for dna in dna_field:
		if dna.x == x and dna.y == y:
			dna.DNA == new_dna

#func pre_process():
	#
	#var tilemap_width = tilemap.w
	#var tilemap_height = tilemap.h
	

func reset_seeds():
	my_seeds = []

func create_specific_seed(my_dna):
	# Always seed within the current staging area [offset, offset+size).
	# tilemap.get_used_rect() grows as chunks are placed across the whole map,
	# causing later chunks to place most seeds outside the staging area (wasted).
	var seed_x = randi() % map_width  + offset
	var seed_y = randi() % map_height + offset
	my_seeds.append({'x': seed_x, 'y': seed_y, 'DNA': my_dna, 'energy': 100})

func create_random_seeds(number_of_seeds):
	
	tilemap_rect = tilemap.get_used_rect()
	
	
	for g_seed in range(number_of_seeds):
		var seed_x = randi()%int(tilemap_rect.size.x) + int(tilemap_rect.position.x)
		var seed_y = randi()%int(tilemap_rect.size.y) + int(tilemap_rect.position.y)
		var my_dna = dna_proto.instantiate()
		
		my_dna.vegetable = randf()
		my_dna.mineral = randf()
		my_dna.water = randf()
		
		my_dna.red = randf()
		my_dna.green = randf()
		my_dna.blue = randf()
		
		my_seeds.append({'x': seed_x,'y': seed_y,'DNA': my_dna, 'energy': 100})
		change_dna(seed_x, seed_y, my_dna)
		my_dna.print()
		
#		tilemap.set_cell(seed_x, seed_y, my_tileset.find_tile_by_name("Seed"))
	pass
# Called every frame. 'delta' is the elapsed time since the previous frame.
#func _process(delta):
#	pass

#func create_tiles():
##	var my_color = Color(s.DNA.red, s.DNA.green, s.DNA.blue)
##	print(my_color)
	#var tile_id = 900
##	print(tile_id)
	#my_tileset.create_tile(tile_id)
	#my_tileset.tile_set_texture(tile_id, load("res://tree.png"))
##		var tile = my_tileset.find_tile_by_name("Seed")
##		tile.modulate = Color(my_dna.red, my_dna.green, my_dna.blue)
##	my_tileset.tile_set_modulate(tile_id, my_color)
	#return tile_id
	
func propagate():
	var i = 0
	for s in my_seeds:
		s.energy = s.DNA.initial_energy
		print(str(i) + "/" + str(len(my_seeds)))
		if s.DNA.is_terrain:
			var seed_cells = []
			propage_seed(s, seed_cells)
			tilemap.set_cells_terrain_connect(seed_cells, 0 , s.DNA.tile_id)
		else:
			propage_seed(s)
		i += 1

func calculate_delta_energy(my_seed, grow_coef = grow_coef):
#	return 0
	var delta_energy = 0
	if my_seed.x - offset < 0:
		return 9999
	if my_seed.x - offset >= map_width:
		return 9999
	if my_seed.y - offset < 0:
		return 9999
	if my_seed.y - offset >= map_height:
		return 9999
	var field_dna = get_dna(my_seed.x, my_seed.y)
	if field_dna == null:
#		print("opps out")
		return 9000
		
	field_dna = field_dna.DNA
	
#	print (dna.vegetable)
#	print (dna.mineral)
#	print (dna.water)
#	print (dna.red)
#	print (dna.green)
#	print (dna.blue)
	
	var my_seed_dna = my_seed.DNA
	delta_energy = grow_coef * sqrt(
		pow((my_seed_dna.vegetable*1.0 - field_dna.vegetable*1.0), 2) +
		pow((my_seed_dna.mineral*1.0 - field_dna.mineral*1.0), 2) +
		pow((my_seed_dna.water*1.0 - field_dna.water*1.0), 2) +
		pow((my_seed_dna.red*1.0 - field_dna.red*1.0), 2) +
		pow((my_seed_dna.green*1.0 - field_dna.green*1.0), 2) +
		pow((my_seed_dna.blue*1.0 - field_dna.blue*1.0), 2)
		)
#	print(sqrt(
#		pow((my_seed_dna.vegetable*1.0 - field_dna.vegetable*1.0), 2) +
#		pow((my_seed_dna.mineral*1.0 - field_dna.mineral*1.0), 2) +
#		pow((my_seed_dna.water*1.0 - field_dna.water*1.0), 2) +
#		pow((my_seed_dna.red*1.0 - field_dna.red*1.0), 2) +
#		pow((my_seed_dna.green*1.0 - field_dna.green*1.0), 2) +
#		pow((my_seed_dna.blue*1.0 - field_dna.blue*1.0), 2)
#		))
	
#	if delta_energy == 0:
##		print("opps out")
#		return 9000
	if delta_energy == 0:
#		print("opps out")
		return energy_loss_equal
#	if tilemap.get_cell(my_seed.x, my_seed.y) == default_tile:
#	print(delta_energy)
	return delta_energy
	
	

func propage_seed_old(my_seed):
	
	var delta_energy = calculate_delta_energy(my_seed)
	if delta_energy == 9999:
		return false
	if delta_energy == 9000:
		return true
	var new_energy = my_seed.energy - delta_energy
	print(new_energy)
	if new_energy < 0:
		return true
	
	tilemap.set_cell(my_seed.x, my_seed.y, my_seed.DNA.tile_id)
	change_dna(my_seed.x, my_seed.y, my_seed.DNA)
	
	var direction_found = false
	
	while(!direction_found):
		if my_grow_type == Grow_type.GROW_4X4:
			var dice4 = randi()%4
			
			var new_seed = {'x':  my_seed.x,'y':  my_seed.y,'DNA': my_seed.DNA, 
			'energy': new_energy}
			
			if dice4 == 0: #go north
				new_seed.y = new_seed.y - 1
				if propage_seed(new_seed) == true:
					direction_found = true
				
			if dice4 == 1: #go east
				new_seed.x = new_seed.x + 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 2: #go south
				new_seed.y = new_seed.y + 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 1: #go west
				new_seed.x = new_seed.x - 1
				if propage_seed(new_seed) == true:
					direction_found = true
		elif my_grow_type == Grow_type.GROW_8X8:
			var dice4 = randi()%8
			
			var new_seed = {'x':  my_seed.x,'y':  my_seed.y,'DNA': my_seed.DNA, 
			'energy': new_energy}
			
			if dice4 == 0: #go north
				new_seed.y = new_seed.y - 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 1: #go north-east
				new_seed.y = new_seed.y - 1
				new_seed.x = new_seed.x + 1
				if propage_seed(new_seed) == true:
					direction_found = true
				
			if dice4 == 2: #go east
				new_seed.x = new_seed.x + 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 3: #go south - east
				new_seed.x = new_seed.x + 1
				new_seed.y = new_seed.y + 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 4: #go south
				new_seed.y = new_seed.y + 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 5: #go south- West
				new_seed.y = new_seed.y + 1
				new_seed.x = new_seed.x - 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 6: #go west
				new_seed.x = new_seed.x - 1
				if propage_seed(new_seed) == true:
					direction_found = true
			if dice4 == 7: #go north-west
				new_seed.y = new_seed.y - 1
				new_seed.x = new_seed.x - 1
				if propage_seed(new_seed) == true:
					direction_found = true
#		direction_found = true
	pass


func select_next_direction(selected):
	var direction_found = false
	while(!direction_found):
		if my_grow_type == Grow_type.GROW_4X4:
			var dice4 = randi()%4
			if !selected.has(dice4):
				return dice4
		if my_grow_type == Grow_type.GROW_8X8:
			var dice8 = randi()%8
			if !selected.has(dice8):
				return dice8
	

func propage_seed_riverV0(my_seed, width, direction, grow,
						p_variance=0.25, p_new_direction=0):
	
	var delta_energy = calculate_delta_energy(my_seed, grow)
	if delta_energy == 9999:
		return true
	if delta_energy == 9000:
		return true
	var new_energy = my_seed.energy - delta_energy
#	print(new_energy)
	if new_energy < 0:
		return true
	
	tilemap.set_cell(my_seed.x, my_seed.y, my_seed.DNA.tile_id)
	change_dna(my_seed.x, my_seed.y, my_seed.DNA)
	
	var direction_found = false
	var number_directions = 1
	
	
	var new_seed = {'x':  my_seed.x,'y':  my_seed.y,'DNA': my_seed.DNA, 
				'energy': new_energy}
	
	var dice = randf()
	if dice < p_variance:
		direction -= 1
	elif dice > (1-p_variance):
		direction += 1
	if direction < 0:
		direction = 7
	if direction > 7:
		direction = 0
		
	if direction == 0:
		new_seed.y = new_seed.y - 1
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y - 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width,direction, grow, p_variance, 6)
		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y - 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, direction, grow, p_variance, 2)
	elif direction == 1:
		new_seed.y = new_seed.y - 1
		new_seed.x = new_seed.x + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x - 1, 'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width,7, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y + 1, 'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 3, grow,  p_variance, 0)
#		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y + 0, 'DNA': my_seed.DNA, 
#				'energy': width*new_energy}
#		propage_seed_river(new_seed, width, direction, grow,  p_variance, 2)
	elif direction == 2:
		new_seed.x = new_seed.x + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x + 0, 'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width, 0, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x + 0,'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 4, grow,  p_variance, 0)
	elif direction == 3:
		new_seed.x = new_seed.x + 1
		new_seed.y = new_seed.y + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x + 1, 'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 1, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 5, grow,  p_variance, 0)
	elif direction == 4:
		new_seed.x = new_seed.x + 0
		new_seed.y = new_seed.y + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x + 1, 'y':  my_seed.y + 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width, 2, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y + 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 6, grow,  p_variance, 0)
	elif direction == 5:
		new_seed.x = new_seed.x - 1
		new_seed.y = new_seed.y + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x + 1, 'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width, 3, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 7, grow,  p_variance, 0)
	elif direction == 6:
		new_seed.x = new_seed.x - 1
		new_seed.y = new_seed.y + 0
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x - 0, 'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width, 4, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x - 0,'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 0, grow,  p_variance, 0)
	elif direction == 7:
		new_seed.x = new_seed.x - 1
		new_seed.y = new_seed.y - 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction)
		
		new_seed = {'x':  my_seed.x - 1, 'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed,width, 5, grow, p_variance, 0)
		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy}
		propage_seed_river(new_seed, width, 1, grow,  p_variance, 0)
	
func propagate_river(s, width, direction, grow,
						p_variance=0.25, p_new_direction=0, p_new_branch = 0):
	if s.DNA.is_terrain:
			var seed_cells = []
			propage_seed_river(s, width, direction, grow,
						p_variance, p_new_direction, p_new_branch, seed_cells)
			tilemap.set_cells_terrain_connect( seed_cells, 0, s.DNA.tile_id)
	else:
		propage_seed_river(s, width, direction, grow,
					p_variance, p_new_direction, p_new_branch, null)

func propage_seed_river(my_seed, width, direction, grow,
						p_variance=0.25, p_new_direction=0, p_new_branch = 0, cells = null):
	
	var delta_energy = calculate_delta_energy(my_seed, grow)
	if delta_energy == 9999:
		return true
	if delta_energy == 9000:
		return true
	var new_energy = my_seed.energy - delta_energy
#	print(new_energy)
	if new_energy < 0:
		return true
	if my_seed.DNA.is_terrain:
		cells.append(Vector2i(my_seed.x, my_seed.y))
#		tilemap.set_cell(0, Vector2i(my_seed.x, my_seed.y), my_seed.DNA.tile_id, Vector2i(0,0))
	else:
		tilemap.set_cell(Vector2i(my_seed.x, my_seed.y), my_seed.DNA.layer)#, my_seed.DNA.tile_id, my_seed.DNA.tile_coords)#, , my_seed.DNA.tile_id)
		
	change_dna(my_seed.x, my_seed.y, my_seed.DNA)
	
	var direction_found = false
	var number_directions = 1
	
	
	var new_seed = {'x':  my_seed.x,'y':  my_seed.y,'DNA': my_seed.DNA, 
				'energy': new_energy}
	
	var dice = randf()
	if dice < p_variance:
		direction -= 1
	elif dice > (1-p_variance):
		direction += 1
	if direction < 0:
		direction = 7
	if direction > 7:
		direction = 0
	
	#Check new branch
	dice = randf()
	var bonus_energy_left = 0
	var bonus_energy_right = 0
	if dice < p_new_branch:
		dice = randf()
		if dice >= 0.5:
			bonus_energy_left = 50
		else:
			bonus_energy_right = 50
	
		
	if direction == 0:
		new_seed.y = new_seed.y - 1
		propage_seed_river(new_seed,width,direction, grow, p_variance, 
			p_new_direction, p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y - 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width,direction, grow, p_variance, 6, 0, cells)
		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y - 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, direction, grow, p_variance, 2, 0, cells)
	elif direction == 1:
		new_seed.y = new_seed.y - 1
		new_seed.x = new_seed.x + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x - 0, 'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width,0, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y + 0, 'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 2, grow,  p_variance, 0, 0, cells)
#		new_seed = {'x':  my_seed.x + 1,'y':  my_seed.y + 0, 'DNA': my_seed.DNA, 
#				'energy': width*new_energy}
#		propage_seed_river(new_seed, width, direction, grow,  p_variance, 2)
	elif direction == 2:
		new_seed.x = new_seed.x + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x + 0, 'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width, 0, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x + 0,'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 4, grow,  p_variance, 0, 0, cells)
	elif direction == 3:
		new_seed.x = new_seed.x + 1
		new_seed.y = new_seed.y + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x + 1, 'y':  my_seed.y - 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed, width, 2, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x - 0,'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 4, grow,  p_variance, 0, 0, cells)
	elif direction == 4:
		new_seed.x = new_seed.x + 0
		new_seed.y = new_seed.y + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x + 1, 'y':  my_seed.y + 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width, 2, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y + 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 6, grow,  p_variance, 0, 0, cells)
	elif direction == 5:
		new_seed.x = new_seed.x - 1
		new_seed.y = new_seed.y + 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x + 0, 'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width, 4, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x - 1,'y':  my_seed.y - 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 6, grow,  p_variance, 0, 0, cells)
	elif direction == 6:
		new_seed.x = new_seed.x - 1
		new_seed.y = new_seed.y + 0
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x - 0, 'y':  my_seed.y + 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width, 4, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x - 0,'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 0, grow,  p_variance, 0, 0, cells)
	elif direction == 7:
		new_seed.x = new_seed.x - 1
		new_seed.y = new_seed.y - 1
		
		propage_seed_river(new_seed,width,direction, grow, p_variance, p_new_direction, 
		p_new_branch, cells)
		
		new_seed = {'x':  my_seed.x - 1, 'y':  my_seed.y + 0,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_left}
		propage_seed_river(new_seed,width, 6, grow, p_variance, 0, 0, cells)
		new_seed = {'x':  my_seed.x + 0,'y':  my_seed.y - 1,'DNA': my_seed.DNA, 
				'energy': width*new_energy + bonus_energy_right}
		propage_seed_river(new_seed, width, 0, grow,  p_variance, 0, 0, cells)
	

func propage_seed(my_seed, cells=null):
	
	var delta_energy = calculate_delta_energy(my_seed, grow_coef)
	if delta_energy > my_seed.DNA.max_difference_threshold:
		return true
	if delta_energy == 9999:
		return true
	if delta_energy == 9000:
		return true
	var new_energy = my_seed.energy - delta_energy
#	print(new_energy)
	if new_energy < 0:
		return true
	if my_seed.DNA.is_terrain:
		cells.append(Vector2i(my_seed.x, my_seed.y))
#		tilemap.set_cell(0, Vector2i(my_seed.x, my_seed.y), my_seed.DNA.tile_id, Vector2i(0,0))
	else:
		var coords: Vector2i
		if my_seed.DNA.tile_coords_list.size() > 0:
			var pair = my_seed.DNA.tile_coords_list[randi() % my_seed.DNA.tile_coords_list.size()]
			coords = Vector2i(int(pair[0]), int(pair[1]))
		else:
			coords = my_seed.DNA.tile_coords
		my_seed.DNA.tile_map_layer.set_cell(Vector2i(my_seed.x, my_seed.y), my_seed.DNA.tile_id, coords)
	change_dna(my_seed.x, my_seed.y, my_seed.DNA)
	
	var direction_found = false
	var number_directions = 1
	if my_grow_number == Grow_number.DOUBLE:# and new_energy > 60:
		number_directions = 2
	elif my_grow_number == Grow_number.TRIPLE:
		number_directions = 3
	elif my_grow_number == Grow_number.QUADRUPLE:
		number_directions = 4
	elif my_grow_number == Grow_number.QUINTUPLE:
		number_directions = 5
	elif my_grow_number == Grow_number.SEXTUPLE:
		number_directions = 6
	elif my_grow_number == Grow_number.SEPTUPLE:
		number_directions = 7
	
	while(!direction_found):
		var selected = []
		if my_grow_type == Grow_type.GROW_4X4:

			for i in range(number_directions):
				var dice4 = select_next_direction(selected)
				selected.append(dice4)

			for dice4 in selected:
				var ns = {'x': my_seed.x, 'y': my_seed.y, 'DNA': my_seed.DNA, 'energy': new_energy}
				if dice4 == 0: #go north
					ns.y -= 1
				elif dice4 == 1: #go east
					ns.x += 1
				elif dice4 == 2: #go south
					ns.y += 1
				elif dice4 == 3: #go west
					ns.x -= 1
				if propage_seed(ns, cells) == true:
					direction_found = true
		elif my_grow_type == Grow_type.GROW_8X8:
			for i in range(number_directions):
				var dice4 = select_next_direction(selected)
				selected.append(dice4)

			for dice4 in selected:
				var ns = {'x': my_seed.x, 'y': my_seed.y, 'DNA': my_seed.DNA, 'energy': new_energy}
				if dice4 == 0: #go north
					ns.y -= 1
				elif dice4 == 1: #go north-east
					ns.y -= 1
					ns.x += 1
				elif dice4 == 2: #go east
					ns.x += 1
				elif dice4 == 3: #go south-east
					ns.x += 1
					ns.y += 1
				elif dice4 == 4: #go south
					ns.y += 1
				elif dice4 == 5: #go south-west
					ns.y += 1
					ns.x -= 1
				elif dice4 == 6: #go west
					ns.x -= 1
				elif dice4 == 7: #go north-west
					ns.y -= 1
					ns.x -= 1
				if propage_seed(ns, cells) == true:
					direction_found = true
