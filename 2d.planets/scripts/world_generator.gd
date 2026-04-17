extends Node2D

enum PlanetType { ARID, DESERT, OCEANIC, VOLCANIC, TERRESTRIAL }

@onready var planet: Sprite2D = $Planet
@onready var label: Label = $Label

var planet_colors := {
	PlanetType.ARID: {
		"land_colors": [Color(0.396, 0.396, 0.396, 1.0), Color(0.337, 0.337, 0.337, 1.0)],
		"water_colors": [Color(0.231, 0.231, 0.231, 1.0), Color(0.145, 0.145, 0.145, 1.0)],
		"noise_threshold": 0.8,
		"highland_threshold": 0.2  
	},
	PlanetType.DESERT: {
		"land_colors": [Color(0.8, 0.7, 0.5), Color(0.6, 0.5, 0.3)],
		"water_colors": [Color(0.391, 0.316, 0.078, 1.0), Color(0.297, 0.218, 0.058, 1.0)],
		"noise_threshold": 0.3,
		"highland_threshold": 0.65
	},
	PlanetType.OCEANIC: {
		"land_colors": [Color(0.3, 0.4, 0.2), Color(0.2, 0.3, 0.1)],
		"water_colors": [Color(0.1, 0.2, 0.6), Color(0.05, 0.1, 0.5)],
		"noise_threshold": 0.8,
		"highland_threshold": 0.1
	},
	PlanetType.VOLCANIC: {
		"land_colors": [Color(0.4, 0.2, 0.2), Color(0.2, 0.1, 0.1)],
		"water_colors": [Color(0.951, 0.589, 0.462, 1.0), Color(0.798, 0.406, 0.274, 1.0)],
		"noise_threshold": 0.35,
		"highland_threshold": 0.6
	},
	PlanetType.TERRESTRIAL: {
		"land_colors": [Color(0.615, 0.533, 0.181, 1.0), Color(0.2, 0.4, 0.15)],
		"water_colors": [Color(0.1, 0.3, 0.6), Color(0.05, 0.2, 0.5)],
		"noise_threshold": 0.7,
		"highland_threshold": 0.95
	},
}

@export var texture_size: int = 256
@export var planet_type_enum: PlanetType = PlanetType.TERRESTRIAL
@export var seed_value: float = randf()

@export var show_noise_preview: bool = false

var final_texture: Texture2D = null
var noise_image: Image = null

var base_freq := 6.0
var mid_freq := 12.0
var fine_freq := 40.0

func _ready():
	_generate_procedural_planet()
	_apply_texture_to_planet()

func _physics_process(delta: float) -> void:
	if Input.is_action_just_released("ui_accept"):
		recreate_planet()

func recreate_planet():
	base_freq = randf_range(2.0, 6.0)
	mid_freq = randf_range(6.0, 12.0)
	fine_freq = randf_range(10.0, 40.0)
	
	planet_type_enum = randi() % PlanetType.size()
	seed_value = randf()
	label.set_text(str(PlanetType.keys()[planet_type_enum]))
	_generate_procedural_planet()
	_apply_texture_to_planet()

# Generates the procedural planet texture with continents
func _generate_procedural_planet():
	var image = generate_planet_image(planet_type_enum, seed_value)
	final_texture = ImageTexture.create_from_image(image)

# Create continent blobs using layered noise
func generate_planet_image(_type: PlanetType, _seed: float) -> Image:
	var img := Image.new()
	img = img.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	
	var config = planet_colors[_type]
	var center = texture_size / 2.0
	var radius = (texture_size - 2) / 2.0
	
	# Generate noise mask first
	var noise_buffer := Array()
	for a in range(texture_size * texture_size):
		noise_buffer.append(0.0)
	
	# Generate layered noise for continents
	for y in range(texture_size):
		for x in range(texture_size):
			var idx = y * texture_size + x
			
			# Normalize coordinates to center around origin
			var nx = float(x - center) / center
			var ny = float(y - center) / center
			
			# Layer 1: Base continent formation (low frequency)
			
			var base_noise := generate_continents_noise(nx, ny, base_freq, _seed)
			
			# Layer 2: Medium detail (medium frequency)
			
			var mid_noise := generate_continents_noise(nx, ny, mid_freq, _seed + 1.0) * 0.5
			
			# Layer 3: Fine detail (high frequency)
			
			var fine_noise := generate_continents_noise(nx, ny, fine_freq, _seed + 2.0) * 0.25
			
			# Combine all layers
			var total_noise := base_noise + mid_noise + fine_noise
			total_noise = clamp(total_noise, -1.0, 1.0)
			
			# Normalize to 0-1 range
			total_noise = (total_noise + 1.0) / 2.0
			
			noise_buffer[idx] = total_noise
	
	# Apply noise values to image with continent masking
	for y in range(texture_size):
		for x in range(texture_size):
			var idx = y * texture_size + x
			var noise_value = noise_buffer[idx]
			
			# Calculate distance from center for circular mask
			var c_x = float(x - center)
			var c_y = float(y - center)
			var dist := sqrt(c_x * c_x + c_y * c_y)
			
			# Circular planet mask with smooth edges
			var edge_smooth := 10.0
			var alpha := 1.0
			if dist > radius - edge_smooth:
				alpha = 1.0 - smoothstep(0.0, edge_smooth, dist - (radius - edge_smooth))
			
			# Determine land/water based on noise threshold
			if noise_value > config.noise_threshold:
				# Land pixel - use elevation to determine land type
				var land_color := get_land_color(noise_value, config)
				var pixel_color := Color(land_color.r, land_color.g, land_color.b, alpha)
				img.set_pixel(x, y, pixel_color)
			else:
				# Water pixel
				var water_color := get_water_color(noise_value, config)
				var pixel_color := Color(water_color.r, water_color.g, water_color.b, alpha)
				img.set_pixel(x, y, pixel_color)
	
	return img

# Simple noise function for continent generation (improved sine-based)
func generate_continents_noise(nx: float, ny: float, frequency: float, seed: float) -> float:
	# Combine multiple sine waves with varying frequencies
	var value := 0.0
	
	# Primary noise component
	value += sin(nx * frequency + seed) * 0.5
	value += sin(ny * frequency + seed) * 0.5
	
	# Secondary orthogonal noise
	value += sin((nx + ny) * frequency * 0.7 + seed) * 0.3
	
	# Tertiary diagonal noise
	value += sin((nx - ny) * frequency * 0.7 + seed) * 0.3
	
	# Add some randomness per pixel for more organic look
	value += sin(nx * frequency * 3.0 + ny * frequency * 2.0 + seed * 3.14) * 0.1
	
	return value

# Get land color based on elevation
func get_land_color(noise_value: float, config: Dictionary) -> Color:
	var land_colors = config.land_colors
	
	# Simple interpolation between lowland and highland colors
	var t := 0.0
	if noise_value > config.highland_threshold:
		t = clamp((noise_value - config.noise_threshold) / (config.highland_threshold - config.noise_threshold), 0.0, 1.0)
		t = pow(t, 1.5)  # Non-linear for smoother transition
		return land_colors[1]
	else:
		t = clamp((noise_value - config.noise_threshold) / (config.highland_threshold - config.noise_threshold), 0.0, 1.0)
		t = pow(t, 1.5)
		return land_colors[0].lerp(land_colors[1], t)

# Get water color based on depth
func get_water_color(noise_value: float, config: Dictionary) -> Color:
	var water_colors = config.water_colors
	
	# Shallow to deep water
	var t = clamp(noise_value / config.noise_threshold, 0.0, 1.0)
	t = pow(t, 2.0)  # More deep water variation
	return water_colors[0].lerp(water_colors[1], t)

# Smoothstep function for smooth transitions
func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var x_norm = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return x_norm * x_norm * (3.0 - 2.0 * x_norm)

# Apply texture to planet sprite
func _apply_texture_to_planet():
	if planet != null and final_texture != null:
		planet.texture = final_texture
	else:
		print("Sprite2D node or final_texture not found")

# Set planet type
func set_planet_type(new_type_enum: PlanetType):
	planet_type_enum = new_type_enum
	_generate_procedural_planet()
	_apply_texture_to_planet()

# Debug: Show noise values as grayscale
func generate_noise_preview_image(_type: PlanetType, _seed: float) -> Image:
	var img := Image.new()
	img = img.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	
	for y in range(texture_size):
		for x in range(texture_size):
			var center = texture_size / 2.0
			var radius = (texture_size - 2) / 2.0
			
			var c_x = float(x - center)
			var c_y = float(y - center)
			var dist := sqrt(c_x * c_x + c_y * c_y)
			
			if dist < radius:
				var nx = float(x - center) / center
				var ny  = float(y - center) / center
				var noise := generate_continents_noise(nx, ny, 2.0, _seed)
				var value := (noise + 1.0) / 2.0
				img.set_pixel(x, y, Color(value, value, value, 1.0))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 1.0))
	
	return img
