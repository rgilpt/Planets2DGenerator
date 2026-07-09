extends Node2D



@onready var planet: Sprite2D = $Planet
@onready var label: Label = $Label

# Lighting settings (tweak these to taste)
const LIGHT_DIR       := Vector3(0.6, -0.4, 0.8)   # Direction the light comes from (will be normalized)
const AMBIENT         := 0.18                        # Minimum brightness on the dark side
const DIFFUSE_STR     := 0.72                        # Strength of the directional light
const SPECULAR_STR    := 0.45                        # Specular highlight intensity
const SPECULAR_POW    := 18.0                        # Specular sharpness (higher = tighter)
const LIMB_STR        := 0.55                        # How dark the edge falloff gets
const ATMO_STR        := 0.30                        # Atmosphere rim glow intensity

var planet_colors := {
	Global.PlanetType.ARID: {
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
		"pole_start": 0.80,
		"pole_end":   0.95,
		"atmo_color": Color(0.80, 0.70, 0.50),
	},
	Global.PlanetType.DESERT: {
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
		"pole_end":   0.92,
		"atmo_color": Color(0.90, 0.75, 0.40),
	},
	Global.PlanetType.OCEANIC: {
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
		"pole_end":   0.88,
		"atmo_color": Color(0.40, 0.65, 1.00),
	},
	Global.PlanetType.VOLCANIC: {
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
		"pole_start": 0.80,
		"pole_end":   0.95,
		"atmo_color": Color(1.00, 0.45, 0.10),
	},
	Global.PlanetType.TERRESTRIAL: {
		"land_colors": [
			Color(0.15, 0.45, 0.15),
			Color(0.22, 0.55, 0.18),
			Color(0.50, 0.52, 0.32),
			Color(0.72, 0.68, 0.52),
			Color(0.88, 0.88, 0.88),
			Color(0.96, 0.97, 1.00),
		],
		"water_colors": [
			Color(0.04, 0.12, 0.45),
			Color(0.06, 0.20, 0.58),
			Color(0.10, 0.32, 0.68),
		],
		"noise_threshold": 0.45,
		"has_poles": true,
		"pole_start": 0.62,
		"pole_end":   0.82,
		"atmo_color": Color(0.45, 0.70, 1.00),
	},
	Global.PlanetType.FROZEN: {
		"land_colors": [
			Color(0.72, 0.80, 0.90),  # grey-blue ice
			Color(0.84, 0.91, 0.97),  # pale ice
			Color(0.95, 0.97, 1.00),  # bright white
		],
		"water_colors": [
			Color(0.28, 0.42, 0.62),  # deep frozen ocean
			Color(0.42, 0.58, 0.78),  # lighter frozen blue
		],
		"noise_threshold": 0.30,  # 70 % ice surface, 30 % frozen ocean
		"has_poles": true,
		"pole_start": 0.38,        # poles begin early
		"pole_end":   0.54,        # aggressive ice cap coverage
		"atmo_color": Color(0.68, 0.88, 1.00),
	},
}

# ── Gas giant band palettes ───────────────────────────────────────────────────
# Palette selected by seed: index = int(seed * 999) % 3
const _GAS_GIANT_PALETTES := [
	# 0 — Jovian (Jupiter-like): browns, oranges, creams
	{
		"band_colors": [
			Color(0.55, 0.35, 0.20),  # dark brown
			Color(0.78, 0.60, 0.40),  # tan
			Color(0.92, 0.85, 0.72),  # cream
			Color(0.70, 0.45, 0.28),  # rust
			Color(0.88, 0.75, 0.55),  # pale orange
		],
		"storm_color": Color(0.72, 0.18, 0.08),   # red-brown storm
		"atmo_color":  Color(0.85, 0.65, 0.45),
	},
	# 1 — Cerulean (Neptune-like): deep blues, cyan
	{
		"band_colors": [
			Color(0.04, 0.14, 0.58),  # deep blue
			Color(0.10, 0.35, 0.75),  # medium blue
			Color(0.20, 0.55, 0.88),  # cornflower
			Color(0.45, 0.78, 0.95),  # pale cyan
			Color(0.12, 0.42, 0.80),  # cerulean
		],
		"storm_color": Color(0.80, 0.90, 1.00),   # white storm
		"atmo_color":  Color(0.40, 0.70, 1.00),
	},
	# 2 — Saturnine (Saturn-like): gold, cream, warm beige
	{
		"band_colors": [
			Color(0.72, 0.60, 0.38),  # golden tan
			Color(0.88, 0.80, 0.62),  # pale gold
			Color(0.94, 0.90, 0.76),  # cream
			Color(0.65, 0.52, 0.30),  # amber
			Color(0.80, 0.70, 0.50),  # warm beige
		],
		"storm_color": Color(0.95, 0.82, 0.50),   # golden storm
		"atmo_color":  Color(0.90, 0.82, 0.62),
	},
]

@export var texture_size: int = 128
@export var planet_type_enum: Global.PlanetType = Global.PlanetType.TERRESTRIAL
@export var seed_value: float = randf()

var final_texture: Texture2D = null

var base_freq := 6.0
var mid_freq  := 12.0
var fine_freq := 40.0

var planet_width := 12.742
const MAX_WIDTH = 10
const MIN_WIDTH = 0.5
func _ready():
	base_freq        = randf_range(2.0, 6.0)
	mid_freq         = randf_range(6.0, 12.0)
	fine_freq        = randf_range(10.0, 40.0)
	planet_type_enum = randi() % Global.PlanetType.size()
	#seed_value       = randf()
	_generate_procedural_planet()
	_apply_texture_to_planet()
	_generate_planet_width()

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_released("ui_accept"):
		recreate_planet()

func recreate_planet():
	base_freq        = randf_range(2.0, 6.0)
	mid_freq         = randf_range(6.0, 12.0)
	fine_freq        = randf_range(10.0, 40.0)
	planet_type_enum = randi() % Global.PlanetType.size()
	seed_value       = randf()
	label.set_text(str(Global.PlanetType.keys()[planet_type_enum]))
	_generate_procedural_planet()
	_apply_texture_to_planet()
	_generate_planet_width()

func _generate_procedural_planet():
	var image = generate_planet_image(planet_type_enum, seed_value)
	final_texture = ImageTexture.create_from_image(image)

func _generate_planet_width():
	if planet_type_enum == Global.PlanetType.GAS_GIANT:
		planet_width = randf_range(18.0, 35.0)
	else:
		planet_width = randf_range(MIN_WIDTH, MAX_WIDTH)

func generate_planet_image(_type: Global.PlanetType, _seed: float) -> Image:
	if _type == Global.PlanetType.GAS_GIANT:
		return _generate_gas_giant_image(_seed)
	var img    := Image.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var config  = planet_colors[_type]
	var center  = texture_size / 2.0
	var radius  = (texture_size - 2) / 2.0

	# Precompute normalised light direction
	var light := LIGHT_DIR.normalized()

	# ── Noise buffer ──────────────────────────────────────────────────────────
	var noise_buffer := PackedFloat32Array()
	noise_buffer.resize(texture_size * texture_size)

	for y in range(texture_size):
		for x in range(texture_size):
			var nx = float(x - center) / center
			var ny = float(y - center) / center

			var n0 := generate_continents_noise(nx, ny, base_freq, _seed)
			var n1 := generate_continents_noise(nx, ny, mid_freq,  _seed + 1.0) * 0.50
			var n2 := generate_continents_noise(nx, ny, fine_freq, _seed + 2.0) * 0.25

			var v = clamp(n0 + n1 + n2, -1.0, 1.0)
			noise_buffer[y * texture_size + x] = (v + 1.0) / 2.0

	# ── Pixel pass ────────────────────────────────────────────────────────────
	for y in range(texture_size):
		for x in range(texture_size):
			var cx   = float(x - center)
			var cy   = float(y - center)
			var dist = sqrt(cx * cx + cy * cy)

			if dist > radius:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue

			# Alpha fade at the very rim
			var edge_smooth := 8.0
			var alpha := 1.0
			if dist > radius - edge_smooth:
				alpha = 1.0 - smoothstep(0.0, edge_smooth, dist - (radius - edge_smooth))

			# ── Sphere normal from UV ──────────────────────────────────────
			# snx, sny in [-1, 1]; derive snz so the normal has unit length
			var snx = cx / radius
			var sny = cy / radius
			var snz  := sqrt(max(1.0 - snx * snx - sny * sny, 0.0))
			var normal := Vector3(snx, sny, snz).normalized()

			# ── Base surface colour ───────────────────────────────────────
			var noise_value = noise_buffer[y * texture_size + x]
			var surface_color: Color
			if noise_value > config.noise_threshold:
				surface_color = sample_gradient(config.land_colors,  noise_value, config.noise_threshold, 1.0)
			else:
				surface_color = sample_gradient(config.water_colors, noise_value, 0.0, config.noise_threshold)

			# ── Polar ice caps ────────────────────────────────────────────
			if config.has_poles:
				var pole_t    = abs(sny)
				var ice_blend := smoothstep(config.pole_start, config.pole_end, pole_t)
				if ice_blend > 0.0:
					surface_color = surface_color.lerp(Color(0.90, 0.94, 1.00), ice_blend)

			# ── Diffuse lighting ──────────────────────────────────────────
			var diffuse  = max(normal.dot(light), 0.0)
			var lighting = AMBIENT + diffuse * DIFFUSE_STR

			# ── Specular highlight ────────────────────────────────────────
			var reflect  := (2.0 * normal.dot(light) * normal - light).normalized()
			var specular := pow(max(reflect.dot(Vector3(0, 0, 1)), 0.0), SPECULAR_POW) * SPECULAR_STR

			# ── Limb darkening ────────────────────────────────────────────
			# snz is 1 at sphere centre, 0 at silhouette edge
			var limb_factor = lerp(1.0 - LIMB_STR, 1.0, smoothstep(0.0, 0.5, snz))

			# ── Combine ───────────────────────────────────────────────────
			var r = surface_color.r * lighting * limb_factor + specular
			var g = surface_color.g * lighting * limb_factor + specular
			var b = surface_color.b * lighting * limb_factor + specular

			# ── Atmosphere rim glow ───────────────────────────────────────
			var rim = (1.0 - snz) * max(normal.dot(light) + 0.5, 0.0)
			var ac   = config.atmo_color
			r += ac.r * rim * ATMO_STR
			g += ac.g * rim * ATMO_STR
			b += ac.b * rim * ATMO_STR

			img.set_pixel(x, y, Color(clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1), alpha))

	return img

# ── Gas giant renderer ───────────────────────────────────────────────────────

func _generate_gas_giant_image(_seed: float) -> Image:
	var img     := Image.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var palette  = _GAS_GIANT_PALETTES[int(_seed * 999.0) % _GAS_GIANT_PALETTES.size()]
	var center   = texture_size / 2.0
	var radius   = (texture_size - 2) / 2.0
	var light   := LIGHT_DIR.normalized()

	# Storm position and size (seeded, in sphere UV space)
	var storm_snx := sin(_seed * 7.31) * 0.30
	var storm_sny := sin(_seed * 3.73) * 0.45
	var storm_rad := 0.10 + fmod(_seed * 0.37, 0.10)

	# Band frequency — 2.5 to 5 complete sine periods across the sphere height
	var band_freq := 2.5 + fmod(_seed * 6.17, 2.5)

	for y in range(texture_size):
		for x in range(texture_size):
			var cx    := float(x - center)
			var cy    := float(y - center)
			var dist  := sqrt(cx * cx + cy * cy)

			if dist > radius:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue

			var edge_smooth := 8.0
			var alpha := 1.0
			if dist > radius - edge_smooth:
				alpha = 1.0 - smoothstep(0.0, edge_smooth, dist - (radius - edge_smooth))

			var snx = cx / radius
			var sny = cy / radius
			var snz := sqrt(max(1.0 - snx * snx - sny * sny, 0.0))
			var normal := Vector3(snx, sny, snz).normalized()

			# Warp the Y coordinate with low-frequency turbulence for wavy bands
			var turb := generate_continents_noise(snx, sny, 2.0, _seed) * 0.10
			var band_y = sny + turb

			# Band value [0..1] from sine wave along Y
			var band_v := (sin(band_y * PI * band_freq) + 1.0) * 0.5

			# Sample colour from palette gradient
			var colors : Array = palette["band_colors"]
			var t      := band_v * (colors.size() - 1)
			var ci     = min(int(t), colors.size() - 2)
			var surface_color: Color = (colors[ci] as Color).lerp(colors[ci + 1] as Color, t - float(ci))

			# Storm spot — smooth oval blend
			var sdx = snx - storm_snx
			var sdy = sny - storm_sny
			var storm_dist := sqrt(sdx * sdx + sdy * sdy)
			var storm_blend := 1.0 - smoothstep(storm_rad * 0.5, storm_rad, storm_dist)
			if storm_blend > 0.0:
				surface_color = surface_color.lerp(palette["storm_color"] as Color, storm_blend * 0.85)

			# Lighting (same pipeline as rocky planets)
			var diffuse     = max(normal.dot(light), 0.0)
			var lighting    = AMBIENT + diffuse * DIFFUSE_STR
			var reflect     := (2.0 * normal.dot(light) * normal - light).normalized()
			var specular    := pow(max(reflect.dot(Vector3(0, 0, 1)), 0.0), SPECULAR_POW) * SPECULAR_STR * 0.25
			var limb_factor = lerp(1.0 - LIMB_STR, 1.0, smoothstep(0.0, 0.5, snz))

			var r = surface_color.r * lighting * limb_factor + specular
			var g = surface_color.g * lighting * limb_factor + specular
			var b = surface_color.b * lighting * limb_factor + specular

			# Atmosphere rim (gas giants have a pronounced glow)
			var rim = (1.0 - snz) * max(normal.dot(light) + 0.5, 0.0)
			var ac  := palette["atmo_color"] as Color
			r += ac.r * rim * ATMO_STR * 1.6
			g += ac.g * rim * ATMO_STR * 1.6
			b += ac.b * rim * ATMO_STR * 1.6

			img.set_pixel(x, y, Color(clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1), alpha))

	return img


# ── Helpers ───────────────────────────────────────────────────────────────────

func sample_gradient(colors: Array, value: float, range_min: float, range_max: float) -> Color:
	var t            = clamp((value - range_min) / (range_max - range_min), 0.0, 1.0)
	var num_segments := colors.size() - 1
	var scaled       = t * num_segments
	var index        = min(int(scaled), num_segments - 1)
	return colors[index].lerp(colors[index + 1], scaled - index)

func generate_continents_noise(nx: float, ny: float, frequency: float, seed: float) -> float:
	var v := 0.0
	v += sin(nx * frequency + seed) * 0.50
	v += sin(ny * frequency + seed) * 0.50
	v += sin((nx + ny) * frequency * 0.7 + seed) * 0.30
	v += sin((nx - ny) * frequency * 0.7 + seed) * 0.30
	v += sin(nx * frequency * 3.0 + ny * frequency * 2.0 + seed * 3.14159) * 0.10
	return v

func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _apply_texture_to_planet():
	if planet != null and final_texture != null:
		planet.texture = final_texture
	else:
		print("Sprite2D node or final_texture not found")

func set_planet_type(new_type_enum: Global.PlanetType):
	planet_type_enum = new_type_enum
	_generate_planet_width()
	_generate_procedural_planet()
	_apply_texture_to_planet()
