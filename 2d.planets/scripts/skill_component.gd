class_name SkillComponent
extends Node

## Reusable skill-progression component.
##
## Attach as a child of any CharacterBody2D (Player, NPC, etc.).
## Skills are keyed by string so new skills can be added without touching
## existing code — just append to SKILL_NAMES or call register_skill().
##
## Usage:
##   skills.add_xp(SkillComponent.SCIENCE, 25.0)
##   var lvl := skills.get_level(SkillComponent.PILOTING)
##   var pct := skills.get_xp_progress(SkillComponent.ENGINEERING)  # 0.0–1.0


# ── Built-in skill keys ────────────────────────────────────────────────────────
# Add new entries here to extend the default skill set.
const STRENGTH    := "strength"   # Determines how much weight the character can carry.
const PILOTING    := "piloting"
const NAVIGATION  := "navigation"
const BIOLOGY     := "biology"
const ENGINEERING := "engineering"
const SCIENCE     := "science"
const COOKING     := "cooking"    # High level improves crew morale on the ship.
const SCULPTING   := "sculpting"  # Crafting art from planet rocks and crystals.

## Master list of skills that are initialised automatically.
## Append to this array when introducing a new skill.
const SKILL_NAMES: Array[String] = [
	STRENGTH,
	PILOTING,
	NAVIGATION,
	BIOLOGY,
	ENGINEERING,
	SCIENCE,
	COOKING,
	SCULPTING,
]

const MAX_LEVEL := 100


# ── Signals ────────────────────────────────────────────────────────────────────

## Emitted whenever XP is added to a skill.
signal xp_gained(skill: String, amount: float, total_xp: float)

## Emitted each time a skill's level increases (can fire multiple times per
## add_xp call if the amount spans several thresholds).
signal skill_leveled_up(skill: String, new_level: int)


# ── Internal storage ───────────────────────────────────────────────────────────
# Structure: { skill_name: { "level": int, "xp": float } }
var _skills: Dictionary = {}


func _ready() -> void:
	for name in SKILL_NAMES:
		_ensure_skill(name)


# ── Registration ───────────────────────────────────────────────────────────────

## Register a skill not in SKILL_NAMES (e.g. a mod or DLC skill).
## Safe to call multiple times — ignored if the skill already exists.
func register_skill(skill_name: String, start_level: int = 1) -> void:
	_ensure_skill(skill_name, start_level)


# ── Setters ────────────────────────────────────────────────────────────────────

## Directly set a skill's level (clamped to 1–MAX_LEVEL).
## Resets XP to 0.  Use for initialisation / save-load.
func set_level(skill_name: String, level: int) -> void:
	_ensure_skill(skill_name)
	_skills[skill_name].level = clampi(level, 1, MAX_LEVEL)
	_skills[skill_name].xp    = 0.0


## Add XP to a skill and handle any resulting level-ups.
func add_xp(skill_name: String, amount: float) -> void:
	if not _skills.has(skill_name):
		push_warning("SkillComponent: unknown skill '%s' — call register_skill() first." % skill_name)
		return
	if amount <= 0.0:
		return

	var entry: Dictionary = _skills[skill_name]
	if entry.level >= MAX_LEVEL:
		return

	entry.xp += amount
	xp_gained.emit(skill_name, amount, entry.xp)

	# Handle single or multi-level gains in one call
	var threshold := _xp_threshold(entry.level)
	while entry.xp >= threshold and entry.level < MAX_LEVEL:
		entry.xp      -= threshold
		entry.level   += 1
		skill_leveled_up.emit(skill_name, entry.level)
		threshold = _xp_threshold(entry.level)


# ── Getters ────────────────────────────────────────────────────────────────────

## Current level for the skill (1 if not found).
func get_level(skill_name: String) -> int:
	return _skills.get(skill_name, { "level": 1 }).level


## Raw accumulated XP toward the next level.
func get_xp(skill_name: String) -> float:
	return _skills.get(skill_name, { "xp": 0.0 }).xp


## Progress toward next level as a 0.0–1.0 fraction.
## Returns 1.0 when at MAX_LEVEL.
func get_xp_progress(skill_name: String) -> float:
	var entry: Dictionary = _skills.get(skill_name, {})
	if entry.is_empty() or entry.level >= MAX_LEVEL:
		return 1.0
	return entry.xp / _xp_threshold(entry.level)


## Normalised proficiency: level / MAX_LEVEL (0.01–1.0).
## Useful for scaling AI behaviour or action success chances.
func get_proficiency(skill_name: String) -> float:
	return float(get_level(skill_name)) / float(MAX_LEVEL)


## Returns a snapshot of all skill data (safe copy).
func get_all() -> Dictionary:
	return _skills.duplicate(true)


## Returns only the names of skills registered on this component.
func get_skill_names() -> Array[String]:
	var names: Array[String] = []
	for k in _skills.keys():
		names.append(k)
	return names


# ── Persistence ────────────────────────────────────────────────────────────────

## Serialise all skills to a plain Dictionary (JSON-safe).
## Save this to your game's save file and pass it back to deserialize().
func serialize() -> Dictionary:
	var out: Dictionary = {}
	for skill_name in _skills:
		var e: Dictionary = _skills[skill_name]
		out[skill_name] = { "level": e.level, "xp": e.xp }
	return out


## Restore skills from a previously serialised Dictionary.
## Skills present in the save but not in SKILL_NAMES are re-registered
## automatically, so old saves stay compatible after new skills are added.
func deserialize(data: Dictionary) -> void:
	for skill_name in data:
		var e: Dictionary = data[skill_name]
		_ensure_skill(skill_name)
		_skills[skill_name].level = clampi(int(e.get("level", 1)), 1, MAX_LEVEL)
		_skills[skill_name].xp    = float(e.get("xp", 0.0))


# ── XP curve ───────────────────────────────────────────────────────────────────

## XP required to advance FROM `level` to `level + 1`.
##
## Formula: floor(100 * level^1.5)
##   Lv 1 →  2 :   100 XP
##   Lv 5 →  6 :   559 XP
##   Lv10 → 11 : 1 000 XP
##   Lv50 → 51 : 3 536 XP
##   Lv99 →100 : 9 851 XP
static func xp_for_next_level(level: int) -> float:
	return floor(100.0 * pow(float(level), 1.5))


# ── Private helpers ────────────────────────────────────────────────────────────

func _ensure_skill(skill_name: String, start_level: int = 1) -> void:
	if not _skills.has(skill_name):
		_skills[skill_name] = {
			"level": clampi(start_level, 1, MAX_LEVEL),
			"xp":    0.0,
		}


func _xp_threshold(level: int) -> float:
	if level >= MAX_LEVEL:
		return INF
	return xp_for_next_level(level)
