extends Node2D

enum StarType { BLUE, WHITE, YELLOW, ORANGE, RED }

@onready var star: Sprite2D = $Star
@onready var label: Label = $Label

const STAR_PROFILES := {
	StarType.BLUE: {
		"core_color":      Color(0.7, 0.8, 1.0),
		"mid_color":       Color(0.3, 0.5, 1.0),
		"outer_color":     Color(0.1, 0.2, 0.8),
		"glow_color":      Color(0.2, 0.4, 1.0),
		"glow_radius":     1.40,
		"core_radius":     0.30,
		"surface_freq":    18.0,
		"brightness":      1.2,
	},
	StarType.WHITE: {
		"core_color":      Color(1.0, 1.0, 1.0),
		"mid_color":       Color(0.9, 0.92, 1.0),
		"outer_color":     Color(0.7, 0.75, 0.9),
		"glow_color":      Color(0.85, 0.88, 1.0),
		"glow_radius":     1.35,
		"core_radius":     0.35,
		"surface_freq":    20.0,
		"brightness":      1.1,
	},
	StarType.YELLOW: {
		"core_color":      Color(1.0, 0.97, 0.7),
		"mid_color":       Color(1.0, 0.85, 0.3),
		"outer_color":     Color(0.9, 0.6, 0.1),
		"glow_color":      Color(1.0, 0.8, 0.2),
		"glow_radius":     1.30,
		"core_radius":     0.40,
		"surface_freq":    16.0,
		"brightness":      1.0,
	},
	StarType.ORANGE: {
		"core_color":      Color(1.0, 0.7, 0.3),
		"mid_color":       Color(0.9, 0.45, 0.1),
		"outer_color":     Color(0.7, 0.25, 0.05),
		"glow_color":      Color(1.0, 0.5, 0.1),
		"glow_radius":     1.25,
		"core_radius":     0.45,
		"surface_freq":    14.0,
		"brightness":      0.85,
	},
	StarType.RED: {
		"core_color":      Color(1.0, 0.3, 0.05),
		"mid_color":       Color(0.8, 0.15, 0.0),
		"outer_color":     Color(0.4, 0.05, 0.0),
		"glow_color":      Color(0.9, 0.2, 0.0),
		"glow_radius":     1.20,
		"core_radius":     0.50,
		"surface_freq":    12.0,
		"brightness":      0.7,
	},
}

@export var texture_size: int = 128
@export var star_type_enum: StarType = StarType.YELLOW
@export var seed_value: float = randf()

var final_texture: Texture2D = null

var surface_freq: float = 16.0

func _ready():
	_generate_star()
	_apply_texture_to_star()

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_released("ui_accept"):
		recreate_star()

func recreate_star():
	star_type_enum = randi() % StarType.size()
	seed_value     = randf()
	surface_freq   = randf_range(10.0, 25.0)
	label.set_text(str(StarType.keys()[star_type_enum]))
	_generate_star()
	_apply_texture_to_star()

func _generate_star():
	var image = generate_star_image(star_type_enum, seed_value)
	final_texture = ImageTexture.create_from_image(image)

func generate_star_image(_type: StarType, _seed: float) -> Image:
	var img = Image.create_empty(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var profile = STAR_PROFILES[_type]
	var center = texture_size / 2.0
	var radius = texture_size / 2.0 - 1.0

	# ── Noise buffer ──
	var noise_buffer := PackedFloat32Array()
	noise_buffer.resize(texture_size * texture_size)

	for y in range(texture_size):
		for x in range(texture_size):
			var nx = float(x - center) / center
			var ny = float(y - center) / center
			var dist = sqrt(nx * nx + ny * ny)

			if dist <= 1.0:
				var v = generate_star_noise(nx, ny, surface_freq, _seed)
				noise_buffer[y * texture_size + x] = (v + 1.0) / 2.0
			else:
				noise_buffer[y * texture_size + x] = 0.0

	# ── Pixel pass ──
	for y in range(texture_size):
		for x in range(texture_size):
			var cx   = float(x - center)
			var cy   = float(y - center)
			var dist = sqrt(cx * cx + cy * cy)

			# Outside star boundary — fade to transparent
			if dist > radius:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue

			var norm_dist = dist / radius

			# ── Alpha edge fade ──
			var alpha = 1.0
			if norm_dist > 0.85:
				alpha = 1.0 - smoothstep(0.85, 1.0, norm_dist)

			# ── Surface noise detail (granular plasma look) ──
			var noise_value = noise_buffer[y * texture_size + x]
			var surface_factor = 0.85 + noise_value * 0.30

			# ── Blend core / mid / outer colors by radius ──
			# core_contribution fades smoothly from 1.0 → 0.0, no hard boundary
			var core_contribution = 1.0 - smoothstep(0.0, profile.core_radius * 1.2, norm_dist)
			var mid_to_outer = smoothstep(profile.core_radius * 0.5, 1.0, norm_dist)
			var mid_weight = (1.0 - core_contribution) * (1.0 - mid_to_outer)
			var color: Color
			if core_contribution > 0.01:
				# core color dominates, mid color provides subtle transition
				var blend_t = mid_to_outer * 0.5
				color = profile.core_color.lerp(profile.mid_color, blend_t)
			else:
				color = profile.mid_color.lerp(profile.outer_color, mid_to_outer)

			# ── Combine: brightness * surface detail ──
			var r = color.r * profile.brightness * surface_factor
			var g = color.g * profile.brightness * surface_factor
			var b = color.b * profile.brightness * surface_factor

			# ── Core glow (exponential falloff, no ring) ──
			var core_glow = exp(-norm_dist * 1.5) * 0.80
			r += profile.core_color.r * core_glow
			g += profile.core_color.g * core_glow
			b += profile.core_color.b * core_glow

			# ── Atmospheric glow ring (outer halo) ──
			if norm_dist > 0.5:
				var glow_t = smoothstep(0.5, profile.glow_radius, norm_dist)
				var glow_intensity = (1.0 - glow_t) * 0.35
				r += profile.glow_color.r * glow_intensity
				g += profile.glow_color.g * glow_intensity
				b += profile.glow_color.b * glow_intensity

			img.set_pixel(x, y, Color(clamp(r, 0, 2), clamp(g, 0, 2), clamp(b, 0, 2), clamp(alpha, 0, 1)))

	return img

func generate_star_noise(nx: float, ny: float, frequency: float, seed: float) -> float:
	var v := 0.0
	v += sin(nx * frequency + seed) * 0.40
	v += sin(ny * frequency + seed) * 0.40
	v += sin((nx + ny) * frequency * 0.6 + seed * 1.5) * 0.25
	v += sin((nx - ny) * frequency * 0.6 + seed * 2.3) * 0.25
	v += sin(nx * frequency * 2.5 + ny * frequency * 1.8 + seed * 3.7) * 0.15
	return v

func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func _apply_texture_to_star():
	if star != null and final_texture != null:
		star.texture = final_texture
	else:
		print("Sprite2D node or final_texture not found")

func set_star_type(new_type_enum: StarType):
	star_type_enum = new_type_enum
	_generate_star()
	_apply_texture_to_star()
