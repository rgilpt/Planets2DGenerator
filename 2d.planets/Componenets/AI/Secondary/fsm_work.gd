class_name FSMWork
extends Node

@export var actor: CharacterBody2D = null
@export var navigation_agent: NavigationAgent2D = null
@export var memory_locations: MemoryLocations = null
@export var spacecraft_main = null

var name_state = "work"

## Machine currently reserved by this NPC (released at the start of the next work cycle).
var _reserved_machine: Machine = null

var _no_machine_until_msec: int = 0
const NO_MACHINE_RETRY_MS := 20_000


func _ready() -> void:
	pass


func action_state() -> void:
	if Time.get_ticks_msec() < _no_machine_until_msec:
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	# Safety net: release any slot that wasn't cleared by _on_arrived_at_work
	# (e.g. if the NPC got stuck and the callback never fired).
	_release_reserved()

	var work_target := _find_work_target()
	if work_target == null:
		_no_machine_until_msec = Time.get_ticks_msec() + NO_MACHINE_RETRY_MS
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	# Reserve a slot before navigating so other NPCs see it as occupied.
	if not work_target.register_actor(actor):
		if memory_locations != null:
			memory_locations.remove_memory(work_target)
		get_parent().change_state()
		return

	_reserved_machine = work_target

	get_parent().previous_state = self

	var path_state: FSMPathFinding = get_parent().get_state_name("PathFinding")
	if path_state == null:
		var dir := work_target.global_position - actor.global_position
		actor.velocity = Vector2.ZERO if dir.length() < 20.0 \
				else dir.normalized() * actor.get("speed")
		return

	# Release the slot on arrival, not at the start of the next work cycle.
	# This prevents the machine from being blocked while the NPC eats/sleeps.
	path_state.set_movement_target(work_target.global_position, _on_arrived_at_work)
	path_state.target = work_target
	get_parent().set_state(path_state)
	get_parent().force_action_state()


func _on_arrived_at_work() -> void:
	_release_reserved()


# ── Helpers ───────────────────────────────────────────────────────────────────

func _find_work_target() -> Machine:
	var target: Machine = null

	if memory_locations != null:
		target = memory_locations.get_work_location()

	if target == null and spacecraft_main != null and spacecraft_main.has_method("get_random_work_machine"):
		target = spacecraft_main.get_random_work_machine()
		if target != null and memory_locations != null:
			memory_locations.add_memory(
				target.position, memory_locations.Types.INTERACTABLE, target, "work")

	return target


func _release_reserved() -> void:
	if _reserved_machine != null:
		_reserved_machine.unregister_actor(actor)
		_reserved_machine = null
