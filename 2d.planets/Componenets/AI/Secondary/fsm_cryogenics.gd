class_name FSMCryogenics
extends Node

## FSM state: navigate to the nearest available cryogenics pod and wait there
## until Global.go_to_cryogenics is turned off.
##
## Transition into this state is driven externally by ai.gd when it detects
## that Global.go_to_cryogenics has become true.  The NPC walks to the pod,
## registers on it (so other NPCs don't claim the same slot), then idles inside
## until the order is lifted — at which point it unregisters and hands control
## back to the neural-network selector via change_state().

@export var actor:           CharacterBody2D  = null
@export var navigation_agent: NavigationAgent2D = null
@export var spacecraft_main = null

var name_state := "cryogenics"

enum _Phase { INIT, NAVIGATING, IN_POD }

var _phase:      _Phase  = _Phase.INIT
var _target_pod: Machine = null

var _no_machine_until_msec: int = 0
const NO_MACHINE_RETRY_MS := 10_000


func action_state() -> void:
	match _phase:
		_Phase.INIT:       _begin()
		_Phase.NAVIGATING: _navigate()
		_Phase.IN_POD:     _tick_pod()


# ── Phase: find and reserve a cryogenics pod ──────────────────────────────────

func _begin() -> void:
	# Order was lifted before we re-entered; stay idle until the NN replaces us.
	if not Global.go_to_cryogenics:
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	if Time.get_ticks_msec() < _no_machine_until_msec:
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	var pod: Machine = _find_pod()
	if pod == null:
		_no_machine_until_msec = Time.get_ticks_msec() + NO_MACHINE_RETRY_MS
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	if not pod.register_actor(actor):
		_no_machine_until_msec = Time.get_ticks_msec() + NO_MACHINE_RETRY_MS
		if actor != null:
			actor.velocity = Vector2.ZERO
		return

	_target_pod = pod
	_phase = _Phase.NAVIGATING


# ── Phase: walk to the pod ────────────────────────────────────────────────────

func _navigate() -> void:
	if not is_instance_valid(_target_pod):
		_abort()
		return

	var path_state: FSMPathFinding = get_parent().get_state_name("PathFinding")
	if path_state == null:
		_abort()
		return

	path_state.set_movement_target(_target_pod.global_position, _on_arrived_at_pod)
	path_state.target = _target_pod
	get_parent().set_state(path_state)
	get_parent().force_action_state()


func _on_arrived_at_pod() -> void:
	if actor != null:
		actor.velocity = Vector2.ZERO
	_set_cryo_vitals(true)
	_phase = _Phase.IN_POD


# ── Phase: idle in pod until order is lifted ──────────────────────────────────

func _tick_pod() -> void:
	if actor != null:
		actor.velocity = Vector2.ZERO

	if not Global.go_to_cryogenics:
		_leave_pod()


# ── Helpers ───────────────────────────────────────────────────────────────────

func _leave_pod() -> void:
	if _target_pod != null:
		_target_pod.unregister_actor(actor)
	_phase      = _Phase.INIT
	_target_pod = null
	_set_cryo_vitals(false)
	get_parent().change_state()


func _abort() -> void:
	if _target_pod != null:
		_target_pod.unregister_actor(actor)
	_target_pod = null
	_phase      = _Phase.INIT
	_no_machine_until_msec = Time.get_ticks_msec() + NO_MACHINE_RETRY_MS
	_set_cryo_vitals(false)
	if actor != null:
		actor.velocity = Vector2.ZERO


func _set_cryo_vitals(value: bool) -> void:
	var npc := actor as NPC
	if npc != null and npc.vitals != null:
		npc.vitals.in_cryogenics = value
		if not value:
			# Waking from cryosleep has an immediate mood cost (grogginess).
			npc.vitals.restore_mood(-Global.bget("mood", "cryo_wake_npc_cost", 15.0))


func _find_pod() -> Machine:
	if spacecraft_main == null or not spacecraft_main.has_method("get_nearest_machine"):
		return null
	return spacecraft_main.get_nearest_machine(
		"enter_cryogenics", actor.global_position, true)
