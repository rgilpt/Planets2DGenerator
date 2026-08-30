class_name HydroponicsSoil
extends TileMapLayer

## Small tillable soil grid for the hydroponics bay.
##
## The spacecraft interior uses native-pixel coordinates (rooms are ~20px
## wide — see data/spacecraft_rooms.json), nowhere near the 32px tile grid
## used by planet surfaces, so this is a dedicated, tiny-scale tileset built
## entirely in code rather than a hand-authored planet-style TileSet resource.
##
## Two tile states per cell: bare floor (not plantable) and tilled soil
## (plantable). Worked with the Hoe (see spacecraft_base.gd's "hoe" action
## handler); plant.gd reads cell state via is_in_group("HydroponicsSoil").
##
## The untilled tile is fully transparent — filling the room with it doesn't
## alter the existing background art at all. Only tilled cells draw anything,
## so the visual footprint of a till is a single small patch, not the whole
## room. Reskin assets/hydroponics_soil.png to restyle the tilled patch —
## it must be laid out as two tiles side by side, untilled then tilled, each
## exactly tile_width × tile_height (so the full image is
## (tile_width * 2) × tile_height). Changing tile_width/tile_height here
## without resizing that image will slice it wrong.

signal tilled(cell: Vector2i)

## Size of a single tile, in world pixels. Independent width/height are
## supported (tiles don't have to be square) — just keep
## assets/hydroponics_soil.png sized to match (see note above).
@export var tile_width: int = 8
@export var tile_height: int = 8

const TILE_UNTILLED := Vector2i(0, 0)
const TILE_TILLED   := Vector2i(1, 0)

## Hydroponics bay bounds, local to this node's parent — matches
## data/spacecraft_rooms.json "hydroponics_bay".bounds. Tilling and planting
## are only permitted inside this rect.
##
## Measured 2026-08-19 against the actual dirt/water room art using the old
## (wrong) bounds rect as an on-screen ruler — the room this used to point at
## turned out to be the corridor next to the shuttle bay, not hydroponics.
@export var bounds: Rect2 = Rect2(-36.0, -58.0, 64.0, 46.0)

## Draws a bright outline of `bounds` so it's visible against the room art —
## bounds confirmed correct 2026-08-19, so this defaults off. Flip back to
## true if the room geometry ever needs re-checking.
@export var show_debug_outline: bool = false

## How long tilled-but-unplanted soil stays workable before it dries out and
## needs re-tilling. Soil with a live plant on it never decays. Keeps players
## from mass-tilling a whole field far ahead of actually planting it.
@export var untended_decay_seconds: float = 90.0
const DECAY_CHECK_INTERVAL := 2.0

var _tilled_since: Dictionary = {}   # Vector2i cell → seconds (Time.get_ticks_msec/1000)
var _decay_check_accum: float = 0.0


func _ready() -> void:
	add_to_group("HydroponicsSoil")
	tile_set = _build_tile_set()
	_fill_floor()
	if show_debug_outline:
		var outline := _DebugOutline.new()
		outline.bounds = bounds
		outline.z_index = 100   # own high z-index — the floor tiles stay at
								# the parent's low z-index (usually below the
								# ship's opaque background art), so a debug
								# rect drawn at that same depth is invisible.
		add_child(outline)


## Small always-on-top child purely for the calibration outline — keeps the
## debug visual decoupled from the tile layer's own (intentionally low)
## z-index used for actual floor rendering.
class _DebugOutline extends Node2D:
	var bounds: Rect2 = Rect2()

	func _draw() -> void:
		draw_rect(bounds, Color(1.0, 0.0, 1.0, 0.95), false, 1.0)
		draw_circle(bounds.get_center(), 1.5, Color(1.0, 0.0, 1.0, 0.95))


func _build_tile_set() -> TileSet:
	var tex := load("res://assets/hydroponics_soil.png") as Texture2D
	var source := TileSetAtlasSource.new()
	source.texture = tex
	source.texture_region_size = Vector2i(tile_width, tile_height)
	source.create_tile(TILE_UNTILLED)
	source.create_tile(TILE_TILLED)

	var ts := TileSet.new()
	ts.tile_size = Vector2i(tile_width, tile_height)
	ts.add_source(source, 0)
	return ts


func _fill_floor() -> void:
	var top_left := local_to_map(bounds.position)
	var bottom_right := local_to_map(bounds.position + bounds.size)
	for x in range(top_left.x, bottom_right.x + 1):
		for y in range(top_left.y, bottom_right.y + 1):
			set_cell(Vector2i(x, y), 0, TILE_UNTILLED)
	# Re-apply any cells tilled before this node was last torn down (e.g. a
	# trip to the surface unloads spacecraft_base entirely) — Global is the
	# only thing that actually survives that round trip. Restored cells get a
	# fresh decay window rather than being judged against whenever they were
	# originally tilled, which could be an entire play session ago.
	var now := Time.get_ticks_msec() / 1000.0
	for cell: Vector2i in Global.hydroponics_tilled:
		set_cell(cell, 0, TILE_TILLED)
		_tilled_since[cell] = now


## Tills the cell under the given position (local to this node's parent).
## Returns false without effect if the position falls outside the bay.
func till_at(local_pos: Vector2) -> bool:
	if not bounds.has_point(local_pos):
		return false
	var cell := local_to_map(local_pos)
	set_cell(cell, 0, TILE_TILLED)
	if not Global.hydroponics_tilled.has(cell):
		Global.hydroponics_tilled.append(cell)
	_tilled_since[cell] = Time.get_ticks_msec() / 1000.0
	tilled.emit(cell)
	return true


## True if local_pos is on or near tilled soil. Checks the surrounding 3×3
## block of cells, not just the one exact cell under the point — at an 8px
## tile size that single cell is a tiny target, and requiring pixel-perfect
## positioning made planting feel broken even when standing on a tilled
## patch.
func is_tilled_at(local_pos: Vector2) -> bool:
	if not bounds.has_point(local_pos):
		return false
	var center_cell := local_to_map(local_pos)
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if get_cell_atlas_coords(center_cell + Vector2i(dx, dy)) == TILE_TILLED:
				return true
	return false


func _process(delta: float) -> void:
	_decay_check_accum += delta
	if _decay_check_accum < DECAY_CHECK_INTERVAL:
		return
	_decay_check_accum = 0.0
	_check_decay()


## Reverts any tilled cell that's been sitting empty (no live plant on it)
## longer than untended_decay_seconds back to bare floor.
func _check_decay() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var to_revert: Array[Vector2i] = []
	for cell: Vector2i in _tilled_since:
		if now - _tilled_since[cell] < untended_decay_seconds:
			continue
		if _has_live_plant_on(cell):
			continue
		to_revert.append(cell)

	for cell in to_revert:
		set_cell(cell, 0, TILE_UNTILLED)
		Global.hydroponics_tilled.erase(cell)
		_tilled_since.erase(cell)
	if not to_revert.is_empty():
		print("[Hydroponics] %d untended patch(es) dried out — needs re-tilling." % to_revert.size())


func _has_live_plant_on(cell: Vector2i) -> bool:
	var cell_center := to_global(map_to_local(cell))
	var radius: float = maxf(tile_width, tile_height) * 0.75
	for node in get_tree().get_nodes_in_group("Plant"):
		var p := node as Plant
		if p == null or p.is_dead:
			continue
		if p.global_position.distance_to(cell_center) <= radius:
			return true
	return false
