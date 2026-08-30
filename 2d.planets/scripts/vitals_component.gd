class_name VitalsComponent
extends Node

## Living stats for any CharacterBody2D (Player or NPC).
##
## Five stats track wellbeing over time:
##   health          — hit points.  0 = dead.
##   food            — hunger.  Drains slowly; starvation drains health.
##   mood            — morale.  Drains when fatigued; restored by food/sleep/events.
##   instant_stamina — short-term exertion.  Drains while sprinting, regenerates
##                     automatically when not sprinting.  Maximum equals daily
##                     stamina (floored at 20 %) — no sleep means lower ceiling.
##   daily_stamina   — long-term fatigue.  Drains over time; only sleep restores it.
##                     < 40 % → mood penalty.   < 20 % → health penalty too.
##
## Attach as a child of the CharacterBody2D alongside SkillComponent.
## The component ticks itself via _process so callers need no per-frame glue.
##
## Sprint integration (player.gd):
##   vitals.begin_sprint()   — call while run key held
##   vitals.end_sprint()     — call when run key released
##   vitals.get_sprint_modifier()  — multiply into final speed (1.6 or 1.0)

# ── Signals ───────────────────────────────────────────────────────────────────

signal health_changed         (value: float)
signal food_changed           (value: float)
signal mood_changed           (value: float)
signal instant_stamina_changed(value: float)
signal daily_stamina_changed  (value: float)
signal breath_reserve_changed (value: float)

## Emitted once when any stat first reaches 0.
signal stat_depleted(stat_name: String)

# ── Constants ─────────────────────────────────────────────────────────────────

const MAX_HEALTH          := 100.0
const MAX_FOOD            := 100.0
const MAX_MOOD            := 100.0
const MAX_INSTANT_STAMINA := 100.0
const MAX_DAILY_STAMINA   := 100.0
const MAX_BREATH_RESERVE  := 100.0

## Daily stamina below this fraction → mood starts draining.
var DAILY_LOW_THRESHOLD:      float = 0.40

## Daily stamina below this fraction → health also drains.
var DAILY_CRITICAL_THRESHOLD: float = 0.20

## Speed multiplier applied while sprinting with stamina available.
const SPRINT_MODIFIER := 2.56

## Instant stamina maximum = daily_stamina ratio, floored at INSTANT_CAP_FLOOR.
## Example: daily at 70 % → max instant = 70 %.
##          daily at 10 % → max instant = 20 % (floor).
##          daily at  0 % → max instant = 20 % (floor).
const INSTANT_CAP_FLOOR := 0.20

# ── Drain / regen rates (units per real second) ───────────────────────────────
# All are @export so they can be tuned per character in the editor or overridden
# by game events (illness, adrenaline, starvation accelerants, etc.).

## Food consumed per second.  At default the bar empties in ~33 real minutes.
@export var food_drain_rate:            float = 0.05

## Health lost per second while food == 0 (starvation).
@export var starvation_health_drain:    float = 0.02

## Daily stamina consumed per second.  At default empties in ~83 real minutes.
## Represents accumulated fatigue; only sleep restores it.
@export var daily_drain_rate:           float = 0.02

## Mood lost per second at maximum fatigue severity (daily_stamina == 0).
## Actual drain is scaled by how far below DAILY_LOW_THRESHOLD we are.
@export var mood_fatigue_drain_rate:    float = 0.04

## Mood naturally drifts toward this value over time.
var mood_equilibrium:  float = 50.0
## Rate at which mood drifts toward equilibrium (units per second).
var mood_drift_rate:   float = 0.01

## Health lost per second at maximum fatigue severity (daily_stamina == 0).
## Only active when daily_stamina < DAILY_CRITICAL_THRESHOLD.
@export var health_fatigue_drain_rate:  float = 0.015

## Instant stamina consumed per second while sprinting.
## At default the sprint bar empties in 5 seconds of continuous running.
@export var instant_drain_rate:         float = 20.0

## Instant stamina recovered per second when not sprinting.
## At default a fully depleted bar refills in ~12.5 seconds.
@export var instant_regen_rate:         float = 8.0

## Breath reserve consumed per second while outdoors, suitless, on a breathable planet.
## Represents exertion from breathing unfiltered air. At default empties in ~5 minutes.
@export var breath_reserve_drain_rate:  float = 0.33

## Breath reserve recovered per second once back in a suit or indoors.
@export var breath_reserve_regen_rate:  float = 4.0

## Health lost per second while breath_reserve == 0 and still exposed.
@export var breath_exhaustion_drain:    float = 4.0

# ── Current stat values ───────────────────────────────────────────────────────

var health:          float = MAX_HEALTH
var food:            float = MAX_FOOD
var mood:            float = MAX_MOOD
var instant_stamina: float = MAX_INSTANT_STAMINA
var daily_stamina:   float = MAX_DAILY_STAMINA
var breath_reserve:  float = MAX_BREATH_RESERVE

# ── Sprint state ──────────────────────────────────────────────────────────────

## True while the run key is held AND instant stamina remains.
## Automatically set to false when stamina runs out.
var is_sprinting: bool = false

## When true, food and daily_stamina do not drain (cryogenic suspension).
var in_cryogenics: bool = false

## True while outdoors, suitless, and breathing safe (oxygenated, non-toxic) air.
## Drains breath_reserve; set externally each frame via begin/end_unprotected_breathing().
var _breathing_unprotected: bool = false


# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	food_drain_rate           = Global.bget("vitals", "food_drain_rate",           food_drain_rate)
	starvation_health_drain   = Global.bget("vitals", "starvation_drain",          starvation_health_drain)
	daily_drain_rate          = Global.bget("vitals", "daily_drain_rate",          daily_drain_rate)
	mood_fatigue_drain_rate   = Global.bget("vitals", "mood_fatigue_drain_rate",   mood_fatigue_drain_rate)
	health_fatigue_drain_rate = Global.bget("vitals", "health_fatigue_drain_rate", health_fatigue_drain_rate)
	instant_drain_rate        = Global.bget("vitals", "sprint_drain_rate",         instant_drain_rate)
	instant_regen_rate        = Global.bget("vitals", "sprint_regen_rate",         instant_regen_rate)
	breath_reserve_drain_rate = Global.bget("oxygen", "breath_reserve_drain_rate", breath_reserve_drain_rate)
	breath_reserve_regen_rate = Global.bget("oxygen", "breath_reserve_regen_rate", breath_reserve_regen_rate)
	breath_exhaustion_drain   = Global.bget("oxygen", "breath_exhaustion_drain",   breath_exhaustion_drain)
	DAILY_LOW_THRESHOLD       = Global.bget("vitals", "daily_low_threshold",       DAILY_LOW_THRESHOLD)
	DAILY_CRITICAL_THRESHOLD  = Global.bget("vitals", "daily_critical_threshold",  DAILY_CRITICAL_THRESHOLD)
	mood_equilibrium          = Global.bget("mood",   "equilibrium",               mood_equilibrium)
	mood_drift_rate           = Global.bget("mood",   "drift_rate",                mood_drift_rate)


func _process(delta: float) -> void:
	var t := delta * Global.time_scale   # time-warped delta for slow drains
	if not in_cryogenics:
		_tick_food(t)
		_tick_daily_stamina(t)
		_tick_mood_drift(t)
	_tick_daily_stamina_effects(t)
	_tick_instant_stamina(delta)         # sprint stamina is always real-time
	_tick_breath_reserve(t)


# ── Public API ────────────────────────────────────────────────────────────────

## Start sprinting.  Call every frame the run key is held.
## Has no effect if instant stamina is already depleted.
func begin_sprint() -> void:
	if instant_stamina > 0.0:
		is_sprinting = true


## Stop sprinting.  Call when the run key is released.
func end_sprint() -> void:
	is_sprinting = false


## Report unprotected-air exposure.  Call every frame while outdoors, suitless,
## and the atmosphere is breathable and non-toxic — drains breath_reserve, and
## once exhausted, starts costing health too.
func begin_unprotected_breathing() -> void:
	_breathing_unprotected = true


## Call every frame the player is NOT exposed (suited, indoors, or air is hostile).
## Allows breath_reserve to regenerate.
func end_unprotected_breathing() -> void:
	_breathing_unprotected = false


## True when there is instant stamina left to spend on a sprint.
func can_sprint() -> bool:
	return instant_stamina > 0.0


## Hard maximum for instant stamina — equals daily stamina, floored at 20 %.
## daily 100 % → max 100 %  ·  daily 50 % → max 50 %  ·  daily 10 % → max 20 %.
func get_instant_stamina_cap() -> float:
	var daily_ratio := daily_stamina / MAX_DAILY_STAMINA
	return maxf(daily_ratio, INSTANT_CAP_FLOOR) * MAX_INSTANT_STAMINA


## Speed multiplier to apply on top of base movement speed.
## Returns SPRINT_MODIFIER (1.6) while actively sprinting; 1.0 otherwise.
func get_sprint_modifier() -> float:
	return SPRINT_MODIFIER if is_sprinting else 1.0


## Restore food.  mood_bonus is an optional flat mood shift — positive from a
## skilled cook's meal, negative from a badly cooked one (see
## spacecraft_base.gd's COOKING_QUALITY_TIERS "Bad" tier).
func eat(amount: float, mood_bonus: float = 0.0) -> void:
	_set_food(food + amount)
	if mood_bonus != 0.0:
		_set_mood(mood + mood_bonus)


## Sleep for a number of hours, restoring daily stamina and partially lifting mood.
## 8 hours returns daily stamina to full; partial sleep gives proportional benefit.
func sleep(hours: float) -> void:
	var ratio := minf(hours / 8.0, 1.0)
	var sleep_restore: float = Global.bget("mood", "sleep_restore_ratio", 15.0)
	_set_daily_stamina(daily_stamina + ratio * MAX_DAILY_STAMINA)
	_set_mood(mood + ratio * sleep_restore)


## Apply a flat mood boost (good news, social interaction, leisure, etc.).
func restore_mood(amount: float) -> void:
	_set_mood(mood + amount)


## Apply direct damage (combat, environment, accident, etc.).
func take_damage(amount: float) -> void:
	_set_health(health - amount)


## Restore health (first aid, med kit, etc.).
func heal(amount: float) -> void:
	_set_health(health + amount)


## Returns a 0.0 – 1.0 summary of overall wellbeing, averaged across all stats.
## Useful for AI priority checks or UI colour-coding.
func get_wellbeing() -> float:
	return (health + food + mood + instant_stamina + daily_stamina) \
		/ (MAX_HEALTH + MAX_FOOD + MAX_MOOD + MAX_INSTANT_STAMINA + MAX_DAILY_STAMINA)


## Persist all stat values for save / load (mirrors SkillComponent.serialize).
func serialize() -> Dictionary:
	return {
		"health":          health,
		"food":            food,
		"mood":            mood,
		"instant_stamina": instant_stamina,
		"daily_stamina":   daily_stamina,
		"breath_reserve":  breath_reserve,
	}


func deserialize(data: Dictionary) -> void:
	health          = clampf(float(data.get("health",          MAX_HEALTH)),          0.0, MAX_HEALTH)
	food            = clampf(float(data.get("food",            MAX_FOOD)),            0.0, MAX_FOOD)
	mood            = clampf(float(data.get("mood",            MAX_MOOD)),            0.0, MAX_MOOD)
	instant_stamina = clampf(float(data.get("instant_stamina", MAX_INSTANT_STAMINA)), 0.0, MAX_INSTANT_STAMINA)
	daily_stamina   = clampf(float(data.get("daily_stamina",   MAX_DAILY_STAMINA)),   0.0, MAX_DAILY_STAMINA)
	breath_reserve  = clampf(float(data.get("breath_reserve",  MAX_BREATH_RESERVE)),  0.0, MAX_BREATH_RESERVE)
	health_changed.emit(health)
	food_changed.emit(food)
	mood_changed.emit(mood)
	instant_stamina_changed.emit(instant_stamina)
	daily_stamina_changed.emit(daily_stamina)
	breath_reserve_changed.emit(breath_reserve)


# ── Private tick helpers ──────────────────────────────────────────────────────

func _tick_food(delta: float) -> void:
	_set_food(food - food_drain_rate * delta)
	if food <= 0.0:
		_set_health(health - starvation_health_drain * delta)


func _tick_daily_stamina(delta: float) -> void:
	_set_daily_stamina(daily_stamina - daily_drain_rate * delta)


func _tick_daily_stamina_effects(delta: float) -> void:
	var ratio := daily_stamina / MAX_DAILY_STAMINA

	# Mood drain — scales linearly from 0 at the threshold down to full rate at 0%.
	if ratio < DAILY_LOW_THRESHOLD:
		var severity := 1.0 - (ratio / DAILY_LOW_THRESHOLD)
		_set_mood(mood - mood_fatigue_drain_rate * severity * delta)

	# Health drain — only below the critical threshold, same scaling logic.
	if ratio < DAILY_CRITICAL_THRESHOLD:
		var severity := 1.0 - (ratio / DAILY_CRITICAL_THRESHOLD)
		_set_health(health - health_fatigue_drain_rate * severity * delta)


func _tick_mood_drift(delta: float) -> void:
	if mood == mood_equilibrium:
		return
	var step := mood_drift_rate * delta
	if mood < mood_equilibrium:
		_set_mood(minf(mood + step, mood_equilibrium))
	else:
		_set_mood(maxf(mood - step, mood_equilibrium))


func _tick_instant_stamina(delta: float) -> void:
	var cap := get_instant_stamina_cap()
	if is_sprinting:
		var next := instant_stamina - instant_drain_rate * delta
		if next <= 0.0:
			is_sprinting = false   # force-stop sprint when exhausted
			next = 0.0
		_set_instant_stamina(next)
	elif instant_stamina > cap:
		# Daily stamina fell — pull instant down to the new ceiling immediately.
		_set_instant_stamina(cap)
	elif instant_stamina < cap:
		_set_instant_stamina(minf(instant_stamina + instant_regen_rate * delta, cap))


# ── Private setters (clamp + signal + depletion event) ────────────────────────

func _tick_breath_reserve(delta: float) -> void:
	if _breathing_unprotected:
		if breath_reserve > 0.0:
			_set_breath_reserve(breath_reserve - breath_reserve_drain_rate * delta)
		else:
			_set_health(health - breath_exhaustion_drain * delta)
	elif breath_reserve < MAX_BREATH_RESERVE:
		_set_breath_reserve(minf(breath_reserve + breath_reserve_regen_rate * delta, MAX_BREATH_RESERVE))


func _set_health(v: float) -> void:
	var prev := health
	health = clampf(v, 0.0, MAX_HEALTH)
	if health != prev:
		health_changed.emit(health)
		if health == 0.0:
			stat_depleted.emit("health")


func _set_food(v: float) -> void:
	var prev := food
	food = clampf(v, 0.0, MAX_FOOD)
	if food != prev:
		food_changed.emit(food)
		if food == 0.0:
			stat_depleted.emit("food")


func _set_mood(v: float) -> void:
	var prev := mood
	mood = clampf(v, 0.0, MAX_MOOD)
	if mood != prev:
		mood_changed.emit(mood)
		if mood == 0.0:
			stat_depleted.emit("mood")


func _set_instant_stamina(v: float) -> void:
	var prev := instant_stamina
	instant_stamina = clampf(v, 0.0, MAX_INSTANT_STAMINA)
	if instant_stamina != prev:
		instant_stamina_changed.emit(instant_stamina)


func _set_daily_stamina(v: float) -> void:
	var prev := daily_stamina
	daily_stamina = clampf(v, 0.0, MAX_DAILY_STAMINA)
	if daily_stamina != prev:
		daily_stamina_changed.emit(daily_stamina)
		if daily_stamina == 0.0:
			stat_depleted.emit("daily_stamina")


func _set_breath_reserve(v: float) -> void:
	var prev := breath_reserve
	breath_reserve = clampf(v, 0.0, MAX_BREATH_RESERVE)
	if breath_reserve != prev:
		breath_reserve_changed.emit(breath_reserve)
		if breath_reserve == 0.0:
			stat_depleted.emit("breath_reserve")
