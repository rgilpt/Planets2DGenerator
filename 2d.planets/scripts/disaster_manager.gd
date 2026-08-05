class_name DisasterManager
extends Node

## Manages random environmental disasters on the planet surface and aboard the ship.
##
## Surface setup (call before add_child):
##   var dm := DisasterManager.new()
##   dm.setup_surface(self, planet_type, atmosphere_string, player_node)
##   add_child(dm)
##   dm.wind_changed.connect(set_wind)
##   dm.camera_shake.connect(_on_camera_shake)
##
## Ship setup:
##   var dm := DisasterManager.new()
##   dm.setup_ship(self, player_node)
##   add_child(dm)
##
## Surface disasters:  solar_flare, meteorite_shower, wind_storm,
##                     volcanic_eruption, dust_storm, seismic_event,
##                     toxic_vent, blizzard
## Ship disasters:     solar_flare, power_surge, micro_meteorite,
##                     navigation_interference, hull_stress

signal wind_changed(velocity: Vector2)
signal camera_shake(strength: float, duration: float)
## Emitted (on ship only) when a micro-meteorite damages a room.
signal room_damaged(room_id: String, hp: float)

enum Context { SURFACE, SHIP }

## Rooms that can be hit by micro-meteorites and their display names.
const DAMAGEABLE_ROOMS: Array[String] = [
	"corridor_bay", "science_bay", "medical_bay",
	"hydroponics_bay", "supply_bay", "shuttle_bay", "galley",
]
const ROOM_DISPLAY_NAMES: Dictionary = {
	"corridor_bay":    "Corridor",
	"science_bay":     "Science Bay",
	"medical_bay":     "Medical Bay",
	"hydroponics_bay": "Hydroponics Bay",
	"supply_bay":      "Supply Bay",
	"shuttle_bay":     "Shuttle Bay",
	"galley":          "Galley",
}

# ── Configuration ─────────────────────────────────────────────────────────────
# iv = interval range (game-seconds), cd = cooldown (game-seconds),
# dr = duration range (real-seconds; 0 = instant).

const _CFG: Dictionary = {
	"solar_flare":              { "iv": Vector2(400.0, 1200.0), "cd": 800.0,  "dr": Vector2(30.0,  90.0)  },
	"meteorite_shower":         { "iv": Vector2(300.0,  800.0), "cd": 400.0,  "dr": Vector2(20.0,  60.0)  },
	"wind_storm":               { "iv": Vector2(180.0,  600.0), "cd": 300.0,  "dr": Vector2(45.0, 120.0)  },
	"volcanic_eruption":        { "iv": Vector2(300.0,  900.0), "cd": 600.0,  "dr": Vector2(60.0, 180.0)  },
	"dust_storm":               { "iv": Vector2(200.0,  700.0), "cd": 350.0,  "dr": Vector2(60.0, 200.0)  },
	"seismic_event":            { "iv": Vector2(300.0,  900.0), "cd": 500.0,  "dr": Vector2(6.0,   15.0)  },
	"toxic_vent":               { "iv": Vector2(250.0,  700.0), "cd": 400.0,  "dr": Vector2(30.0,  90.0)  },
	"blizzard":                 { "iv": Vector2(200.0,  600.0), "cd": 350.0,  "dr": Vector2(60.0, 180.0)  },
	"power_surge":              { "iv": Vector2(400.0, 1200.0), "cd": 600.0,  "dr": Vector2(0.0,    0.0)  },
	"micro_meteorite":          { "iv": Vector2(300.0,  900.0), "cd": 400.0,  "dr": Vector2(0.0,    0.0)  },
	"navigation_interference":  { "iv": Vector2(350.0, 1000.0), "cd": 500.0,  "dr": Vector2(20.0,  60.0)  },
	"hull_stress":              { "iv": Vector2(500.0, 1500.0), "cd": 800.0,  "dr": Vector2(10.0,  30.0)  },
}

# ── State ─────────────────────────────────────────────────────────────────────

var _context:        Context = Context.SURFACE
var _planet_type:    int     = -1
var _has_atmosphere: bool    = true
var _world_root:     Node2D  = null
var _player:         Node    = null

var _rng := RandomNumberGenerator.new()
var _timers:    Dictionary = {}   # name → game-seconds until next trigger
var _cooldowns: Dictionary = {}   # name → game-seconds of cooldown remaining
var _active:    Dictionary = {}   # name → { time_left, ... }

var _overlay_layer:  CanvasLayer
var _overlay:        ColorRect
var _overlay_target: Color = Color.TRANSPARENT

var _alert_layer: CanvasLayer
var _alert_root:  PanelContainer
var _alert_label: Label
var _alert_timer: float = 0.0

# ── Setup API ─────────────────────────────────────────────────────────────────

func setup_surface(world: Node2D, ptype: int, atmosphere: String, player: Node) -> void:
	_context        = Context.SURFACE
	_planet_type    = ptype
	_has_atmosphere = atmosphere != "" and atmosphere.to_lower() != "none"
	_world_root     = world
	_player         = player


func setup_ship(host: Node2D, player: Node) -> void:
	_context    = Context.SHIP
	_world_root = host
	_player     = player


# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	_rng.randomize()
	_build_overlay()
	_build_alert()
	_init_timers()


func _process(delta: float) -> void:
	var gt := delta * Global.time_scale
	_tick_timers(gt)
	_tick_cooldowns(gt)
	_tick_active(delta)
	_step_overlay(delta)
	_step_alert(delta)


# ── HUD: screen overlay ───────────────────────────────────────────────────────

func _build_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 18
	add_child(_overlay_layer)
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color        = Color.TRANSPARENT
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_overlay)


func _step_overlay(delta: float) -> void:
	_overlay.color = _overlay.color.lerp(_overlay_target, delta * 2.5)


# ── HUD: alert banner ─────────────────────────────────────────────────────────

func _build_alert() -> void:
	_alert_layer = CanvasLayer.new()
	_alert_layer.layer = 19
	add_child(_alert_layer)

	_alert_root = PanelContainer.new()
	_alert_root.anchor_left   = 0.5
	_alert_root.anchor_right  = 0.5
	_alert_root.anchor_top    = 0.0
	_alert_root.anchor_bottom = 0.0
	_alert_root.offset_left   = -210.0
	_alert_root.offset_right  =  210.0
	_alert_root.offset_top    =  55.0
	_alert_root.offset_bottom =  82.0
	_alert_root.visible       = false
	_alert_layer.add_child(_alert_root)

	_alert_label = Label.new()
	_alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_label.add_theme_font_size_override("font_size", Global.fs(12))
	_alert_root.add_child(_alert_label)


func _show_alert(msg: String, col: Color) -> void:
	_alert_label.text = "! " + msg + " !"
	_alert_label.add_theme_color_override("font_color", col)
	_alert_root.visible = true
	_alert_timer = 6.0


func _step_alert(delta: float) -> void:
	if _alert_timer <= 0.0:
		return
	_alert_timer -= delta
	if _alert_timer <= 0.0:
		_alert_root.visible = false


# ── Timer management ──────────────────────────────────────────────────────────

func _init_timers() -> void:
	for name: String in _CFG:
		var cfg: Dictionary = _CFG[name]
		_timers[name]    = _rng.randf_range(cfg.iv.x, cfg.iv.y)
		_cooldowns[name] = 0.0


func _can_occur(name: String) -> bool:
	if _cooldowns.get(name, 0.0) > 0.0:
		return false
	if _active.has(name):
		return false
	match name:
		"wind_storm":
			return _context == Context.SURFACE and _has_atmosphere
		"volcanic_eruption":
			return _context == Context.SURFACE \
				and _planet_type == Global.PlanetType.VOLCANIC
		"dust_storm":
			return _context == Context.SURFACE \
				and _planet_type in [Global.PlanetType.ARID, Global.PlanetType.DESERT]
		"seismic_event":
			return _context == Context.SURFACE \
				and _planet_type in [Global.PlanetType.VOLCANIC,
									 Global.PlanetType.TERRESTRIAL,
									 Global.PlanetType.OCEANIC]
		"toxic_vent":
			return _context == Context.SURFACE and _has_atmosphere \
				and _planet_type in [Global.PlanetType.VOLCANIC, Global.PlanetType.OCEANIC]
		"blizzard":
			return _context == Context.SURFACE \
				and _planet_type == Global.PlanetType.FROZEN
		"meteorite_shower":
			return _context == Context.SURFACE
		"solar_flare":
			return true   # both surface and ship
		"power_surge", "micro_meteorite", \
		"navigation_interference", "hull_stress":
			return _context == Context.SHIP
	return false


func _tick_timers(gt: float) -> void:
	for name: String in _timers:
		if not _can_occur(name):
			continue
		_timers[name] -= gt
		if _timers[name] <= 0.0:
			_trigger(name)
			var cfg: Dictionary = _CFG[name]
			_timers[name]    = _rng.randf_range(cfg.iv.x, cfg.iv.y)
			_cooldowns[name] = cfg.cd


func _tick_cooldowns(gt: float) -> void:
	for name: String in _cooldowns:
		if _cooldowns[name] > 0.0:
			_cooldowns[name] = maxf(0.0, _cooldowns[name] - gt)


func _tick_active(delta: float) -> void:
	var done: Array[String] = []
	for name: String in _active:
		_active[name].time_left -= delta
		_on_tick(name, delta, _active[name])
		if _active[name].time_left <= 0.0:
			done.append(name)
	for name: String in done:
		_on_end(name)
		_active.erase(name)


# ── Per-frame active effect ticks ─────────────────────────────────────────────

func _on_tick(name: String, delta: float, state: Dictionary) -> void:
	match name:
		"meteorite_shower":
			state.next -= delta
			if state.next <= 0.0:
				state.next += state.interval
				_spawn_meteorite(state.dmg_mult)

		"wind_storm":
			state.dmg_cd -= delta
			if state.dmg_cd <= 0.0:
				state.dmg_cd = 15.0 + _rng.randf_range(0.0, 10.0)
				for eq in get_tree().get_nodes_in_group("DeployedEquipment"):
					if _rng.randf() < 0.3:
						eq.disaster_strike(false)

		"dust_storm":
			state.dmg_cd -= delta
			if state.dmg_cd <= 0.0:
				state.dmg_cd = 25.0 + _rng.randf_range(0.0, 15.0)
				for eq in get_tree().get_nodes_in_group("DeployedEquipment"):
					if (eq as Node2D).item_data.get("id", "") == "portable_solar_panel":
						if _rng.randf() < 0.25:
							eq.disaster_strike(false)

		"toxic_vent":
			# Unprotected players take health drain
			for p in get_tree().get_nodes_in_group("Player"):
				var suit = _suit(p)
				if suit == null or not suit.active:
					var v: VitalsComponent = p.get("vitals")
					if v != null:
						v.take_damage(2.5 * delta)

		"blizzard":
			for p in get_tree().get_nodes_in_group("Player"):
				var v: VitalsComponent = p.get("vitals")
				if v != null:
					v.daily_stamina = maxf(0.0, v.daily_stamina - 6.0 * delta)
					v.daily_stamina_changed.emit(v.daily_stamina)

		"solar_flare":
			if _context == Context.SHIP:
				var actors: Array = get_tree().get_nodes_in_group("Player") \
					+ get_tree().get_nodes_in_group("crew_npc")
				for p in actors:
					var v: VitalsComponent = p.get("vitals")
					if v == null:
						continue
					var suit = _suit(p)
					# EVA suit blocks 80 % of radiation; unprotected takes full dose.
					var dmg := 0.4 * delta if (suit == null or not suit.active) \
						else 0.08 * delta
					v.take_damage(dmg)

		"hull_stress":
			# Micro-vibration: player mood drain
			var _disaster_drain: float = Global.bget("mood", "disaster_drain_rate", 1.5)
			for p in get_tree().get_nodes_in_group("Player"):
				var v: VitalsComponent = p.get("vitals")
				if v != null:
					v.mood = maxf(0.0, v.mood - _disaster_drain * delta)
					v.mood_changed.emit(v.mood)


func _on_end(name: String) -> void:
	match name:
		"wind_storm":
			var base := Vector2(12.0, 1.0)  # world.gd baseline; set_wind resets it
			wind_changed.emit(base)
			_overlay_target = Color.TRANSPARENT
		"dust_storm", "solar_flare", "toxic_vent", \
		"blizzard", "navigation_interference", "hull_stress":
			_overlay_target = Color.TRANSPARENT


# ── Trigger dispatch ──────────────────────────────────────────────────────────

func _trigger(name: String) -> void:
	var cfg: Dictionary = _CFG[name]
	var dur: float = _rng.randf_range(cfg.dr.x, cfg.dr.y)
	match name:
		"solar_flare":              _do_solar_flare(dur)
		"meteorite_shower":         _do_meteorite_shower(dur)
		"wind_storm":               _do_wind_storm(dur)
		"volcanic_eruption":        _do_volcanic_eruption(dur)
		"dust_storm":               _do_dust_storm(dur)
		"seismic_event":            _do_seismic_event(dur)
		"toxic_vent":               _do_toxic_vent(dur)
		"blizzard":                 _do_blizzard(dur)
		"power_surge":              _do_power_surge()
		"micro_meteorite":          _do_micro_meteorite()
		"navigation_interference":  _do_nav_interference(dur)
		"hull_stress":              _do_hull_stress(dur)


# ── Surface disasters ─────────────────────────────────────────────────────────

func _do_solar_flare(dur: float) -> void:
	var severity := _rng.randf_range(0.4, 1.0)
	_active["solar_flare"] = { "time_left": dur, "severity": severity }
	_overlay_target = Color(0.8, 0.6, 0.0, 0.10 * severity)
	if _context == Context.SURFACE:
		if _has_atmosphere:
			_show_alert("SOLAR ACTIVITY — Partial shielding by atmosphere", Color(1.0, 0.9, 0.3))
		else:
			_show_alert("SOLAR FLARE — UNSHIELDED! Equipment at high risk", Color(1.0, 0.4, 0.0))
			_damage_equipment_chance(severity, 0.50)
	else:
		_show_alert("SOLAR FLARE — Elevated radiation aboard", Color(1.0, 0.7, 0.1))


func _do_meteorite_shower(dur: float) -> void:
	var count    := _rng.randi_range(4, 10)
	var interval := dur / float(count)
	var dmg_mult := 3.0 if not _has_atmosphere else 1.0
	_active["meteorite_shower"] = {
		"time_left": dur, "interval": interval,
		"next": interval, "dmg_mult": dmg_mult
	}
	var suffix := " (atmosphere absorbs most)" if _has_atmosphere \
			   else " — NO ATMOSPHERE: full impact!"
	_show_alert("METEORITE SHOWER" + suffix, Color(1.0, 0.45, 0.1))
	_spawn_meteorite(dmg_mult)   # immediate first impact


func _do_wind_storm(dur: float) -> void:
	var speed := _rng.randf_range(70.0, 200.0)
	var angle := _rng.randf_range(0.0, TAU)
	var vel   := Vector2(cos(angle), sin(angle)) * speed
	_active["wind_storm"] = { "time_left": dur, "velocity": vel, "dmg_cd": 12.0 }
	wind_changed.emit(vel)
	_overlay_target = Color(0.55, 0.42, 0.20, 0.07)
	_show_alert("WIND STORM — Deployed equipment at risk", Color(0.85, 0.75, 0.30))


func _do_volcanic_eruption(dur: float) -> void:
	_active["volcanic_eruption"] = { "time_left": dur }
	_show_alert("VOLCANIC ERUPTION — Lava flows spreading!", Color(1.0, 0.25, 0.0))
	var pool_count := _rng.randi_range(2, 5)
	for _i in pool_count:
		_spawn_lava_pool()


func _do_dust_storm(dur: float) -> void:
	_active["dust_storm"] = { "time_left": dur, "dmg_cd": 0.0 }
	_overlay_target = Color(0.62, 0.42, 0.18, 0.22)
	_show_alert("DUST STORM — Visibility reduced, solar panels degrading", Color(0.85, 0.65, 0.25))


func _do_seismic_event(dur: float) -> void:
	_active["seismic_event"] = { "time_left": dur }
	_show_alert("SEISMIC ACTIVITY — Ground unstable!", Color(0.95, 0.65, 0.15))
	camera_shake.emit(0.9, dur)
	for eq in get_tree().get_nodes_in_group("DeployedEquipment"):
		if _rng.randf() < 0.30:
			eq.disaster_strike(true)


func _do_toxic_vent(dur: float) -> void:
	_active["toxic_vent"] = { "time_left": dur }
	_overlay_target = Color(0.20, 0.55, 0.10, 0.10)
	_show_alert("TOXIC GAS VENT — EVA suit required!", Color(0.35, 0.95, 0.30))


func _do_blizzard(dur: float) -> void:
	_active["blizzard"] = { "time_left": dur }
	_overlay_target = Color(0.60, 0.75, 1.00, 0.16)
	_show_alert("BLIZZARD — Extreme cold, stamina draining", Color(0.65, 0.82, 1.00))


# ── Ship disasters ────────────────────────────────────────────────────────────

func _do_power_surge() -> void:
	_show_alert("POWER SURGE — Ship systems disrupted", Color(0.75, 0.45, 1.00))
	# Equipment damage is future work when ship machines get EquipmentComponent.
	# For now: player takes a jolt
	for p in get_tree().get_nodes_in_group("Player"):
		var v: VitalsComponent = p.get("vitals")
		if v != null:
			v.take_damage(_rng.randf_range(4.0, 10.0))


func _do_micro_meteorite() -> void:
	# Pick a random damageable room and apply structural damage.
	var room_id: String = DAMAGEABLE_ROOMS[_rng.randi() % DAMAGEABLE_ROOMS.size()]
	var amount:  float  = _rng.randf_range(0.15, 0.40)
	Global.room_damage[room_id] = minf(
		Global.room_damage.get(room_id, 0.0) + amount, 1.0)
	room_damaged.emit(room_id, Global.room_damage[room_id])

	var room_name: String = ROOM_DISPLAY_NAMES.get(room_id, room_id)
	_show_alert(
		"HULL BREACH — %s damaged (%.0f%%) — Send engineers!" % [
			room_name, Global.room_damage[room_id] * 100.0],
		Color(1.00, 0.50, 0.20))
	camera_shake.emit(0.6, 1.5)

	for p in get_tree().get_nodes_in_group("Player"):
		var v: VitalsComponent = p.get("vitals")
		if v != null:
			v.take_damage(_rng.randf_range(3.0, 10.0))


func _do_nav_interference(dur: float) -> void:
	_active["navigation_interference"] = { "time_left": dur }
	_overlay_target = Color(0.0, 0.10, 0.30, 0.08)
	_show_alert("MAGNETIC STORM — Navigation disrupted", Color(0.30, 0.60, 1.00))


func _do_hull_stress(dur: float) -> void:
	_active["hull_stress"] = { "time_left": dur }
	_overlay_target = Color(0.20, 0.05, 0.05, 0.06)
	_show_alert("HULL STRESS — Structural integrity reduced", Color(0.90, 0.30, 0.20))
	camera_shake.emit(0.3, dur * 0.25)


# ── Helpers ───────────────────────────────────────────────────────────────────

func _damage_equipment_chance(severity: float, base_chance: float) -> void:
	for eq in get_tree().get_nodes_in_group("DeployedEquipment"):
		if _rng.randf() < base_chance * severity:
			eq.disaster_strike(true)


func _spawn_lava_pool() -> void:
	if _world_root == null or _player == null:
		return
	var pool      := _LavaPool.new()
	pool.time_left = _rng.randf_range(60.0, 180.0)
	pool.radius    = _rng.randf_range(28.0, 55.0)
	pool.dps       = _rng.randf_range(8.0, 16.0)
	var player_pos := (_player as Node2D).global_position
	var offset     := Vector2(_rng.randf_range(-220.0, 220.0),
							  _rng.randf_range(-180.0, 180.0))
	_world_root.add_child(pool)
	pool.global_position = player_pos + offset


func _spawn_meteorite(dmg_mult: float) -> void:
	if _world_root == null or _player == null:
		return
	var player_pos := (_player as Node2D).global_position
	var target     := player_pos + Vector2(
		_rng.randf_range(-260.0, 260.0),
		_rng.randf_range(-160.0, 160.0)
	)
	var impact := _MeteoriteImpact.new()
	impact.dmg_mult   = dmg_mult
	impact._end_pos   = target
	impact._start_pos = target + Vector2(_rng.randf_range(-60.0, 60.0), -380.0)
	_world_root.add_child(impact)
	impact.global_position = impact._start_pos


func _suit(player: Node) -> Variant:
	var comp = player.get("player_composition")
	if comp == null:
		return null
	return comp.get("eva_suit")


# ── Inner class: lava pool ────────────────────────────────────────────────────

class _LavaPool extends Node2D:
	var radius:    float = 35.0
	var time_left: float = 90.0
	var dps:       float = 10.0
	var _pulse:    float = 0.0
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		_rng.randomize()
		z_index = 2

	func _process(delta: float) -> void:
		_pulse     = fmod(_pulse + delta * 1.9, TAU)
		time_left -= delta
		if time_left <= 0.0:
			queue_free()
			return
		var actors: Array = get_tree().get_nodes_in_group("Player") \
			+ get_tree().get_nodes_in_group("crew_npc")
		for p in actors:
			if (p as Node2D).global_position.distance_to(global_position) < radius:
				var v: VitalsComponent = p.get("vitals")
				if v != null:
					v.take_damage(dps * delta)
		if _rng.randf() < delta * 0.08:
			for eq in get_tree().get_nodes_in_group("DeployedEquipment"):
				if (eq as Node2D).global_position.distance_to(global_position) < radius + 18.0:
					eq.disaster_strike(false)
		queue_redraw()

	func _draw() -> void:
		var fade := clampf(time_left / 20.0, 0.15, 1.0)
		var r1   := radius
		var r2   := radius * (0.60 + 0.12 * sin(_pulse))
		var r3   := r2 * 0.40
		draw_circle(Vector2.ZERO, r1, Color(0.85, 0.12, 0.00, 0.55 * fade))
		draw_circle(Vector2.ZERO, r2, Color(1.00, 0.45, 0.05, 0.75 * fade))
		draw_circle(Vector2.ZERO, r3, Color(1.00, 0.82, 0.35, 0.92 * fade))


# ── Inner class: meteorite impact ─────────────────────────────────────────────

class _MeteoriteImpact extends Node2D:
	var dmg_mult:   float   = 1.0
	var _start_pos: Vector2 = Vector2.ZERO
	var _end_pos:   Vector2 = Vector2.ZERO
	var _phase:     float   = 0.0
	var _dealt:     bool    = false

	const _RADIUS := 24.0
	const _DAMAGE := 20.0

	func _ready() -> void:
		z_index = 5

	func _process(delta: float) -> void:
		_phase += delta * 1.05
		if _phase < 1.0:
			global_position = _start_pos.lerp(_end_pos, _phase)
		else:
			global_position = _end_pos
			if not _dealt:
				_dealt = true
				_deal_impact()
		if _phase > 2.8:
			queue_free()
		queue_redraw()

	func _deal_impact() -> void:
		for p in get_tree().get_nodes_in_group("Player"):
			if (p as Node2D).global_position.distance_to(global_position) < _RADIUS * 2.5:
				var v: VitalsComponent = p.get("vitals")
				if v != null:
					v.take_damage(_DAMAGE * dmg_mult)
		for eq in get_tree().get_nodes_in_group("DeployedEquipment"):
			if (eq as Node2D).global_position.distance_to(global_position) < _RADIUS:
				eq.disaster_strike(true)

	func _draw() -> void:
		if _phase < 1.0:
			draw_circle(Vector2.ZERO, 4.5, Color(0.85, 0.50, 0.20, 1.0))
			var dir := (_start_pos - _end_pos).normalized()
			var a   := clampf(1.0 - _phase * 0.5, 0.3, 0.8)
			draw_line(Vector2.ZERO, dir * 35.0, Color(1.0, 0.75, 0.35, a), 2.5)
		else:
			var t     := _phase - 1.0
			var alpha := maxf(0.0, 1.0 - t * 0.55)
			var r     := _RADIUS * minf(t * 3.5, 1.6)
			draw_circle(Vector2.ZERO, r,          Color(1.0, 0.50, 0.10, alpha * 0.65))
			draw_circle(Vector2.ZERO, r * 0.38,   Color(1.0, 0.90, 0.55, alpha))
			if t < 0.4:
				draw_arc(Vector2.ZERO, r * 1.1, 0.0, TAU, 16, Color(1.0, 0.60, 0.20, alpha * 0.4), 1.5)
