class_name FSMEat
extends Node

## FSM state: navigate to the nearest EatingChair, then eat or drink on arrival.
##
## Decision (eat vs drink) is delegated to spacecraft_main.eat_food_npc(), which
## checks the NPC's current food level and calls the right path automatically.
##
## Uses FSMPathFinding's on_arrived callback so the eat/drink action fires once
## the NPC actually reaches the chair — not just when navigation starts.

@export var actor: CharacterBody2D = null
@export var navigation_agent: NavigationAgent2D = null
@export var memory_locations: MemoryLocations = null
@export var spacecraft_main = null

var name_state = "eat"

var _no_machine_until_msec: int = 0
const NO_MACHINE_RETRY_MS := 20_000


func _ready() -> void:
	pass


## Machine the NPC is currently headed to (cleared after eating).
var _target_machine: Machine = null


func action_state() -> void:
	if Time.get_ticks_msec() < _no_machine_until_msec:
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	var eat_machine: Machine = _find_eat_machine()
	if eat_machine == null:
		_no_machine_until_msec = Time.get_ticks_msec() + NO_MACHINE_RETRY_MS
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	# Reserve the seat before navigating so another NPC doesn't steal it.
	if not eat_machine.register_actor(actor):
		# Chair filled up — forget cached location and let action selector retry.
		if memory_locations != null:
			memory_locations.remove_memory(eat_machine)
		get_parent().change_state()
		return

	_target_machine = eat_machine
	get_parent().previous_state = self

	var path_state: FSMPathFinding = get_parent().get_state_name("PathFinding")
	if path_state == null:
		eat_machine.unregister_actor(actor)
		_target_machine = null
		get_parent().change_state()
		return

	path_state.set_movement_target(eat_machine.global_position, _on_arrived_at_chair)
	get_parent().set_state(path_state)
	get_parent().force_action_state()


# ── Arrival callback ──────────────────────────────────────────────────────────

func _on_arrived_at_chair() -> void:
	if spacecraft_main != null and actor is NPC:
		spacecraft_main.eat_food_npc(actor as NPC)
	# Release the seat immediately — NPC eating is instantaneous.
	if _target_machine != null:
		_target_machine.unregister_actor(actor)
		_target_machine = null


# ── Helpers ───────────────────────────────────────────────────────────────────

func _find_eat_machine() -> Machine:
	var actor_node := actor as Node2D
	if actor_node == null:
		return null

	# Check NPC memory first, but only if that chair is still available.
	if memory_locations != null:
		var mem = memory_locations.get_eat_location()
		if mem is Machine and is_instance_valid(mem) and mem.is_available():
			return mem
		# Cached chair is full or gone — forget it so we search fresh.
		if mem != null:
			memory_locations.remove_memory(mem)

	# Ask the spacecraft for the nearest available eating chair.
	if spacecraft_main == null or not spacecraft_main.has_method("get_nearest_machine"):
		return null

	var machine: Machine = spacecraft_main.get_nearest_machine(
		"eat_food", actor_node.global_position, true)

	if machine != null and memory_locations != null:
		memory_locations.add_memory(machine.position,
			memory_locations.Types.INTERACTABLE, machine, "eat_food")

	return machine
