class_name FSMPathFinding
extends Node

@export var actor: CharacterBody2D = null
@export var navigation_agent: NavigationAgent2D = null
@export var target: Node2D = null

var name_state = "PathFinding"

# Optional callback invoked once when the destination is reached.
# Cleared immediately after firing so it never executes twice.
var _on_arrived: Callable = Callable()

# True while we have a destination set.
var _has_target: bool = false

var _has_linked_state = null

# Stuck detection: if the NPC doesn't move STUCK_MIN_PX pixels within
# STUCK_TIMEOUT_MS milliseconds, we give up and ask for the next action.
const STUCK_TIMEOUT_MS := 2000
const STUCK_MIN_PX     := 2.0

var _last_moved_msec: int  = 0
var _last_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	# npc.gd already connects velocity_computed — do NOT connect again here.
	pass


func set_target(new_target: Node2D) -> void:
	target = new_target
	set_movement_target(target.global_position)   # must be global, not local


func set_target_position(pos: Vector2) -> void:
	target = null
	set_movement_target(pos)


func action_state() -> void:
	if not _has_target:
		var state = get_parent().get_state_name("idle")
		get_parent().set_state(state)
		return

	if navigation_agent.is_navigation_finished():
		_finish_navigation()
		return

	# Stuck detection
	var current_pos := actor.global_position
	if current_pos.distance_to(_last_position) > STUCK_MIN_PX:
		_last_moved_msec = Time.get_ticks_msec()
		_last_position   = current_pos
	elif Time.get_ticks_msec() - _last_moved_msec > STUCK_TIMEOUT_MS:
		_finish_navigation()
		return

	var next_path_position: Vector2 = navigation_agent.get_next_path_position()
	var new_velocity: Vector2 = (next_path_position - actor.global_position).normalized() * actor.speed
	if navigation_agent.avoidance_enabled:
		navigation_agent.set_velocity(new_velocity)
	else:
		actor._on_velocity_computed(new_velocity)


## on_arrived is an optional Callable fired once when the destination is reached.
func set_movement_target(movement_target: Vector2,
		on_arrived: Callable = Callable()) -> void:
	_on_arrived      = on_arrived
	_has_target      = true
	_last_moved_msec = Time.get_ticks_msec()
	_last_position   = actor.global_position if actor != null else Vector2.ZERO
	navigation_agent.target_position = movement_target


func _finish_navigation() -> void:
	_has_target = false
	target      = null
	if _on_arrived.is_valid():
		var cb := _on_arrived
		_on_arrived = Callable()   # clear before calling to prevent re-entry
		cb.call()
	#get_parent().change_state()
