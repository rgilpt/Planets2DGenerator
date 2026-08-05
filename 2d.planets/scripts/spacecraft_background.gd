class_name SpacecraftBackground
extends Node2D

## Procedural space backdrop drawn behind the spacecraft interior.
## Lives in a CanvasLayer (layer = -1) so it is screen-space fixed —
## the view does not scroll when the player walks around the ship.
## All randomness is seeded from Global.system_seed, so the same star
## field and planet appear every time the player re-enters the scene.

const STAR_COUNT  := 240
const BAND_STEPS  := 28   # polygon resolution for gas-giant bands
const BLOB_COUNT  := 32   # surface features for rocky planets

## Per-type colour palette: [base, surface_features, atmosphere, night_shadow]
## Indexed by Global.PlanetType enum value.
const PLANET_PALETTES: Array[Array] = [
	# 0 ARID
	[Color(0.35, 0.27, 0.21), Color(0.52, 0.43, 0.30), Color(0.80, 0.70, 0.50), Color(0.04, 0.01, 0.00)],
	# 1 DESERT
	[Color(0.76, 0.62, 0.38), Color(0.56, 0.38, 0.18), Color(0.90, 0.75, 0.40), Color(0.08, 0.04, 0.00)],
	# 2 OCEANIC
	[Color(0.07, 0.16, 0.62), Color(0.22, 0.50, 0.20), Color(0.45, 0.70, 1.00), Color(0.00, 0.01, 0.06)],
	# 3 VOLCANIC
	[Color(0.14, 0.05, 0.04), Color(0.82, 0.35, 0.08), Color(1.00, 0.45, 0.10), Color(0.07, 0.00, 0.00)],
	# 4 TERRESTRIAL
	[Color(0.06, 0.18, 0.58), Color(0.22, 0.55, 0.18), Color(0.45, 0.70, 1.00), Color(0.00, 0.01, 0.06)],
	# 5 GAS_GIANT
	[Color(0.68, 0.52, 0.28), Color(0.88, 0.72, 0.48), Color(0.85, 0.65, 0.45), Color(0.08, 0.04, 0.00)],
	# 6 FROZEN
	[Color(0.84, 0.91, 0.97), Color(0.42, 0.58, 0.78), Color(0.68, 0.88, 1.00), Color(0.00, 0.02, 0.08)],
]

## Set this to the planet node's final_texture before calling queue_redraw().
## When non-null, the actual procedurally-generated planet image is drawn
## instead of the simpler colour-based fallback.
var planet_texture: Texture2D = null

## Driven by SpacecraftBase during transit: 1.0 = full size, 0.0 = invisible.
var planet_scale: float = 1.0

## Hyperspace jump animation: 0 = normal stars, 1 = full streak + white flash.
var star_flash_t: float = 0.0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	z_index = -100
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _draw() -> void:
	_rng.seed = maxi(Global.system_seed, 0) if Global.system_seed >= 0 else 9999

	var vp  := get_viewport_rect()
	var w   := vp.size.x
	var h   := vp.size.y

	# ── 1. Deep space ─────────────────────────────────────────────────────────
	draw_rect(Rect2(Vector2.ZERO, vp.size), Color(0.006, 0.008, 0.020))

	# ── 2. Nebula wisps (soft translucent circles) ────────────────────────────
	var nb_type: int = _rng.randi() % 3
	for _i in 16:
		var nx := _rng.randf() * w
		var ny := _rng.randf() * h
		var nr := _rng.randf_range(22.0, 115.0)
		var na := _rng.randf_range(0.022, 0.088)
		var nc: Color
		match nb_type:
			0: nc = Color(0.04, 0.06, 0.18, na)   # blue
			1: nc = Color(0.14, 0.04, 0.12, na)   # purple
			_: nc = Color(0.04, 0.12, 0.08, na)   # teal
		draw_circle(Vector2(nx, ny), nr, nc)

	# ── 3. Star field ─────────────────────────────────────────────────────────
	for _i in STAR_COUNT:
		var sx := _rng.randf() * w
		var sy := _rng.randf() * h
		var sb := _rng.randf_range(0.45, 1.0)
		var sr := _rng.randf_range(0.35, 1.4)
		var st := _rng.randf()
		var sc: Color
		if st < 0.55:
			sc = Color(sb, sb, minf(1.0, sb * 1.06))
		elif st < 0.75:
			sc = Color(minf(1.0, sb * 1.08), sb * 0.90, sb * 0.70)
		else:
			sc = Color(sb * 0.86, sb * 0.88, minf(1.0, sb * 1.12))
		if star_flash_t > 0.0:
			var streak := sr + star_flash_t * 55.0
			var sc2    := sc.lerp(Color(1.0, 1.0, 1.0, sb), star_flash_t)
			draw_line(Vector2(sx - streak, sy), Vector2(sx + streak, sy), sc2, sr * 2.0)
		else:
			draw_circle(Vector2(sx, sy), sr, sc)

	# ── 4. Planet ─────────────────────────────────────────────────────────────
	var pt := int(Global.planet_type)
	var pr  := h * 0.76 * planet_scale
	var pc  := Vector2(w * 0.80, h * 0.80)
	if pt >= 0 and pt < PLANET_PALETTES.size() and pr >= 1.0:
		var pal    := PLANET_PALETTES[pt]
		var atmo_c : Color = pal[2]

		# Atmosphere halo drawn first so the planet texture covers its inner part.
		for i in 8:
			var t     := float(i) / 8.0
			var extra := 3.0 + t * pr * 0.11
			draw_circle(pc, pr + extra,
					Color(atmo_c.r, atmo_c.g, atmo_c.b, 0.22 * (1.0 - t * t)))

		# Planet body.
		if planet_texture != null:
			var tex_rect := Rect2(pc - Vector2(pr, pr), Vector2(pr * 2.0, pr * 2.0))
			draw_texture_rect(planet_texture, tex_rect, false)
		else:
			var base_c : Color = pal[0]
			var feat_c : Color = pal[1]
			draw_circle(pc, pr, base_c)
			if pt == 5:
				_draw_gas_bands(pc, pr, base_c, feat_c)
			else:
				_draw_surface_blobs(pc, pr, feat_c)
			var night_c : Color = pal[3]
			for i in 10:
				var t  := float(i + 1) / 10.0
				var ox := -pr * (0.02 + t * 0.52)
				var a  := 0.05 + t * 0.40
				draw_circle(pc + Vector2(ox, 0.0), pr * (1.0 - t * 0.02),
						Color(night_c.r, night_c.g, night_c.b, a))

	# ── 5. Hyperspace flash overlay (drawn last so it covers everything) ──────
	if star_flash_t > 0.0:
		var fa := star_flash_t * star_flash_t * 0.92
		draw_rect(Rect2(Vector2.ZERO, vp.size), Color(0.82, 0.90, 1.0, fa))


# ── Helpers ───────────────────────────────────────────────────────────────────

func _draw_surface_blobs(center: Vector2, radius: float, col: Color) -> void:
	for _i in BLOB_COUNT:
		var angle := _rng.randf() * TAU
		var dist  := _rng.randf() * radius * 0.84
		var r     := _rng.randf_range(radius * 0.05, radius * 0.28)
		var a     := _rng.randf_range(0.18, 0.65)
		var pos   := center + Vector2(cos(angle), sin(angle)) * dist
		draw_circle(pos, r, Color(col.r, col.g, col.b, a))


func _draw_gas_bands(center: Vector2, radius: float, col_a: Color, col_b: Color) -> void:
	const BANDS := 9
	for i in BANDS:
		var y0  := -radius + float(i)     / float(BANDS) * radius * 2.0
		var y1  := -radius + float(i + 1) / float(BANDS) * radius * 2.0
		var t   := float(i) / float(BANDS)
		var bc  := col_a.lerp(col_b, abs(sin(t * PI * 3.0)))
		bc.a    = _rng.randf_range(0.48, 0.88)
		_draw_circle_band(center, radius, y0, y1, bc)


func _draw_circle_band(center: Vector2, radius: float, y0: float, y1: float, col: Color) -> void:
	var ya  := clampf(y0, -radius, radius)
	var yb  := clampf(y1, -radius, radius)
	var pts := PackedVector2Array()
	pts.resize(BAND_STEPS * 2)
	# Left arc: top-to-bottom, x = -sqrt(r²-y²)
	for s in BAND_STEPS:
		var y := ya + (yb - ya) * float(s) / float(BAND_STEPS - 1)
		pts[s] = center + Vector2(-sqrt(maxf(0.0, radius * radius - y * y)), y)
	# Right arc: bottom-to-top, x = +sqrt(r²-y²)
	for s in BAND_STEPS:
		var y := yb + (ya - yb) * float(s) / float(BAND_STEPS - 1)
		pts[BAND_STEPS + s] = center + Vector2(sqrt(maxf(0.0, radius * radius - y * y)), y)
	draw_colored_polygon(pts, col)
