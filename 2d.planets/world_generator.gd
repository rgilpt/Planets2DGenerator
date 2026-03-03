extends Node2D

enum PlanetType { ARID, DESERT, OCEANIC, VULCANINC }

@onready var planet: Sprite2D = $Planet
@onready var label: Label = $Label

var planet_colors := {
	PlanetType.ARID:     {"r_start":125, "r_end":220, "g_start":25,  "g_end":150, "b_start":15,  "b_end":100, "noise_range": Color(0.8, 0.7, 0.5, 20)},
	PlanetType.DESERT:   {"r_start":125, "r_end":220, "g_start":100, "g_end":200, "b_start":15,  "b_end":100, "noise_range": Color(1.0, 1.0, 0.6, 30)},
	PlanetType.OCEANIC:  {"r_start":15,  "r_end":100, "g_start":125, "g_end":180, "b_start":140, "b_end":250, "noise_range": Color(0.1, 0.05, 0.1, 50)},
	PlanetType.VULCANINC:{"r_start":150, "r_end":250, "g_start":15,  "g_end":100, "b_start":50,  "b_end":150, "noise_range": Color(0, 0, 0, 10)},
}

@export var texture_size: int = 128
@export var planet_type_enum: PlanetType = PlanetType.ARID
@export var seed_value: float = randf()

# Store current generated texture here for reuse
var final_texture: Texture2D = null

func _ready():
	var t: int = randi() % PlanetType.size()
	_generate_procedural_planet(t, seed_value)
	_apply_texture_to_planet()

func _physics_process(delta: float) -> void:
	if Input.is_action_just_released("ui_accept"):
		recreate_planet()

func  recreate_planet():
	planet_type_enum = randi() % PlanetType.size()
	label.set_text(str(PlanetType.keys()[planet_type_enum]))
	_generate_procedural_planet(planet_type_enum, seed_value)
	_apply_texture_to_planet()

# Generates the procedural planet texture
func _generate_procedural_planet(type: PlanetType, seed: float):
	var image = generate_planet_image(type, seed)
	var error = image.save_png("res://assets/image.png")
	var image_texture = ImageTexture.create_from_image(image)
	final_texture = image_texture
	pass

# Create and build Image with pixel buffer
func generate_planet_image(_type: PlanetType, _seed: float) -> Image:
	var img := Image.new()
	img = img.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	
	# Get color configuration for this planet type
	var config = planet_colors[_type]
	var r_base := randi_range(config.r_start, config.r_end) / 255.0
	var g_base := randi_range(config.g_start, config.g_end) / 255.0
	var b_base := randi_range(config.b_start, config.b_end) / 255.0
	
	# Generate pseudo-noise using simplex-like pattern with sine waves + random seeds
	for y in range(texture_size):
		for x in range(texture_size):
			
			# Normalize pixel coordinates to [0,1] for better frequency control
			var nx := float(x) / texture_size * 2 - 1.0
			var ny := float(y) / texture_size * 2 - 1.0
			
			# Noise function combining sin/cos + random seeds
			var noise_val := sin(nx * 0.5 + _seed + randf() * PI) + cos(ny * 0.5 + _seed)
			noise_val = clamp(noise_val, -1.0, 1.0)
			
			# Apply noise variation to base color (using RGB channels from config)
			var r_var := float(config.r_start) / 255.0 + noise_val * randf() * 0.3
			var g_var := float(config.g_start) / 255.0 + noise_val * randf() * 0.3
			var b_var := float(config.b_start) / 255.0 + noise_val * randf() * 0.3
			
			# Add base color to variation
			r_var = clamp(r_var + r_base, 0.0, 1.0)
			g_var = clamp(g_var + g_base, 0.0, 1.0)
			b_var = clamp(b_var + b_base, 0.0, 1.0)
			
			#Make circular
			var center = texture_size/2
			var radius = center-2
			var c_x = x - center
			var c_y = y - center
			var p_radius = sqrt(c_x*c_x + c_y*c_y)
			var alpha_p = 0.0
			if p_radius < radius:
				alpha_p = 1.0
			
			# Set the pixel color directly (RGBA format handled internally by Godot)
			var this_color = Color(r_var, g_var, b_var, alpha_p)
			img.set_pixel(x, y, this_color)
	
	return img

# Helper to apply texture to Sprite2D node (or 3D mesh if needed)
func _apply_texture_to_planet():
	if planet != null and final_texture != null:
		planet.texture = final_texture
	else:
		print("Sprite2D node or final_texture not found")

# Helper to regenerate with new planet type (e.g. for level selection)
func set_planet_type(new_type_enum: PlanetType):
	_generate_procedural_planet(new_type_enum, seed_value)
	_apply_texture_to_planet()
