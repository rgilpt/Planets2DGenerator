class_name MovementModifierComponent
extends Node

## Combined movement speed modifier for CharacterBody2D characters.
##
## Attach as a child of the Player or any NPC.  The component automatically
## locates the world scene's terrain lookup and weather system.
##
## Usage (in _physics_process):
##   velocity = direction * speed * move_modifiers.get_modifier(global_position)
##
## Sources combined (multiplicative):
##   • Tile terrain  — rocky ground, forest, lava, mountains, etc.
##                     Read from world.get_tile_move_modifier() which is built
##                     from biome_seeds.json at planet load time.
##   • Wind penalty  — populated by WeatherSystem.get_movement_modifier() when
##                     that system is active.  Gracefully absent on the
##                     spacecraft or before WeatherSystem is implemented.

# ── Internal refs ─────────────────────────────────────────────────────────────
# Both are resolved lazily so this component's _ready() can fire before the
# world scene has finished constructing its own children.

var _world:   Node2D = null   # exposes get_tile_move_modifier(Vector2) -> float
var _weather: Node   = null   # exposes get_movement_modifier()         -> float


func _ready() -> void:
	# Host is our parent (Player / NPC); the scene root is one level above.
	var scene_root: Node = get_parent().get_parent()
	if scene_root == null:
		return
	if scene_root.has_method("get_tile_move_modifier"):
		_world = scene_root
		# WeatherSystem may be created later in world._ready() — resolve lazily.


# ── Public API ────────────────────────────────────────────────────────────────

## Returns the combined speed multiplier (0.0 – 1.0) for world_pos.
## Call once per physics frame and multiply into the character's target speed.
func get_modifier(world_pos: Vector2) -> float:
	var mod := 1.0

	if _world == null:
		return mod

	# Terrain modifier from biome tile under the character.
	mod *= _world.get_tile_move_modifier(world_pos)

	# Wind modifier — lazy-resolve WeatherSystem (built after this _ready fires).
	if _weather == null:
		_weather = _world.get_node_or_null("WeatherSystem")
	if _weather != null and _weather.has_method("get_movement_modifier"):
		mod *= _weather.get_movement_modifier()

	return mod
