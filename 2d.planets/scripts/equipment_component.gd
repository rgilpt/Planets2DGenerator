class_name EquipmentComponent
extends Node

## Lifecycle manager for placed field equipment (miners, solar panels, batteries…).
## Attach as a child of any Node2D that represents a placed item on the surface.
##
## States
##   MOUNTING    — install timer counting down; equipment not yet active.
##   OPERATIONAL — running; failure countdown in progress.
##   FAILED      — halted; awaiting a repair interaction.
##   REPAIRING   — repair timer counting down; equipment still halted.
##
## Engineering skill influence  (eng_prof = level / MAX_LEVEL, range 0.01–1.0)
##   Mount time    = base × (2.0 − eng_prof)   → Lv 1: ≈2× slower   Lv100: 1× base
##   MTBF          = base × (0.5 + eng_prof × 2.5)
##                                              → Lv 1: 0.525× base  Lv100: 3× base
##   Repair time   = base × (2.0 − eng_prof)   → same curve as mount

enum State { MOUNTING, OPERATIONAL, FAILED, REPAIRING }

# ── Signals ───────────────────────────────────────────────────────────────────

signal mount_completed
signal equipment_failed
signal repair_completed
## 0.0 → 1.0 during mounting.
signal mount_progress_changed(pct: float)
## 0.0 → 1.0 during repair.
signal repair_progress_changed(pct: float)
## 1.0 = fresh / just repaired.  0.0 = failed.
signal health_changed(pct: float)

# ── Configuration (populated by setup()) ─────────────────────────────────────

## Base install duration in real seconds (no skill modifier).
var mount_time_base:  float = 5.0
## Base mean-time-between-failures in real seconds.
var mtbf_base:        float = 1200.0
## Base repair duration in real seconds (no skill modifier).
var repair_time_base: float = 6.0

# ── Runtime ───────────────────────────────────────────────────────────────────

var state: State = State.MOUNTING

var _placer_skills:   SkillComponent = null
var _repairer_skills: SkillComponent = null

var _mount_elapsed:   float = 0.0
var _mount_duration:  float = 0.0

var _failure_elapsed: float = 0.0
var _failure_at:      float = 0.0
var _health:          float = 1.0

var _repair_elapsed:  float = 0.0
var _repair_duration: float = 0.0


# ── Public API ────────────────────────────────────────────────────────────────

## Initialise from item data and begin the mounting countdown.
## Call this after the node is in the scene tree.
func setup(item_data: Dictionary, skills: SkillComponent) -> void:
	mount_time_base  = float(item_data.get("mount_time_base",  Global.bget("equipment", "default_mount_time",  5.0)))
	mtbf_base        = float(item_data.get("mtbf_base",        Global.bget("equipment", "default_mtbf",        1200.0)))
	repair_time_base = float(item_data.get("repair_time_base", Global.bget("equipment", "default_repair_time", 6.0)))
	_placer_skills   = skills
	var eng_prof := _eng_prof(skills)
	_mount_duration  = mount_time_base * (2.0 - eng_prof)
	_mount_elapsed   = 0.0
	state = State.MOUNTING


## Begin repairing a failed unit.  skills is the repairing character's component.
## Silently ignored if the equipment is not in the FAILED state.
func begin_repair(skills: SkillComponent) -> void:
	if state != State.FAILED:
		return
	_repairer_skills = skills
	var eng_prof := _eng_prof(skills)
	_repair_duration = repair_time_base * (2.0 - eng_prof)
	_repair_elapsed  = 0.0
	state = State.REPAIRING


func is_operational() -> bool:
	return state == State.OPERATIONAL


func is_failed() -> bool:
	return state == State.FAILED


## 0.0 → 1.0 fraction of mounting complete.
func get_mount_progress() -> float:
	if _mount_duration <= 0.0:
		return 1.0
	return clampf(_mount_elapsed / _mount_duration, 0.0, 1.0)


## 0.0 → 1.0 fraction of repair complete.
func get_repair_progress() -> float:
	if _repair_duration <= 0.0:
		return 1.0
	return clampf(_repair_elapsed / _repair_duration, 0.0, 1.0)


## 1.0 = healthy.  0.0 = failed.
func get_health() -> float:
	return _health


## Instantly fail this equipment (disaster, environment, etc.).
## Silently ignored when already failed or still mounting.
func force_fail() -> void:
	if state == State.FAILED or state == State.MOUNTING:
		return
	_failure_elapsed = _failure_at
	_health          = 0.0
	state            = State.FAILED
	health_changed.emit(0.0)
	equipment_failed.emit()


## Consume `fraction` (0–1) of the remaining MTBF in one go.
## Triggers force_fail() when health reaches 0.
func accelerate_failure(fraction: float) -> void:
	if state != State.OPERATIONAL:
		return
	_failure_elapsed += _failure_at * clampf(fraction, 0.0, 1.0)
	if _failure_elapsed >= _failure_at:
		force_fail()
	else:
		_health = clampf(1.0 - _failure_elapsed / _failure_at, 0.0, 1.0)
		health_changed.emit(_health)


# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _process(delta: float) -> void:
	match state:
		State.MOUNTING:    _tick_mount(delta)
		State.OPERATIONAL: _tick_operational(delta)
		State.REPAIRING:   _tick_repair(delta)


# ── Private ───────────────────────────────────────────────────────────────────

func _tick_mount(delta: float) -> void:
	_mount_elapsed = minf(_mount_elapsed + delta, _mount_duration)
	mount_progress_changed.emit(get_mount_progress())
	if _mount_elapsed >= _mount_duration:
		_enter_operational(_placer_skills)
		mount_completed.emit()


func _tick_operational(delta: float) -> void:
	_failure_elapsed += delta
	_health = clampf(1.0 - _failure_elapsed / _failure_at, 0.0, 1.0)
	health_changed.emit(_health)
	if _failure_elapsed >= _failure_at:
		state   = State.FAILED
		_health = 0.0
		health_changed.emit(0.0)
		equipment_failed.emit()


func _tick_repair(delta: float) -> void:
	_repair_elapsed = minf(_repair_elapsed + delta, _repair_duration)
	repair_progress_changed.emit(get_repair_progress())
	if _repair_elapsed >= _repair_duration:
		_enter_operational(_repairer_skills)
		repair_completed.emit()


## Transition into OPERATIONAL, computing MTBF from the given skill set.
func _enter_operational(skills: SkillComponent) -> void:
	var eng_prof     := _eng_prof(skills)
	_failure_at      = mtbf_base * (0.5 + eng_prof * 2.5) \
		* Global.bget("equipment", "mtbf_multiplier", 1.0)
	_failure_elapsed = 0.0
	_health          = 1.0
	state            = State.OPERATIONAL
	health_changed.emit(1.0)


## Capture full runtime state for save/load.
func serialize() -> Dictionary:
	return {
		"state":          State.keys()[state],
		"mount_time_base":  mount_time_base,
		"mtbf_base":        mtbf_base,
		"repair_time_base": repair_time_base,
		"mount_elapsed":   _mount_elapsed,
		"mount_duration":  _mount_duration,
		"failure_elapsed": _failure_elapsed,
		"failure_at":      _failure_at,
		"health":          _health,
		"repair_elapsed":  _repair_elapsed,
		"repair_duration": _repair_duration,
	}


## Restore runtime state from a previously serialized dictionary.
## Call after the node is in the tree (setup() will have already run; this overwrites it).
func deserialize(data: Dictionary) -> void:
	match data.get("state", "MOUNTING"):
		"OPERATIONAL": state = State.OPERATIONAL
		"FAILED":      state = State.FAILED
		"REPAIRING":   state = State.REPAIRING
		_:             state = State.MOUNTING

	mount_time_base  = float(data.get("mount_time_base",  mount_time_base))
	mtbf_base        = float(data.get("mtbf_base",        mtbf_base))
	repair_time_base = float(data.get("repair_time_base", repair_time_base))

	_mount_elapsed   = float(data.get("mount_elapsed",   0.0))
	_mount_duration  = float(data.get("mount_duration",  0.0))
	_failure_elapsed = float(data.get("failure_elapsed", 0.0))
	_failure_at      = float(data.get("failure_at",      mtbf_base))
	_health          = float(data.get("health",          1.0))
	_repair_elapsed  = float(data.get("repair_elapsed",  0.0))
	_repair_duration = float(data.get("repair_duration", 0.0))

	health_changed.emit(_health)


## Safe engineering proficiency: returns 0.01 when skills is null or unset.
func _eng_prof(skills: SkillComponent) -> float:
	if skills == null:
		return 0.01
	return skills.get_proficiency(SkillComponent.ENGINEERING)
