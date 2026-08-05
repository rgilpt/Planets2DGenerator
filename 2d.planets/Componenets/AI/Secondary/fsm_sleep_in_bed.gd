class_name FSMSleepInBed
extends Node

## FSM state: navigate to the nearest available bed, sleep for SLEEP_DURATION_MS
## real-time milliseconds, then restore daily stamina and HP.
##
## Navigation is handled inline (not via FSMPathFinding) so the state persists
## through the full sleep cycle without handing off to the action selector mid-sleep.

@export var actor: CharacterBody2D = null
@export var navigation_agent: NavigationAgent2D = null
@export var memory_locations: MemoryLocations = null
@export var spacecraft_main = null

var name_state := "sleep_in_bed"

const SLEEP_DURATION_MS := 8_000   ## real-time milliseconds at the bed
const HP_RESTORE        := 10.0
const ARRIVE_DISTANCE   := 20.0
const STUCK_TIMEOUT_MS  := 3_000
const STUCK_MIN_PX      := 2.0

enum _Phase { INIT, NAVIGATING, SLEEPING }

var _phase:           _Phase  = _Phase.INIT
var _target_bed:      Machine = null
var _sleep_end_msec:  int     = 0
var _last_moved_msec: int     = 0
var _last_position:   Vector2 = Vector2.ZERO

var _no_machine_until_msec: int = 0
const NO_MACHINE_RETRY_MS := 20_000


func action_state() -> void:
	match _phase:
		_Phase.INIT:       _begin()
		_Phase.NAVIGATING: _navigate()
		_Phase.SLEEPING:   _tick_sleep()


# ── Phase: find and reserve a bed ─────────────────────────────────────────────

func _begin() -> void:
	if Time.get_ticks_msec() < _no_machine_until_msec:
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	var bed: Machine = _find_available_bed()
	if bed == null:
		_no_machine_until_msec = Time.get_ticks_msec() + NO_MACHINE_RETRY_MS
		if actor != null:
			actor.velocity = Vector2.ZERO
		return
	if not bed.register_actor(actor):
		get_parent().change_state()
		return
	_target_bed = bed
	if navigation_agent != null:
		navigation_agent.target_position = bed.global_position
	_last_moved_msec = Time.get_ticks_msec()
	_last_position   = actor.global_position if actor != null else Vector2.ZERO
	_phase = _Phase.NAVIGATING


# ── Phase: walk to the bed ─────────────────────────────────────────────────────

func _navigate() -> void:
	if not is_instance_valid(_target_bed):
		_abort()
		return
	if navigation_agent == null:
		_abort()
		return
	var path_state: FSMPathFinding = get_parent().get_state_name("PathFinding")
	path_state.set_movement_target(_target_bed.global_position, _on_arrived_at_bed)
	path_state.target = _target_bed
	get_parent().set_state(path_state)
	get_parent().force_action_state()
	
	#var pos := actor.global_position
	#if pos.distance_to(_last_position) > STUCK_MIN_PX:
		#_last_moved_msec = Time.get_ticks_msec()
		#_last_position   = pos
#
	#var dist    := pos.distance_to(_target_bed.global_position)
	#var stuck   := Time.get_ticks_msec() - _last_moved_msec >= STUCK_TIMEOUT_MS
	#var arrived := dist <= ARRIVE_DISTANCE \
			#or navigation_agent.is_navigation_finished() \
			#or stuck
#
	#if arrived:
		#actor.velocity   = Vector2.ZERO
		#_sleep_end_msec  = Time.get_ticks_msec() + SLEEP_DURATION_MS
		#_phase           = _Phase.SLEEPING
		#return
#
	#var next := navigation_agent.get_next_path_position()
	#var vel  = (next - pos).normalized() * actor.speed
	#if navigation_agent.avoidance_enabled:
		#navigation_agent.set_velocity(vel)
	#else:
		#actor._on_velocity_computed(vel)

func _on_arrived_at_bed():
	actor.velocity   = Vector2.ZERO
	_sleep_end_msec  = Time.get_ticks_msec() + SLEEP_DURATION_MS
	_phase           = _Phase.SLEEPING
	return
	
# ── Phase: wait at the bed, then apply benefits ────────────────────────────────

func _tick_sleep() -> void:
	actor.velocity = Vector2.ZERO
	if Time.get_ticks_msec() < _sleep_end_msec:
		return

	var npc := actor as NPC
	if npc != null and npc.vitals != null:
		npc.vitals.sleep(8.0)
		npc.vitals.heal(HP_RESTORE)

	if _target_bed != null:
		_target_bed.unregister_actor(actor)

	_phase      = _Phase.INIT
	_target_bed = null
	get_parent().change_state()


# ── Helpers ────────────────────────────────────────────────────────────────────

func _abort() -> void:
	if _target_bed != null:
		_target_bed.unregister_actor(actor)
	_phase      = _Phase.INIT
	_target_bed = null
	get_parent().change_state()


func _find_available_bed() -> Machine:
	if spacecraft_main == null or not spacecraft_main.has_method("get_nearest_machine"):
		return null
	# During transit prefer cryogenics pods; always fall back to standard beds.
	if spacecraft_main.is_in_transit():
		var cryo = spacecraft_main.get_nearest_machine(
			"enter_cryogenics", actor.global_position, true)
		if cryo != null:
			return cryo
	return spacecraft_main.get_nearest_machine(
		"sleep_in_bed", actor.global_position, true)
