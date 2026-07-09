# map_generator.gd  (MapGeneratorComponent)
# Extends the original seed-based terrain generator with planet-aware biome generation.
#
# HOW THE TILE ATLAS IS LAID OUT  (Hexa2.png – 5 columns × 4 rows)
#
#  col →      0           1           2           3           4
#  row 0   Tan/Sand   Orange      Brown       Dark Brown  Dark Grey
#  row 1   Yel-Green  Mid Green   Dark Green  Deep Green  Teal
#  row 2   Lt Yellow  Pale Yel    Lt Green    Green       Mid Green
#  row 3   Blue       Cyan        White/Snow  Lt Grey     Grey
#
# All Atlas coords below use Vector2i(col, row).
# Tile source id is always 0 — adjust if your TileSet uses a different source index.

extends Node
class_name MapGeneratorComponent2

# ── Tilemap references ────────────────────────────────────────────────────────

@export var tilemap:         TileMapLayer
@export var tilemap_layer_1: TileMapLayer
@export var tilemap_layer_2: TileMapLayer
@onready var tilemap_rect = null

# ── DNA field ─────────────────────────────────────────────────────────────────

var dna_field = []

@onready var default_tile = null
@onready var dna_proto = preload("res://scripts/WorldGen/DNA.tscn")

# ── Grow settings ─────────────────────────────────────────────────────────────

enum Grow_type   { GROW_4X4, GROW_8X8 }
enum Grow_number { SINGLE, DOUBLE, TRIPLE, QUADRUPLE, QUINTUPLE, SEXTUPLE, SEPTUPLE }

var my_grow_type   = Grow_type.GROW_4X4
var my_grow_number = Grow_number.TRIPLE

var triple_threshold = 80
var double_threshold = 80
var grow_coef        = 4.0
var energy_loss_equal = 9000

# ── Map state ─────────────────────────────────────────────────────────────────

var my_seeds   = []
var my_tileset = null
var map_width  = 0
var map_height = 0
var offset     = 0

# ─────────────────────────────────────────────────────────────────────────────
# BIOME DEFINITIONS
# Each biome entry describes the DNA fingerprint that seeds of that type carry.
#
#   vegetable  – how "organic / plant-like" the tile is          (0-1)
#   mineral    – how "rocky / stony" the tile is                 (0-1)
#   water      – how "wet / oceanic" the tile is                 (0-1)
#   red/green/blue – colour hint used by delta_energy comparison  (0-1)
#   tile_coords – atlas coordinate in Hexa2.png                  Vector2i(col,row)
#   is_terrain – whether to use terrain-connect painting
#   tile_id    – TileSet source id (almost always 0)
#   weight     – relative probability of this biome being chosen  (int)
#
# ─────────────────────────────────────────────────────────────────────────────

const BIOMES = {
	# ── Arid / Desert ──────────────────────────────────────────────────────
	"sand": {
		"vegetable": 0.05, "mineral": 0.6,  "water": 0.0,
		"red": 0.85, "green": 0.72, "blue": 0.42,
		"tile_coords": Vector2i(0, 0), "is_terrain": false, "tile_id": 0, "weight": 3
	},
	"orange_rock": {
		"vegetable": 0.02, "mineral": 0.75, "water": 0.0,
		"red": 0.80, "green": 0.50, "blue": 0.20,
		"tile_coords": Vector2i(1, 0), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"brown_rock": {
		"vegetable": 0.02, "mineral": 0.85, "water": 0.0,
		"red": 0.55, "green": 0.35, "blue": 0.20,
		"tile_coords": Vector2i(2, 0), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"dark_rock": {
		"vegetable": 0.0,  "mineral": 0.95, "water": 0.0,
		"red": 0.30, "green": 0.20, "blue": 0.15,
		"tile_coords": Vector2i(3, 0), "is_terrain": false, "tile_id": 0, "weight": 1
	},
	"ash": {
		"vegetable": 0.0,  "mineral": 0.90, "water": 0.0,
		"red": 0.25, "green": 0.22, "blue": 0.22,
		"tile_coords": Vector2i(4, 0), "is_terrain": false, "tile_id": 0, "weight": 1
	},
	# ── Vegetation ─────────────────────────────────────────────────────────
	"light_grass": {
		"vegetable": 0.55, "mineral": 0.2,  "water": 0.2,
		"red": 0.65, "green": 0.80, "blue": 0.30,
		"tile_coords": Vector2i(0, 1), "is_terrain": false, "tile_id": 0, "weight": 3
	},
	"grassland": {
		"vegetable": 0.65, "mineral": 0.15, "water": 0.25,
		"red": 0.40, "green": 0.72, "blue": 0.25,
		"tile_coords": Vector2i(1, 1), "is_terrain": false, "tile_id": 0, "weight": 3
	},
	"forest": {
		"vegetable": 0.80, "mineral": 0.10, "water": 0.35,
		"red": 0.20, "green": 0.60, "blue": 0.20,
		"tile_coords": Vector2i(2, 1), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"dense_forest": {
		"vegetable": 0.90, "mineral": 0.05, "water": 0.45,
		"red": 0.10, "green": 0.50, "blue": 0.15,
		"tile_coords": Vector2i(3, 1), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"jungle": {
		"vegetable": 0.95, "mineral": 0.05, "water": 0.60,
		"red": 0.08, "green": 0.45, "blue": 0.30,
		"tile_coords": Vector2i(4, 1), "is_terrain": false, "tile_id": 0, "weight": 1
	},
	# ── Cold / Tundra ──────────────────────────────────────────────────────
	"tundra": {
		"vegetable": 0.15, "mineral": 0.50, "water": 0.30,
		"red": 0.85, "green": 0.88, "blue": 0.70,
		"tile_coords": Vector2i(0, 2), "is_terrain": false, "tile_id": 0, "weight": 3
	},
	"steppe": {
		"vegetable": 0.25, "mineral": 0.45, "water": 0.20,
		"red": 0.82, "green": 0.84, "blue": 0.60,
		"tile_coords": Vector2i(1, 2), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"shrubland": {
		"vegetable": 0.40, "mineral": 0.35, "water": 0.25,
		"red": 0.55, "green": 0.72, "blue": 0.40,
		"tile_coords": Vector2i(2, 2), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"temperate": {
		"vegetable": 0.60, "mineral": 0.20, "water": 0.35,
		"red": 0.35, "green": 0.65, "blue": 0.30,
		"tile_coords": Vector2i(3, 2), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"highland": {
		"vegetable": 0.30, "mineral": 0.55, "water": 0.20,
		"red": 0.40, "green": 0.58, "blue": 0.35,
		"tile_coords": Vector2i(4, 2), "is_terrain": false, "tile_id": 0, "weight": 1
	},
	# ── Water / Ice / Barren ───────────────────────────────────────────────
	"ocean": {
		"vegetable": 0.10, "mineral": 0.05, "water": 0.95,
		"red": 0.05, "green": 0.25, "blue": 0.85,
		"tile_coords": Vector2i(0, 3), "is_terrain": false, "tile_id": 0, "weight": 4
	},
	"shallow_water": {
		"vegetable": 0.15, "mineral": 0.10, "water": 0.80,
		"red": 0.15, "green": 0.55, "blue": 0.90,
		"tile_coords": Vector2i(1, 3), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"ice": {
		"vegetable": 0.02, "mineral": 0.15, "water": 0.75,
		"red": 0.90, "green": 0.95, "blue": 1.00,
		"tile_coords": Vector2i(2, 3), "is_terrain": false, "tile_id": 0, "weight": 2
	},
	"salt_flat": {
		"vegetable": 0.0,  "mineral": 0.50, "water": 0.10,
		"red": 0.88, "green": 0.88, "blue": 0.85,
		"tile_coords": Vector2i(3, 3), "is_terrain": false, "tile_id": 0, "weight": 1
	},
	"stone": {
		"vegetable": 0.0,  "mineral": 1.00, "water": 0.0,
		"red": 0.50, "green": 0.50, "blue": 0.50,
		"tile_coords": Vector2i(4, 3), "is_terrain": false, "tile_id": 0, "weight": 2
	},
}

# ─────────────────────────────────────────────────────────────────────────────
# PLANET → BIOME PALETTE
# Each PlanetType lists which biome keys are allowed, and in what weight
# (the weight here multiplies BIOMES[key].weight).
# ─────────────────────────────────────────────────────────────────────────────

const PLANET_BIOME_PALETTE = {
	Global.PlanetType.ARID: {
		"sand":         3,
		"orange_rock":  3,
		"brown_rock":   2,
		"dark_rock":    1,
		"salt_flat":    1,
		"stone":        1,
	},
	Global.PlanetType.DESERT: {
		"sand":         4,
		"orange_rock":  3,
		"brown_rock":   2,
		"salt_flat":    2,
		"light_grass":  1,   # sparse oases
		"steppe":       1,
	},
	Global.PlanetType.OCEANIC: {
		"ocean":        5,
		"shallow_water":3,
		"jungle":       2,
		"dense_forest": 2,
		"grassland":    1,
		"ice":          1,
	},
	Global.PlanetType.VOLCANIC: {
		"dark_rock":    4,
		"ash":          4,
		"orange_rock":  3,
		"brown_rock":   2,
		"stone":        2,
		"sand":         1,
	},
	Global.PlanetType.TERRESTRIAL: {
		"ocean":        3,
		"shallow_water":2,
		"grassland":    3,
		"forest":       3,
		"dense_forest": 2,
		"temperate":    2,
		"shrubland":    2,
		"highland":     1,
		"tundra":       1,
		"sand":         1,
	},
}

# ─────────────────────────────────────────────────────────────────────────────
# ATTRIBUTE MODIFIERS
# These functions adjust the final biome weight table based on planet attributes.
# ─────────────────────────────────────────────────────────────────────────────

## Modifiers applied when has_water == false
const NO_WATER_REMOVE = ["ocean", "shallow_water", "jungle", "dense_forest"]
const NO_WATER_BOOST  = {"sand": 2, "stone": 2, "salt_flat": 2}

## Modifiers applied when has_life == false
const NO_LIFE_REMOVE  = ["grassland", "forest", "dense_forest", "jungle",
						  "light_grass", "shrubland", "temperate", "highland",
						  "tundra", "steppe"]

## Modifiers applied when is_volcanic == true
const VOLCANIC_BOOST  = {"dark_rock": 3, "ash": 3, "orange_rock": 2}
const VOLCANIC_REMOVE = ["ice", "snow", "ocean", "shallow_water"]

## Temperature modifiers
const FROZEN_BOOST    = {"ice": 4, "tundra": 3, "steppe": 2}
const FROZEN_REMOVE   = ["jungle", "dense_forest", "forest", "sand", "orange_rock"]
const HOT_BOOST       = {"sand": 2, "orange_rock": 2, "jungle": 2}
const HOT_REMOVE      = ["ice", "tundra", "steppe"]
const SCORCHING_BOOST = {"sand": 3, "orange_rock": 3, "ash": 2, "salt_flat": 2}
const SCORCHING_REMOVE= ["ice", "tundra", "steppe", "ocean", "shallow_water",
						  "forest", "dense_forest", "jungle"]

## Atmosphere: no atmosphere makes the surface harsher
const NO_ATMO_REMOVE  = ["jungle", "dense_forest"]
const NO_ATMO_BOOST   = {"stone": 2, "dark_rock": 2, "ash": 2}

# ─────────────────────────────────────────────────────────────────────────────
# INIT
# ─────────────────────────────────────────────────────────────────────────────

func _ready():
	pass

func my_init():
	tilemap_rect = tilemap.get_used_rect()
	my_tileset   = tilemap.tile_set
	default_tile = my_tileset.get_source_id(0)

# ─────────────────────────────────────────────────────────────────────────────
# DNA FIELD HELPERS
# ─────────────────────────────────────────────────────────────────────────────

func get_dna(x, y):
	return dna_field[(y - offset) * map_width + x - offset]

func get_dna_old(x, y):
	for dna in dna_field:
		if dna.x == x and dna.y == y:
			return dna
	return null

func change_dna(x, y, new_dna):
	dna_field[(y - offset) * map_width + x - offset].DNA = new_dna

func change_dna_old(x, y, new_dna):
	for dna in dna_field:
		if dna.x == x and dna.y == y:
			dna.DNA == new_dna

# ─────────────────────────────────────────────────────────────────────────────
# SEED MANAGEMENT
# ─────────────────────────────────────────────────────────────────────────────

func reset_seeds():
	my_seeds = []

func create_specific_seed(my_dna):
	tilemap_rect = tilemap.get_used_rect()
	var seed_x = randi() % int(tilemap_rect.size.x) + int(tilemap_rect.position.x)
	var seed_y = randi() % int(tilemap_rect.size.y) + int(tilemap_rect.position.y)
	print(str(seed_x) + ", " + str(seed_y))
	my_seeds.append({'x': seed_x, 'y': seed_y, 'DNA': my_dna, 'energy': 100})

func create_random_seeds(number_of_seeds):
	tilemap_rect = tilemap.get_used_rect()
	for _g_seed in range(number_of_seeds):
		var seed_x = randi() % int(tilemap_rect.size.x) + int(tilemap_rect.position.x)
		var seed_y = randi() % int(tilemap_rect.size.y) + int(tilemap_rect.position.y)
		var my_dna = dna_proto.instantiate()
		my_dna.vegetable = randf()
		my_dna.mineral   = randf()
		my_dna.water     = randf()
		my_dna.red       = randf()
		my_dna.green     = randf()
		my_dna.blue      = randf()
		my_seeds.append({'x': seed_x, 'y': seed_y, 'DNA': my_dna, 'energy': 100})
		change_dna(seed_x, seed_y, my_dna)
		my_dna.print()

# ─────────────────────────────────────────────────────────────────────────────
# PLANET-DRIVEN BIOME SEED GENERATION  ← NEW
# ─────────────────────────────────────────────────────────────────────────────

## Builds a weighted biome table from a PlanetData resource, then spawns
## `number_of_seeds` seeds with DNA matching those biomes.
##
##   planet_data   – a PlanetData resource (see PlanetData.gd)
##   number_of_seeds – total seeds to scatter across the map
##   target_layer  – which TileMapLayer to paint on (defaults to `tilemap`)
func generate_biome_seeds(planet_data: PlanetData,
						   number_of_seeds: int = 60,
						   target_layer: TileMapLayer = null) -> void:

	if target_layer == null:
		target_layer = tilemap

	tilemap_rect = tilemap.get_used_rect()

	# Apply optional map seed
	if planet_data.map_seed >= 0:
		seed(planet_data.map_seed)

	# 1. Build the weighted biome list for this planet type
	var weighted_biomes: Array = _build_weighted_biome_list(planet_data)

	if weighted_biomes.is_empty():
		push_warning("MapGeneratorComponent: no valid biomes for planet type %s" \
					 % Global.PlanetType.keys()[planet_data.planet_type])
		return

	# 2. Spawn seeds
	for _i in range(number_of_seeds):
		var biome_key: String = _pick_weighted_biome(weighted_biomes)
		var biome: Dictionary = BIOMES[biome_key]

		var seed_x = randi() % int(tilemap_rect.size.x) + int(tilemap_rect.position.x)
		var seed_y = randi() % int(tilemap_rect.size.y) + int(tilemap_rect.position.y)

		var my_dna = dna_proto.instantiate()
		my_dna.vegetable       = biome.vegetable + randf_range(-0.05, 0.05)
		my_dna.mineral         = biome.mineral   + randf_range(-0.05, 0.05)
		my_dna.water           = biome.water      + randf_range(-0.05, 0.05)
		my_dna.red             = biome.red
		my_dna.green           = biome.green
		my_dna.blue            = biome.blue
		my_dna.is_terrain      = biome.is_terrain
		my_dna.tile_id         = biome.tile_id
		my_dna.tile_coords     = biome.tile_coords
		my_dna.tile_map_layer  = target_layer

		# Clamp to valid range
		my_dna.vegetable = clampf(my_dna.vegetable, 0.0, 1.0)
		my_dna.mineral   = clampf(my_dna.mineral,   0.0, 1.0)
		my_dna.water     = clampf(my_dna.water,     0.0, 1.0)

		my_seeds.append({'x': seed_x, 'y': seed_y, 'DNA': my_dna, 'energy': 100})
		change_dna(seed_x, seed_y, my_dna)

	print("MapGenerator: spawned %d biome seeds for planet type %s" \
		  % [number_of_seeds, Global.PlanetType.keys()[planet_data.planet_type]])


## Builds a flat weighted list of biome keys, e.g. ["ocean","ocean","sand",...]
func _build_weighted_biome_list(planet_data: PlanetData) -> Array:
	# Start from the planet-type palette
	if not PLANET_BIOME_PALETTE.has(planet_data.planet_type):
		return []

	var weights: Dictionary = {}
	for key in PLANET_BIOME_PALETTE[planet_data.planet_type]:
		var base_w  = BIOMES[key].weight
		var type_w  = PLANET_BIOME_PALETTE[planet_data.planet_type][key]
		weights[key] = base_w * type_w

	# Apply attribute modifiers
	_apply_modifier(weights, planet_data.has_water,       NO_WATER_REMOVE,   NO_WATER_BOOST)
	_apply_modifier(weights, planet_data.has_life,        NO_LIFE_REMOVE,    {})
	_apply_modifier(weights, planet_data.has_atmosphere,  NO_ATMO_REMOVE,    NO_ATMO_BOOST)
	_apply_modifier(weights, planet_data.is_volcanic,     VOLCANIC_REMOVE,   VOLCANIC_BOOST, true)

	# Temperature
	match planet_data.temperature:
		PlanetData.Temperature.FROZEN:
			_apply_modifier(weights, true, FROZEN_REMOVE,    FROZEN_BOOST,    true)
		PlanetData.Temperature.COLD:
			_apply_additive(weights, {"tundra": 1, "steppe": 1, "ice": 1})
		PlanetData.Temperature.HOT:
			_apply_modifier(weights, true, HOT_REMOVE,       HOT_BOOST,       true)
		PlanetData.Temperature.SCORCHING:
			_apply_modifier(weights, true, SCORCHING_REMOVE, SCORCHING_BOOST, true)

	# Water coverage skews ocean weight
	if planet_data.has_water:
		var ocean_bonus = int(planet_data.water_coverage * 6)
		if weights.has("ocean"):
			weights["ocean"] += ocean_bonus
		if weights.has("shallow_water"):
			weights["shallow_water"] += int(planet_data.water_coverage * 3)

	# Fertility skews vegetation weights
	if planet_data.has_life:
		var veg_biomes = ["grassland", "forest", "dense_forest",
						  "jungle", "light_grass", "shrubland", "temperate"]
		for key in veg_biomes:
			if weights.has(key):
				weights[key] += int(planet_data.fertility * 4)

	# Expand into flat list
	var flat_list: Array = []
	for key in weights:
		var w = max(weights[key], 0)
		for _j in range(w):
			flat_list.append(key)

	return flat_list


## Generic modifier: if `flag` is TRUE, removes keys and applies boosts.
## if `flag` is FALSE (i.e. attribute is absent), same logic applies.
func _apply_modifier(weights: Dictionary,
					  flag: bool,
					  removes: Array,
					  boosts: Dictionary,
					  apply_when_true: bool = false) -> void:
	var should_apply = (apply_when_true and flag) or (not apply_when_true and not flag)
	if not should_apply:
		return
	for key in removes:
		weights.erase(key)
	for key in boosts:
		if weights.has(key):
			weights[key] += boosts[key]


func _apply_additive(weights: Dictionary, additions: Dictionary) -> void:
	for key in additions:
		if weights.has(key):
			weights[key] += additions[key]


## Picks one biome key at random from the pre-expanded weighted list.
func _pick_weighted_biome(flat_list: Array) -> String:
	return flat_list[randi() % flat_list.size()]

# ─────────────────────────────────────────────────────────────────────────────
# PROPAGATION  (unchanged from original)
# ─────────────────────────────────────────────────────────────────────────────

func propagate():
	var i = 0
	for s in my_seeds:
		s.energy = s.DNA.initial_energy
		print(str(i) + "/" + str(len(my_seeds)))
		if s.DNA.is_terrain:
			var seed_cells = []
			propage_seed(s, seed_cells)
			tilemap.set_cells_terrain_connect(seed_cells, 0, s.DNA.tile_id)
		else:
			propage_seed(s)
		i += 1

func calculate_delta_energy(my_seed, p_grow_coef = grow_coef):
	var delta_energy = 0
	if my_seed.x - offset < 0:         return 9999
	if my_seed.x - offset >= map_width: return 9999
	if my_seed.y - offset < 0:         return 9999
	if my_seed.y - offset >= map_height: return 9999
	var field_dna = get_dna(my_seed.x, my_seed.y)
	if field_dna == null:
		return 9000
	field_dna = field_dna.DNA
	var my_seed_dna = my_seed.DNA
	delta_energy = p_grow_coef * sqrt(
		pow((my_seed_dna.vegetable * 1.0 - field_dna.vegetable * 1.0), 2) +
		pow((my_seed_dna.mineral   * 1.0 - field_dna.mineral   * 1.0), 2) +
		pow((my_seed_dna.water     * 1.0 - field_dna.water     * 1.0), 2) +
		pow((my_seed_dna.red       * 1.0 - field_dna.red       * 1.0), 2) +
		pow((my_seed_dna.green     * 1.0 - field_dna.green     * 1.0), 2) +
		pow((my_seed_dna.blue      * 1.0 - field_dna.blue      * 1.0), 2)
	)
	if delta_energy == 0:
		return energy_loss_equal
	return delta_energy

func select_next_direction(selected):
	while true:
		if my_grow_type == Grow_type.GROW_4X4:
			var dice4 = randi() % 4
			if !selected.has(dice4):
				return dice4
		if my_grow_type == Grow_type.GROW_8X8:
			var dice8 = randi() % 8
			if !selected.has(dice8):
				return dice8

func propagate_river(s, width, direction, grow,
					 p_variance = 0.25, p_new_direction = 0, p_new_branch = 0):
	if s.DNA.is_terrain:
		var seed_cells = []
		propage_seed_river(s, width, direction, grow,
						   p_variance, p_new_direction, p_new_branch, seed_cells)
		tilemap.set_cells_terrain_connect(seed_cells, 0, s.DNA.tile_id)
	else:
		propage_seed_river(s, width, direction, grow,
						   p_variance, p_new_direction, p_new_branch, null)

func propage_seed_river(my_seed, width, direction, grow,
						p_variance = 0.25, p_new_direction = 0,
						p_new_branch = 0, cells = null):
	var delta_energy = calculate_delta_energy(my_seed, grow)
	if delta_energy == 9999: return true
	if delta_energy == 9000: return true
	var new_energy = my_seed.energy - delta_energy
	if new_energy < 0: return true

	if my_seed.DNA.is_terrain:
		cells.append(Vector2i(my_seed.x, my_seed.y))
	else:
		tilemap.set_cell(Vector2i(my_seed.x, my_seed.y), my_seed.DNA.layer)
	change_dna(my_seed.x, my_seed.y, my_seed.DNA)

	var new_seed = {'x': my_seed.x, 'y': my_seed.y,
					'DNA': my_seed.DNA, 'energy': new_energy}

	var dice = randf()
	if dice < p_variance:
		direction -= 1
	elif dice > (1 - p_variance):
		direction += 1
	if direction < 0: direction = 7
	if direction > 7: direction = 0

	var bonus_energy_left  = 0
	var bonus_energy_right = 0
	dice = randf()
	if dice < p_new_branch:
		if randf() >= 0.5:
			bonus_energy_left  = 50
		else:
			bonus_energy_right = 50

	match direction:
		0:
			new_seed.y -= 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x - 1, 'y': my_seed.y, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, direction, grow, p_variance, 6, 0, cells)
			propage_seed_river({'x': my_seed.x + 1, 'y': my_seed.y, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, direction, grow, p_variance, 2, 0, cells)
		1:
			new_seed.y -= 1; new_seed.x += 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x,     'y': my_seed.y - 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 0, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x + 1, 'y': my_seed.y,     'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 2, grow, p_variance, 0, 0, cells)
		2:
			new_seed.x += 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x, 'y': my_seed.y - 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 0, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x, 'y': my_seed.y + 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 4, grow, p_variance, 0, 0, cells)
		3:
			new_seed.x += 1; new_seed.y += 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x + 1, 'y': my_seed.y,     'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 2, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x,     'y': my_seed.y + 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 4, grow, p_variance, 0, 0, cells)
		4:
			new_seed.y += 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x + 1, 'y': my_seed.y, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 2, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x - 1, 'y': my_seed.y, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 6, grow, p_variance, 0, 0, cells)
		5:
			new_seed.x -= 1; new_seed.y += 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x,     'y': my_seed.y + 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 4, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x - 1, 'y': my_seed.y,     'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 6, grow, p_variance, 0, 0, cells)
		6:
			new_seed.x -= 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x, 'y': my_seed.y + 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 4, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x, 'y': my_seed.y - 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 0, grow, p_variance, 0, 0, cells)
		7:
			new_seed.x -= 1; new_seed.y -= 1
			propage_seed_river(new_seed, width, direction, grow, p_variance, p_new_direction, p_new_branch, cells)
			propage_seed_river({'x': my_seed.x - 1, 'y': my_seed.y,     'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_left},  width, 6, grow, p_variance, 0, 0, cells)
			propage_seed_river({'x': my_seed.x,     'y': my_seed.y - 1, 'DNA': my_seed.DNA, 'energy': width * new_energy + bonus_energy_right}, width, 0, grow, p_variance, 0, 0, cells)

func propage_seed(my_seed, cells = null):
	var delta_energy = calculate_delta_energy(my_seed, grow_coef)
	if delta_energy > my_seed.DNA.max_difference_threshold: return true
	if delta_energy == 9999: return true
	if delta_energy == 9000: return true
	var new_energy = my_seed.energy - delta_energy
	if new_energy < 0: return true

	if my_seed.DNA.is_terrain:
		cells.append(Vector2i(my_seed.x, my_seed.y))
	else:
		my_seed.DNA.tile_map_layer.set_cell(
			Vector2i(my_seed.x, my_seed.y),
			my_seed.DNA.tile_id,
			my_seed.DNA.tile_coords)
	change_dna(my_seed.x, my_seed.y, my_seed.DNA)

	var number_directions = 1
	match my_grow_number:
		Grow_number.DOUBLE:    number_directions = 2
		Grow_number.TRIPLE:    number_directions = 3
		Grow_number.QUADRUPLE: number_directions = 4
		Grow_number.QUINTUPLE: number_directions = 5
		Grow_number.SEXTUPLE:  number_directions = 6
		Grow_number.SEPTUPLE:  number_directions = 7

	var new_seed = {'x': my_seed.x, 'y': my_seed.y,
					'DNA': my_seed.DNA, 'energy': new_energy}
	var direction_found = false

	while !direction_found:
		var selected = []
		for _i in range(number_directions):
			selected.append(select_next_direction(selected))

		for dice in selected:
			var ns = new_seed.duplicate()
			match dice:
				0: ns.y -= 1
				1: ns.y -= 1; ns.x += 1
				2: ns.x += 1
				3: ns.x += 1; ns.y += 1
				4: ns.y += 1
				5: ns.y += 1; ns.x -= 1
				6: ns.x -= 1
				7: ns.y -= 1; ns.x -= 1
			if propage_seed(ns, cells) == true:
				direction_found = true
