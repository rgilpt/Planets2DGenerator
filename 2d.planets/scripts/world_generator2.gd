extends Node2D

enum PlanetType { ARID, DESERT, OCEANIC, VOLCANIC, TERRESTRIAL }

@onready var planet: Sprite2D = $Planet
@onready var label: Label = $Label

# Each planet type defines multi-stop color gradients:
# land_colors: array of Colors from lowest to highest elevation
# water_colors: array of Colors from shallow to deep
# noise_threshold: below this = water, above = land
# highland_threshold: not used for interpolation anymore, kept for compatibility
# has_poles: whether to apply polar ice caps
# pole_start: latitude (0-1) where ice begins blending in
# pole_end: latitude (0-1) where ice is fully white

var planet_colors := {
	PlanetType.ARID: {
		"land_colors": [
			Color(0.30, 0.28, 0.25),
			Color(0.40, 0.38, 0.35),
			Color(0.50, 0.47, 0.42),
		],
		"water_colors": [
			Color(0.18, 0.18, 0.18),
			Color(0.25, 0.25, 0.25),
		],
		"noise_threshold": 0.75,
		"has_poles": false,
		"pole_start": 0.8,
		"pole_end": 0.95,
	},
	PlanetType.DESERT: {
		"land_colors": [
			Color(0.60, 0.50, 0.30),
			Color(0.75, 0.62, 0.38),
			Color(0.88, 0.78, 0.55),
			Color(0.95, 0.92, 0.80),
		],
		"water_colors": [
			Color(0.35, 0.27, 0.07),
			Color(0.45, 0.35, 0.10),
		],
		"noise_threshold": 0.30,
		"has_poles": false,
		"pole_start": 0.75,
		"pole_end": 0.92,
	},
	PlanetType.OCEANIC: {
		"land_colors": [
			Color(0.25, 0.42, 0.18),
			Color(0.30, 0.48, 0.22),
			Color(0.55, 0.52, 0.38),
		],
		"water_colors": [
			Color(0.05, 0.12, 0.55),
			Color(0.08, 0.20, 0.65),
			Color(0.12, 0.30, 0.72),
		],
		"noise_threshold": 0.78,
		"has_poles": true,
		"pole_start": 0.70,
		"pole_end": 0.88,
	},
	PlanetType.VOLCANIC: {
		"land_colors": [
			Color(0.12, 0.05, 0.05),
			Color(0.25, 0.10, 0.08),
			Color(0.40, 0.18, 0.10),
			Color(0.90, 0.45, 0.10),
		],
		"water_colors": [
			Color(0.85, 0.35, 0.10),
			Color(0.95, 0.55, 0.20),
		],
		"noise_threshold": 0.35,
		"has_poles": false,
		"pole_start": 0.8,
		"pole_end": 0.95,
	},
	PlanetType.TERRESTRIAL: {
		"land_colors": [
			Color(0.15, 0.45, 0.15),  # Lowland green
			Color(0.22, 0.55, 0.18),  # Lush green
			Color(0.50, 0.52, 0.32),  # Mixed / savanna
			Color(0.72, 0.68, 0.52),  # Highland / dry
			Color(0.88, 0.88, 0.88),  # Snow peaks
			Color(0.96, 0.97, 1.00),  # Full snow
		],
		"water_colors": [
			Color(0.04, 0.12, 0.45),  # Deep ocean
			Color(0.06, 0.20, 0.58),  # Mid ocean
			Color(0.10, 0.32, 0.68),  # Shallow ocean
		],
		"noise_threshold": 0.45,
		"has_poles": true,
		"pole_start": 0.62,
		"pole_end": 0.82,
	},
}

@export var texture_size: int = 256
@export var planet_type_enum: PlanetType = PlanetType.TERRESTRIAL
@export var seed_value: float = randf()

var final_texture: Texture2D = null

var base_freq := 6.0
var mid_freq := 12.0
var fine_freq := 40.0

func _ready():
	_generate_procedural_planet()
	_apply_texture_to_planet()

func _physics_process(_delta: float) -> void:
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

func _generate_procedural_planet():
	var image = generate_planet_image(planet_type_enum, seed_value)
	final_texture = ImageTexture.create_from_image(image)

func generate_planet_image(_type: PlanetType, _seed: float) -> Image:
	var img := Image.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)

	var config = planet_colors[_type]
	var center = texture_size / 2.0
	var radius = (texture_size - 2) / 2.0

	# Build noise buffer
	var noise_buffer := PackedFloat32Array()
	noise_buffer.resize(texture_size * texture_size)

	for y in range(texture_size):
		for x in range(texture_size):
			var nx = float(x - center) / center
			var ny = float(y - center) / center

			var base_noise := generate_continents_noise(nx, ny, base_freq, _seed)
			var mid_noise  := generate_continents_noise(nx, ny, mid_freq,  _seed + 1.0) * 0.5
			var fine_noise := generate_continents_noise(nx, ny, fine_freq, _seed + 2.0) * 0.25

			var total_noise = clamp(base_noise + mid_noise + fine_noise, -1.0, 1.0)
			total_noise = (total_noise + 1.0) / 2.0
			noise_buffer[y * texture_size + x] = total_noise

	# Write pixels
	for y in range(texture_size):
		for x in range(texture_size):
			var noise_value = noise_buffer[y * texture_size + x]

			var c_x = float(x - center)
			var c_y = float(y - center)
			var dist := sqrt(c_x * c_x + c_y * c_y)

			# Discard outside circle
			if dist > radius:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue

			# Smooth planet edge
			var edge_smooth := 10.0
			var alpha := 1.0
			if dist > radius - edge_smooth:
				alpha = 1.0 - smoothstep(0.0, edge_smooth, dist - (radius - edge_smooth))

			# Land or water color via multi-stop gradient
			var pixel_color: Color
			if noise_value > config.noise_threshold:
				pixel_color = sample_gradient(config.land_colors, noise_value, config.noise_threshold, 1.0)
			else:
				pixel_color = sample_gradient(config.water_colors, noise_value, 0.0, config.noise_threshold)

			# Polar ice caps
			if config.has_poles:
				var ny_norm = abs(float(y - center) / center)  # 0 at equator, 1 at poles
				var ice_blend := smoothstep(config.pole_start, config.pole_end, ny_norm)
				if ice_blend > 0.0:
					var ice_color := Color(0.90, 0.94, 1.00)
					pixel_color = pixel_color.lerp(ice_color, ice_blend)

			img.set_pixel(x, y, Color(pixel_color.r, pixel_color.g, pixel_color.b, alpha))

	return img

# Sample a multi-stop gradient given a value within [range_min, range_max]
func sample_gradient(colors: Array, value: float, range_min: float, range_max: float) -> Color:
	var t = clamp((value - range_min) / (range_max - range_min), 0.0, 1.0)
	var num_segments := colors.size() - 1
	var scaled = t * num_segments
	var index = min(int(scaled), num_segments - 1)
	var frac = scaled - index
	return colors[index].lerp(colors[index + 1], frac)

func generate_continents_noise(nx: float, ny: float, frequency: float, seed: float) -> float:
	var value := 0.0
	value += sin(nx * frequency + seed) * 0.5
	value += sin(ny * frequency + seed) * 0.5
	value += sin((nx + ny) * frequency * 0.7 + seed) * 0.3
	value += sin((nx - ny) * frequency * 0.7 + seed) * 0.3
	value += sin(nx * frequency * 3.0 + ny * frequency * 2.0 + seed * 3.14) * 0.1
	return value

func get_land_color(noise_value: float, config: Dictionary) -> Color:
	return sample_gradient(config.land_colors, noise_value, config.noise_threshold, 1.0)

func get_water_color(noise_value: float, config: Dictionary) -> Color:
	return sample_gradient(config.water_colors, noise_value, 0.0, config.noise_threshold)

func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var x_norm = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return x_norm * x_norm * (3.0 - 2.0 * x_norm)

func _apply_texture_to_planet():
	if planet != null and final_texture != null:
		planet.texture = final_texture
	else:
		print("Sprite2D node or final_texture not found")

func set_planet_type(new_type_enum: PlanetType):
	planet_type_enum = new_type_enum
	_generate_procedural_planet()
	_apply_texture_to_planet()
