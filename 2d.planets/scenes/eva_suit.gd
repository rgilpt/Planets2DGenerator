class_name EvaSuit
extends Node2D

const MAX_OXYGEN := 100.0

var depletion_rate:  float = 0.5    # units/s — loaded from balance.json
var critical_thresh: float = 0.20   # 0–1 fraction — loaded from balance.json

@onready var sprite: Sprite2D = $Sprite2D

signal oxygen_changed(pct: float)
signal oxygen_critical
signal oxygen_depleted

var oxygen: float = MAX_OXYGEN
var active: bool = false
var _critical_fired: bool = false


func _ready() -> void:
	depletion_rate  = Global.bget("oxygen", "suit_depletion_rate",     0.5)
	critical_thresh = Global.bget("oxygen", "suit_critical_threshold", 0.20)


func setup(role: String) -> void:
	sprite.frame = _frame_for_role(role)


## Begin oxygen depletion — call when landing on a planet surface.
func activate() -> void:
	active = true


## Stop oxygen depletion — call when back aboard the spacecraft.
func deactivate() -> void:
	active = false


## Refill by amount units (clamped to MAX_OXYGEN).
func refill(amount: float) -> void:
	oxygen = minf(oxygen + amount, MAX_OXYGEN)
	_critical_fired = false
	oxygen_changed.emit(oxygen / MAX_OXYGEN)


func get_pct() -> float:
	return oxygen / MAX_OXYGEN


func _process(delta: float) -> void:
	if not active or oxygen <= 0.0:
		return
	oxygen = maxf(0.0, oxygen - depletion_rate * delta * Global.time_scale)
	var pct := oxygen / MAX_OXYGEN
	oxygen_changed.emit(pct)
	if pct <= critical_thresh and not _critical_fired:
		_critical_fired = true
		oxygen_critical.emit()
	if oxygen <= 0.0:
		oxygen_depleted.emit()


func _frame_for_role(role: String) -> int:
	match role.to_lower():
		"commander", "pilot":
			return 0
		"engineer":
			return 1
		"scientist", "medic", "biologist":
			return 2
		"fighter", "handyman", "stocker":
			return 3
	return 0
