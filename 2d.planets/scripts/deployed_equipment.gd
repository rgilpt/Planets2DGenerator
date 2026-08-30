class_name DeployedEquipment
extends Node2D

## A piece of field equipment placed and active on the planet surface.
##
## Set item_data and placer_skills BEFORE calling add_child() so _ready()
## can initialise everything from them.  Example:
##
##   var eq := preload("res://scenes/deployed_equipment.tscn").instantiate()
##   eq.item_data     = full_db_item
##   eq.placer_skills = player.skills
##   eq.position      = world_pos
##   add_child(eq)

var item_data:     Dictionary     = {}
var placer_skills: SkillComponent = null

var _equipment: EquipmentComponent = null
var _label:     Label              = null
var _pulse:     float              = 0.0
var _progress:  float              = 0.0
var _health:    float              = 1.0
var _show_bar:  bool               = false

var _eq_id: String = ""   # item_data.id, cached for _draw dispatch

# ── Portable Miner state ─────────────────────────────────────────────────────
## Buffered ore, same schema as InventoryComponent items — merged by name.
## Collected into the player's inventory via on_player_interact().
var _miner_inventory:   Array = []
var _mine_interval:     float = 15.0   # seconds per ore unit (item_data.mine_interval)
var _storage_capacity:  int   = 30     # max buffered units    (item_data.storage_capacity)
var _mine_elapsed:      float = 0.0


func _ready() -> void:
	_eq_id  = item_data.get("id", "")
	add_to_group("DeployedEquipment")

	if _eq_id == "portable_miner":
		_mine_interval    = float(item_data.get("mine_interval", 15.0))
		_storage_capacity = int(item_data.get("storage_capacity", 30))

	_build_sprite()
	_build_label()
	_build_interact_area()
	_build_equipment()


# ── Node construction ─────────────────────────────────────────────────────────

func _build_sprite() -> void:
	# Only show the atlas sprite for items that have no custom draw routine.
	if _eq_id in ["portable_solar_panel", "portable_miner", "large_batteries", "portable_o2_refill"]:
		return

	var db = _db_entry()
	if db == null:
		return
	var tex_file: String = db.get("file", "")
	if tex_file.is_empty():
		return
	var base_tex := load("res://assets/" + tex_file) as Texture2D
	if base_tex == null:
		return

	var atlas := AtlasTexture.new()
	atlas.atlas  = base_tex
	atlas.region = Rect2(
		int(db.get("x_pos",  0)), int(db.get("y_pos",  0)),
		int(db.get("width",  32)), int(db.get("height", 32)),
	)
	var spr := Sprite2D.new()
	spr.texture        = atlas
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.scale          = Vector2(1.5, 1.5)
	add_child(spr)


func _build_label() -> void:
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", Global.fs(7))
	_label.position             = Vector2(-30.0, 22.0)
	_label.custom_minimum_size  = Vector2(60.0, 0.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter         = Control.MOUSE_FILTER_IGNORE
	_label.visible              = false
	add_child(_label)


func _build_interact_area() -> void:
	var area   := Area2D.new()
	area.name   = "InteractArea"
	area.add_to_group("Interactable")
	var shape  := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 22.0
	shape.shape   = circle
	area.add_child(shape)
	area.mouse_entered.connect(func() -> void:
		if _label != null:
			_label.visible = true)
	area.mouse_exited.connect(func() -> void:
		if _label != null:
			_label.visible = false)
	add_child(area)


func _build_equipment() -> void:
	_equipment = EquipmentComponent.new()
	_equipment.name = "EquipmentComponent"
	add_child(_equipment)
	_equipment.mount_progress_changed.connect(func(p): _progress = p; _show_bar = false; queue_redraw())
	_equipment.repair_progress_changed.connect(func(p): _progress = p; _show_bar = false; queue_redraw())
	_equipment.health_changed.connect(         func(p): _health   = p; _show_bar = true;  queue_redraw())
	_equipment.mount_completed.connect(  func(): _refresh_label(); queue_redraw())
	_equipment.equipment_failed.connect( func(): _refresh_label(); queue_redraw())
	_equipment.repair_completed.connect( func(): _refresh_label(); queue_redraw())
	_equipment.setup(item_data, placer_skills)
	_refresh_label()


# ── Interaction ───────────────────────────────────────────────────────────────

## Capture position, item identity, and full equipment state for save/load.
func serialize() -> Dictionary:
	var data: Dictionary = {
		"item_data": item_data.duplicate(),
		"position":  { "x": global_position.x, "y": global_position.y },
		"equipment": _equipment.serialize() if _equipment != null else {},
	}
	if _eq_id == "portable_miner":
		data["miner_inventory"] = _miner_inventory.duplicate(true)
		data["mine_elapsed"]    = _mine_elapsed
	return data


## Restore equipment state after the node has been added to the scene tree.
## Call this AFTER add_child() so _ready() has already run setup().
func restore_equipment_state(data: Dictionary) -> void:
	if _equipment == null or data.is_empty():
		return
	_equipment.deserialize(data)
	_refresh_label()


## Restore buffered ore + mining timer. Pass the full serialize() dict for
## this equipment (not just its "equipment" sub-dict) — no-op for anything
## other than a Portable Miner.
func restore_miner_state(data: Dictionary) -> void:
	if _eq_id != "portable_miner":
		return
	var arr: Variant = data.get("miner_inventory", [])
	_miner_inventory = (arr as Array).duplicate(true) if arr is Array else []
	_mine_elapsed    = float(data.get("mine_elapsed", 0.0))
	_refresh_label()


## Called by DisasterManager to damage or instantly fail this equipment.
## instant = true: force failure (solar flare, meteorite, seismic direct hit).
## instant = false: accelerate degradation (wind, lava proximity, dust).
func disaster_strike(instant: bool) -> void:
	if _equipment == null or _equipment.is_failed():
		return
	if instant:
		_equipment.force_fail()
	else:
		_equipment.accelerate_failure(randf_range(0.15, 0.35))
	_refresh_label()


## Called by the player interaction system when [E] is pressed nearby.
func on_player_interact(player: CharacterBody2D) -> void:
	if _equipment == null:
		return
	if _eq_id == "portable_o2_refill" and _equipment.is_operational():
		_do_o2_refill(player)
		return
	if _eq_id == "portable_miner" and not _equipment.is_failed():
		_collect_miner_ore(player)
		return
	if _equipment.is_failed():
		_equipment.begin_repair(player.skills)
		_refresh_label()


# ── Portable Miner ────────────────────────────────────────────────────────────

func _tick_mining(delta: float) -> void:
	if _equipment == null or not _equipment.is_operational():
		return
	if _miner_buffered_qty() >= _storage_capacity:
		return
	_mine_elapsed += delta
	if _mine_elapsed < _mine_interval:
		return
	_mine_elapsed -= _mine_interval
	var deposit_name: String = Global.random_surface_deposit_name(Global.current_planet_index)
	if deposit_name.is_empty():
		return   # planet not surveyed yet, or no level-1 deposits here
	_add_to_miner_inventory(Global.mined_ore_item(deposit_name, 1))
	_refresh_label()


func _miner_buffered_qty() -> int:
	var total := 0
	for entry: Dictionary in _miner_inventory:
		total += int(entry.get("quantity", 0))
	return total


func _add_to_miner_inventory(item: Dictionary) -> void:
	var iname: String = item.get("name", "")
	for entry: Dictionary in _miner_inventory:
		if entry.get("name", "") == iname:
			entry["quantity"] = int(entry.get("quantity", 0)) + int(item.get("quantity", 1))
			return
	_miner_inventory.append(item.duplicate())


## Transfers as much buffered ore as fits in the player's carried inventory
## (weight-limited, one unit at a time so a partial haul still empties what
## it can). Whatever doesn't fit stays in the miner for next time.
func _collect_miner_ore(player: CharacterBody2D) -> void:
	if _miner_inventory.is_empty():
		print("[Portable Miner] Nothing mined yet.")
		return
	var inv: InventoryComponent = player.get_node_or_null("InventoryComponent") as InventoryComponent
	if inv == null:
		return

	var collected := 0
	for i in range(_miner_inventory.size() - 1, -1, -1):
		var entry: Dictionary = _miner_inventory[i]
		var remaining: int = int(entry.get("quantity", 1))
		while remaining > 0:
			var unit_item: Dictionary = entry.duplicate()
			unit_item["quantity"] = 1
			if not inv.add_item(unit_item):
				break
			remaining -= 1
			collected += 1
		if remaining <= 0:
			_miner_inventory.remove_at(i)
		else:
			entry["quantity"] = remaining

	if collected == 0:
		print("[Portable Miner] Can't carry any more — inventory full.")
	else:
		print("[Portable Miner] Collected %d unit(s) of ore." % collected)
	_refresh_label()


func _do_o2_refill(player: CharacterBody2D) -> void:
	var inv: InventoryComponent = player.get_node_or_null("InventoryComponent") as InventoryComponent
	if inv == null or not inv.has_item("Oxygen Tanks", 1):
		print("[O2 Refill] No oxygen tanks in inventory.")
		return
	inv.remove_item("Oxygen Tanks", 1)
	var comp := player.get_node_or_null("PlayerComposition") as PlayerComposition
	if comp != null:
		comp.eva_suit.refill(50.0)
		print("[O2 Refill] Oxygen refilled +50 units.")


# ── Label ─────────────────────────────────────────────────────────────────────

func _refresh_label() -> void:
	if _equipment == null or _label == null:
		return
	var item_name := (item_data.get("name", "EQUIPMENT") as String).to_upper()
	match _equipment.state:
		EquipmentComponent.State.MOUNTING:
			_label.text = "MOUNTING…"
			_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.30, 0.9))
		EquipmentComponent.State.OPERATIONAL:
			if _eq_id == "portable_miner":
				_label.text = "%s  [E] %d/%d" % [item_name, _miner_buffered_qty(), _storage_capacity]
			else:
				_label.text = item_name
			_label.add_theme_color_override("font_color", Color(0.80, 0.95, 1.0, 0.9))
		EquipmentComponent.State.FAILED:
			_label.text = "FAILED  [E]"
			_label.add_theme_color_override("font_color", Color(1.00, 0.25, 0.20, 0.9))
		EquipmentComponent.State.REPAIRING:
			_label.text = "REPAIRING…"
			_label.add_theme_color_override("font_color", Color(1.00, 0.65, 0.10, 0.9))


# ── Process / draw dispatch ───────────────────────────────────────────────────

func _process(delta: float) -> void:
	_pulse = fmod(_pulse + delta * 2.2, TAU)
	if _eq_id == "portable_miner":
		_tick_mining(delta)
	if _equipment != null:
		queue_redraw()


func _draw() -> void:
	if _equipment == null:
		return
	match _eq_id:
		"portable_solar_panel": _draw_solar_panel()
		"portable_miner":       _draw_miner()
		"large_batteries":      _draw_batteries()
		"portable_o2_refill":   _draw_o2_refill()
		_:                      _draw_generic_overlay()
	_draw_status_bar()


# ── Solar panel ───────────────────────────────────────────────────────────────

func _draw_solar_panel() -> void:
	var s := _equipment.state

	# Mount stand: vertical pole + horizontal crossbar
	var pole_col := Color(0.55, 0.62, 0.68) if s != EquipmentComponent.State.FAILED \
		else Color(0.70, 0.35, 0.30)
	draw_line(Vector2(0.0, -3.0), Vector2(0.0,  7.0), pole_col, 1.5)
	draw_line(Vector2(-20.0, -3.0), Vector2(20.0, -3.0), pole_col, 1.5)

	# Two panel quads tilted ~30° toward the sun
	var lp := PackedVector2Array([
		Vector2(-20.0, -13.0), Vector2(-3.0, -9.0),
		Vector2(-3.0,  -2.0),  Vector2(-20.0, -6.0),
	])
	var rp := PackedVector2Array([
		Vector2( 3.0, -9.0),  Vector2(20.0, -13.0),
		Vector2(20.0, -6.0),  Vector2( 3.0,  -2.0),
	])

	var base_c: Color
	var cell_c: Color
	match s:
		EquipmentComponent.State.MOUNTING:
			base_c = Color(0.25, 0.30, 0.40, 0.55)
			cell_c = Color(0.50, 0.55, 0.65, 0.55)
		EquipmentComponent.State.OPERATIONAL:
			var g := 0.08 + 0.06 * sin(_pulse)
			base_c = Color(0.10 + g, 0.14 + g, 0.28 + g)
			cell_c = Color(0.30 + g, 0.42 + g * 1.5, 0.72 + g)
		EquipmentComponent.State.FAILED:
			base_c = Color(0.30, 0.12, 0.10, 0.85)
			cell_c = Color(0.55, 0.20, 0.18, 0.85)
		EquipmentComponent.State.REPAIRING:
			var f := 0.08 * sin(_pulse * 3.0)
			base_c = Color(0.28 + f, 0.24 + f, 0.10)
			cell_c = Color(0.72 + f, 0.58, 0.18)

	draw_colored_polygon(lp, base_c)
	draw_colored_polygon(rp, base_c)
	_draw_panel_cells(lp, cell_c)
	_draw_panel_cells(rp, cell_c)

	match s:
		EquipmentComponent.State.OPERATIONAL:
			var ha := 0.08 + 0.05 * sin(_pulse)
			draw_circle(Vector2.ZERO, 26.0, Color(0.70, 0.90, 1.00, ha))
		EquipmentComponent.State.FAILED:
			for cx: float in [-11.5, 11.5]:
				var c := Vector2(cx, -7.5)
				draw_line(c + Vector2(-4, -3), c + Vector2(4, 3),
					Color(1.0, 0.25, 0.20, 0.90), 1.2)
				draw_line(c + Vector2(4, -3),  c + Vector2(-4, 3),
					Color(1.0, 0.25, 0.20, 0.90), 1.2)
		EquipmentComponent.State.MOUNTING:
			# Dotted progress ring
			for i in 12:
				var t := float(i) / 12.0
				if t > _progress:
					break
				var a := t * TAU
				draw_circle(Vector2(cos(a), sin(a)) * 24.0, 1.2,
					Color(0.85, 0.85, 0.30, 0.8))


func _draw_panel_cells(pts: PackedVector2Array, col: Color) -> void:
	var tl := pts[0]; var tr := pts[1]; var br := pts[2]; var bl := pts[3]
	# 2 vertical dividers
	for u: float in [0.33, 0.67]:
		draw_line(tl.lerp(tr, u), bl.lerp(br, u), col, 0.4)
	# 1 horizontal divider
	draw_line(tl.lerp(bl, 0.5), tr.lerp(br, 0.5), col, 0.4)
	# Outline
	draw_line(tl, tr, col, 0.5); draw_line(tr, br, col, 0.5)
	draw_line(br, bl, col, 0.5); draw_line(bl, tl, col, 0.5)


# ── Portable miner ────────────────────────────────────────────────────────────

func _draw_miner() -> void:
	var s := _equipment.state
	var body_c := Color(0.35, 0.42, 0.48)
	var trim_c := Color(0.55, 0.65, 0.72)
	match s:
		EquipmentComponent.State.FAILED:
			body_c = Color(0.48, 0.25, 0.22); trim_c = Color(0.65, 0.38, 0.32)
		EquipmentComponent.State.REPAIRING:
			body_c = Color(0.50, 0.40, 0.20); trim_c = Color(0.75, 0.60, 0.28)

	# Main body
	draw_rect(Rect2(-9.0, -16.0, 18.0, 16.0), body_c)
	draw_rect(Rect2(-9.0, -16.0, 18.0, 16.0), trim_c, false, 0.8)
	# Exhaust vents
	for sx: float in [-13.0, 9.0]:
		for vy: float in [-12.0, -6.0, 0.0]:
			draw_rect(Rect2(sx, vy, 4.0, 3.0), trim_c.darkened(0.35))
			draw_rect(Rect2(sx, vy, 4.0, 3.0), trim_c, false, 0.5)
	# Drill shaft + bit
	draw_line(Vector2(0.0, 0.0), Vector2(0.0, 8.0), trim_c, 2.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(-5.0, 8.0), Vector2(5.0, 8.0), Vector2(0.0, 16.0)]),
		trim_c.darkened(0.2))

	match s:
		EquipmentComponent.State.OPERATIONAL:
			# Rotating indicator on top
			var tip := Vector2(cos(_pulse), sin(_pulse)) * 5.0 + Vector2(0.0, -16.0)
			draw_circle(Vector2(0.0, -16.0), 5.0, Color(0.10, 0.12, 0.18, 0.8))
			draw_line(Vector2(0.0, -16.0), tip, Color(0.80, 0.95, 1.00, 0.9), 1.5)
			var ha := 0.06 + 0.04 * sin(_pulse)
			draw_circle(Vector2.ZERO, 22.0, Color(0.60, 0.80, 0.90, ha))
		EquipmentComponent.State.FAILED:
			draw_line(Vector2(-9.0, -16.0), Vector2(9.0, 0.0),
				Color(1.0, 0.25, 0.20, 0.70), 1.2)
			draw_line(Vector2(9.0, -16.0),  Vector2(-9.0, 0.0),
				Color(1.0, 0.25, 0.20, 0.70), 1.2)
		EquipmentComponent.State.MOUNTING:
			for i in 12:
				var t := float(i) / 12.0
				if t > _progress:
					break
				var a := t * TAU
				draw_circle(Vector2(cos(a), sin(a)) * 22.0, 1.2,
					Color(0.85, 0.85, 0.30, 0.8))


# ── Large batteries ───────────────────────────────────────────────────────────

func _draw_batteries() -> void:
	var s := _equipment.state
	for bx: float in [-12.0, 2.0]:
		# Cell body
		draw_rect(Rect2(bx, -14.0, 10.0, 18.0), Color(0.20, 0.22, 0.28))
		draw_rect(Rect2(bx, -14.0, 10.0, 18.0), Color(0.45, 0.50, 0.60), false, 0.7)
		# Terminal nub
		draw_rect(Rect2(bx + 3.0, -17.0, 4.0, 3.0), Color(0.55, 0.65, 0.70))
		match s:
			EquipmentComponent.State.OPERATIONAL:
				var charge := clampf(_health, 0.0, 1.0)
				var fh     := 14.0 * charge
				var fc     := Color(0.20, 0.85, 0.35)
				if charge < 0.5:  fc = Color(0.88, 0.58, 0.15)
				if charge < 0.25: fc = Color(0.85, 0.20, 0.20)
				draw_rect(Rect2(bx + 1.0, -13.0 + (14.0 - fh), 8.0, fh),
					Color(fc.r, fc.g, fc.b, 0.75))
				var ha := 0.06 + 0.04 * sin(_pulse + bx * 0.5)
				draw_circle(Vector2(bx + 5.0, -5.0), 12.0, Color(fc.r, fc.g, fc.b, ha))
			EquipmentComponent.State.FAILED:
				draw_rect(Rect2(bx + 1.0, -13.0, 8.0, 14.0), Color(0.40, 0.10, 0.10, 0.6))
			EquipmentComponent.State.MOUNTING:
				draw_rect(Rect2(bx + 1.0, -13.0, 8.0, 14.0), Color(0.30, 0.30, 0.10, 0.4))


# ── Portable O2 refill station ────────────────────────────────────────────────

func _draw_o2_refill() -> void:
	var s := _equipment.state
	var body_c := Color(0.20, 0.35, 0.55)
	var trim_c := Color(0.50, 0.72, 1.00)
	match s:
		EquipmentComponent.State.FAILED:
			body_c = Color(0.40, 0.18, 0.18); trim_c = Color(0.70, 0.30, 0.28)
		EquipmentComponent.State.REPAIRING:
			body_c = Color(0.35, 0.28, 0.12); trim_c = Color(0.72, 0.58, 0.22)

	# Base platform
	draw_rect(Rect2(-14.0, 4.0, 28.0, 5.0), Color(0.30, 0.32, 0.38))
	# Main cylinder body
	draw_rect(Rect2(-8.0, -14.0, 16.0, 18.0), body_c)
	draw_rect(Rect2(-8.0, -14.0, 16.0, 18.0), trim_c, false, 0.8)
	# Dome top
	draw_arc(Vector2(0.0, -14.0), 8.0, PI, TAU, 12, body_c, 8.0)
	draw_arc(Vector2(0.0, -14.0), 8.0, PI, TAU, 12, trim_c, 0.8)
	# Valve nozzle on top
	draw_rect(Rect2(-2.0, -22.0, 4.0, 8.0), trim_c.darkened(0.2))
	draw_rect(Rect2(-5.0, -24.0, 10.0, 3.0), trim_c.darkened(0.1))
	# Pressure gauge circle
	draw_circle(Vector2(0.0, -4.0), 4.5, Color(0.10, 0.12, 0.18))
	draw_arc(Vector2(0.0, -4.0), 4.5, 0.0, TAU, 16, trim_c, 0.7)
	# Hose connector on side
	draw_line(Vector2(8.0, -2.0), Vector2(13.0, -2.0), trim_c, 1.5)
	draw_circle(Vector2(13.0, -2.0), 2.5, trim_c.darkened(0.3))

	match s:
		EquipmentComponent.State.OPERATIONAL:
			# Pulsing blue glow
			var ha := 0.08 + 0.06 * sin(_pulse)
			draw_circle(Vector2.ZERO, 22.0, Color(0.30, 0.55, 1.00, ha))
			# Gauge fill animated
			var ga := -PI * 0.75 + _pulse * 0.3
			draw_arc(Vector2(0.0, -4.0), 3.2, -PI * 0.75, ga, 10, Color(0.35, 0.75, 1.00, 0.9), 1.2)
		EquipmentComponent.State.FAILED:
			draw_line(Vector2(-8.0, -14.0), Vector2(8.0, 4.0),
				Color(1.0, 0.25, 0.20, 0.80), 1.2)
			draw_line(Vector2(8.0, -14.0),  Vector2(-8.0, 4.0),
				Color(1.0, 0.25, 0.20, 0.80), 1.2)
		EquipmentComponent.State.MOUNTING:
			for i in 12:
				var t := float(i) / 12.0
				if t > _progress:
					break
				var a := t * TAU
				draw_circle(Vector2(cos(a), sin(a)) * 22.0, 1.2,
					Color(0.85, 0.85, 0.30, 0.8))


# ── Generic overlay ───────────────────────────────────────────────────────────

func _draw_generic_overlay() -> void:
	match _equipment.state:
		EquipmentComponent.State.MOUNTING:
			draw_circle(Vector2.ZERO, 14.0, Color(0.85, 0.85, 0.30, 0.15))
		EquipmentComponent.State.OPERATIONAL:
			draw_circle(Vector2.ZERO, 18.0, Color(0.20, 0.85, 0.50, 0.10 + 0.06 * sin(_pulse)))
		EquipmentComponent.State.FAILED:
			draw_circle(Vector2.ZERO, 14.0, Color(1.0, 0.25, 0.20, 0.20))
		EquipmentComponent.State.REPAIRING:
			draw_circle(Vector2.ZERO, 14.0, Color(1.00, 0.65, 0.10, 0.15))


# ── Status bar ────────────────────────────────────────────────────────────────

func _draw_status_bar() -> void:
	if _show_bar:
		var col := Color(0.20, 0.85, 0.35)
		if _health < 0.5:  col = Color(0.88, 0.58, 0.15)
		if _health < 0.2:  col = Color(0.85, 0.20, 0.20)
		_draw_bar(_health, col)
	elif _progress > 0.0 and not _equipment.is_operational():
		_draw_bar(_progress, Color(0.85, 0.85, 0.30))


func _draw_bar(pct: float, col: Color) -> void:
	const W := 28.0; const H := 3.0; const Y := -24.0
	draw_rect(Rect2(-W * 0.5 - 1.0, Y - 1.0, W + 2.0, H + 2.0), Color(0.0, 0.0, 0.0, 0.72))
	draw_rect(Rect2(-W * 0.5, Y, W, H), Color(0.10, 0.12, 0.16, 0.90))
	if pct > 0.0:
		draw_rect(Rect2(-W * 0.5, Y, W * clampf(pct, 0.0, 1.0), H), col)


# ── Helpers ───────────────────────────────────────────────────────────────────

func _db_entry() -> Variant:
	var e: Variant = Global.get_item(item_data.get("id", ""))
	if e != null:
		return e
	for entry in Global.items_db:
		if entry.get("name", "") == item_data.get("name", ""):
			return entry
	return null
