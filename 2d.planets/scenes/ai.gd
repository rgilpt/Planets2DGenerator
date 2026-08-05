## Scientist AI — research autonomy layer.
##
## Attach as $AI child of an NPC node whose role == "Scientist".
## The NPC's SkillComponent and VitalsComponent are wired in from npc.gd.
##
## Research flow:
##   1. _evaluate_research() scores all available techs each EVAL_INTERVAL seconds.
##   2. The highest-scoring tech becomes _chosen_tech.
##   3. The NPC walks to the matching research station, then _tick_research() runs.
##   4. On completion, Global.completed_research gains the tech id and signals fire.
##
## Commander influence:
##   suggest_research(tech_id) → checked against commander_influence probability.
##   On success, the suggested tech gets COMMANDER_BONUS added to its score for
##   the next evaluation cycle.  On failure the NPC prints a decline phrase.
##
## Requires Global singleton with:
##   - Global.tech_tree : Array   (parsed tech_tree.json "tech_tree" array)
##   - Global.completed_research : Array[String]  (tech ids already done)
##   - Global.get_crew_member(id) : Dictionary
##   - Global.storage_has_item(item, count) : bool
##   - Global.get_action_count(action) : int
##   - Global.add_research_xp(npc_id, amount) : void
##   - Global.profile_signature : float  (read/write)

extends Node2D

# ── Signals ───────────────────────────────────────────────────────────────────

signal research_started(tech_id: String, npc_name: String)
signal research_completed(tech_id: String, npc_name: String)
signal research_accepted_suggestion(tech_id: String, npc_name: String)
signal research_declined_suggestion(tech_id: String, npc_name: String)

# ── Exports ───────────────────────────────────────────────────────────────────

@export var navigation_agent: NavigationAgent2D = null
@export var spaceship_base: Node2D = null
@export var vitals_component: VitalsComponent = null

## Game-time seconds that pass per real second (set by your time manager).
@export var time_scale: float = 60.0

## How often (real seconds) the scientist re-evaluates which tech to pursue.
@export var eval_interval: float = 8.0

@export var memory:MemoryLocations = null
@onready var primary: Node2D = $Primary
@onready var secondary: Node2D = $Secondary
@onready var finite_state_machine: FiniteStateMachine = $Secondary/FiniteStateMachine

# ── Scoring constants ─────────────────────────────────────────────────────────

const AFFINITY_BONUS    := 30.0   ## Per matching category in research_profile.affinities
const PERSONALITY_BONUS := 15.0   ## Per matching personality trait in category_affinities
const RISK_PENALTY      := 60.0   ## Applied when profile_signature_cost > risk_tolerance
const MATERIALS_BONUS   := 20.0   ## All research_requirements already satisfied
const COMMANDER_BONUS   := 80.0   ## Applied when commander suggestion is accepted
const PACE_FAST_BIAS    := 10.0   ## Extra score per 10 pts saved for "fast" pace scientists

# ── State ─────────────────────────────────────────────────────────────────────

var is_in_spacecraft: bool = false

var _npc_data: Dictionary        = {}
var _profile: Dictionary         = {}
var _personality: Array          = []

var _chosen_tech: Dictionary     = {}
var _research_progress: float    = 0.0
var _research_active: bool       = false

var _eval_timer: float           = 0.0

## tech_id → bonus from commander suggestion (consumed on next eval)
var _pending_commander_bonus: Dictionary = {}

## tech_id the commander most recently suggested (stored for scoring only)
var _commander_suggestion: String = ""

## Mirrors Global.go_to_cryogenics; used to detect edge-triggered changes
## so the FSM is switched exactly once when the order is issued or lifted.
var cryogenics_order: bool = false

## Mirrors Global.player_on_surface so FSM states and the NN can query it.
var on_surface: bool = false

@onready var long_ai_action: Timer = $LongAIAction

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	#spaceship_base = get_parent().get_parent()
	if spaceship_base != null:
		is_in_spacecraft = spaceship_base.name == "SpacecraftBase"
		finite_state_machine.set_spacecraft_base(spaceship_base)

	var npc: NPC = get_parent() as NPC
	if npc == null:
		return

	_npc_data    = Global.get_crew_member(npc.npc_id)
	if _npc_data.is_empty():
		return

	_profile     = _npc_data.get("research_profile", {})
	_personality = _npc_data.get("personality", [])

	# Stagger first evaluation so all crew members don't fire at frame 0.
	_eval_timer = randf_range(0.0, eval_interval)


func _process(delta: float) -> void:
	# ── Cryogenics global order (runs regardless of research state) ───────────
	# Triggered by Global.go_to_cryogenics, which is set by:
	#   • The CRYO ORDER toggle button on the spacecraft HUD
	#   • (future) the player stepping into the meeting zone
	on_surface = Global.player_on_surface

	if is_in_spacecraft and Global.go_to_cryogenics != cryogenics_order:
		cryogenics_order = Global.go_to_cryogenics
		if cryogenics_order:
			var cryo_state = finite_state_machine.get_state_name("cryogenics")
			if cryo_state != null:
				finite_state_machine.set_state(cryo_state)
		# When order is lifted, FSMCryogenics._tick_pod() calls change_state()
		# by itself, so no explicit action is needed here on false→true.

	if not is_in_spacecraft or _npc_data.is_empty():
		return

	_eval_timer += delta
	if _eval_timer >= eval_interval:
		_eval_timer = 0.0
		if not _research_active:
			_evaluate_research()

	if _research_active:
		_tick_research(delta)

func start() -> void:
	#primary.init()
	primary.start()
	# Defer FSM activation by one physics frame so the NavigationServer has
	# time to sync the nav map before any path request is made.
	if spaceship_base != null:
		is_in_spacecraft = spaceship_base.name == "SpacecraftBase"
		finite_state_machine.set_spacecraft_base(spaceship_base)
	await get_tree().physics_frame
	finite_state_machine.is_on = true
	

# ── Public API ────────────────────────────────────────────────────────────────

## Commander requests the scientist to research a specific tech.
## Accepted probabilistically based on research_profile.commander_influence.
func suggest_research(tech_id: String) -> void:
	_commander_suggestion = tech_id
	_handle_commander_suggestion(tech_id)


## Returns the tech id currently being researched, or "" if idle.
func current_research_id() -> String:
	return _chosen_tech.get("id", "")


## Returns progress 0.0–1.0 of the current research.
func research_progress() -> float:
	if _chosen_tech.is_empty():
		return 0.0
	var points: float = float(_chosen_tech.get("research_points", 1))
	return clampf(_research_progress / points, 0.0, 1.0)


# ── Research evaluation ───────────────────────────────────────────────────────

func _evaluate_research() -> void:
	var tech_tree: Array = Global.tech_tree
	if tech_tree.is_empty():
		return

	var category_affinities: Dictionary = Global.tech_category_affinities

	var best_score: float    = -INF
	var best_tech: Dictionary = {}

	for tech in tech_tree:
		if not tech.has("id"):
			continue
		var tid: String = tech["id"]

		# Skip completed and those with unmet prerequisites.
		if Global.completed_research.has(tid):
			continue
		if not _prerequisites_met(tech):
			continue

		var score: float = _score_tech(tech, category_affinities)
		if score > best_score:
			best_score = score
			best_tech  = tech

	if best_tech.is_empty():
		_navigate_to_work_station()
		return

	if best_tech.get("id", "") != _chosen_tech.get("id", ""):
		_chosen_tech       = best_tech
		_research_progress = 0.0
		_research_active   = false
		_navigate_to_station()
		emit_signal("research_started", _chosen_tech["id"], _npc_data.get("name", ""))


func _score_tech(tech: Dictionary, cat_affinities: Dictionary) -> float:
	var score: float = 0.0
	var npc: NPC = get_parent() as NPC
	var science_level: int = 1
	if npc != null and npc.skills != null:
		science_level = npc.skills.get_level(SkillComponent.SCIENCE)

	# Base: research_points scaled by skill — faster researchers score higher
	var points: float = float(tech.get("research_points", 100))
	score += (200.0 - points / float(max(science_level, 1)))

	var category: String = tech.get("category", "")

	# Affinity bonus from research_profile
	var affinities: Array = _profile.get("affinities", [])
	if affinities.has(category):
		score += AFFINITY_BONUS

	# Personality bonus from category_affinities map
	if cat_affinities.has(category):
		var cat_data: Dictionary = cat_affinities[category]
		var matches: Array       = cat_data.get("personality_matches", [])
		for my_trait in _personality:
			if matches.has(my_trait):
				score += PERSONALITY_BONUS

	# Risk penalty
	var sig_cost: float    = float(tech.get("profile_signature_cost", 0.0))
	var risk_tol: float    = float(_profile.get("risk_tolerance", 0.05))
	if sig_cost > risk_tol:
		score -= RISK_PENALTY

	# All materials already in storage bonus
	if _requirements_met(tech):
		score += MATERIALS_BONUS

	# Pace bias: "fast" scientists prefer lower point costs
	var pace: String = _profile.get("research_pace", "thorough")
	if pace == "fast":
		score += PACE_FAST_BIAS * (100.0 / max(points, 1.0))

	# Commander bonus (consumed after first evaluation)
	var tid: String = tech.get("id", "")
	if _pending_commander_bonus.has(tid):
		score += float(_pending_commander_bonus[tid])
		_pending_commander_bonus.erase(tid)

	return score


func _prerequisites_met(tech: Dictionary) -> bool:
	var prereqs: Array = tech.get("prerequisites", [])
	for p in prereqs:
		if not Global.completed_research.has(p):
			return false
	return true


func _requirements_met(tech: Dictionary) -> bool:
	var reqs: Array = tech.get("research_requirements", [])
	for req in reqs:
		match req.get("type", ""):
			"item_in_storage":
				if not Global.storage_has_item(req.get("item", ""), req.get("count", 1)):
					return false
			"action_performed":
				if Global.get_action_count(req.get("action", "")) < req.get("count", 1):
					return false
			# planet_type_orbited and probe_mission_completed require runtime flags;
			# treated as unmet until Global exposes them.
	return true


# ── Commander suggestion ───────────────────────────────────────────────────────

func _handle_commander_suggestion(tech_id: String) -> void:
	var influence: float = float(_profile.get("commander_influence", 0.3))
	var roll: float      = randf()
	var npc_name: String = _npc_data.get("name", "Scientist")

	if roll <= influence:
		# Accept — add commander bonus to the scoring queue
		_pending_commander_bonus[tech_id] = COMMANDER_BONUS
		var phrases: Array = _profile.get("accept_phrases", [])
		var phrase: String = phrases[randi() % phrases.size()] if not phrases.is_empty() \
							 else "Understood, Commander."
		print("[%s] %s" % [npc_name, phrase])
		emit_signal("research_accepted_suggestion", tech_id, npc_name)
		# Force immediate re-evaluation so the bonus applies now
		_evaluate_research()
	else:
		var phrases: Array = _profile.get("decline_phrases", [])
		var phrase: String = phrases[randi() % phrases.size()] if not phrases.is_empty() \
							 else "I'll consider it later, Commander."
		print("[%s] %s" % [npc_name, phrase])
		emit_signal("research_declined_suggestion", tech_id, npc_name)


# ── Research tick ─────────────────────────────────────────────────────────────

func _tick_research(delta: float) -> void:
	if _chosen_tech.is_empty():
		return

	var npc: NPC = get_parent() as NPC
	if npc == null:
		return

	# Pause if NPC is moving to the station
	if npc.state == NPC.State.MOVING:
		return

	# Pause if vitals are critical
	if vitals_component != null:
		if vitals_component.food < VitalsComponent.MAX_FOOD * 0.1:
			return

	var science_level: int = 1
	if npc.skills != null:
		science_level = npc.skills.get_level(SkillComponent.SCIENCE)

	var points: float = float(_chosen_tech.get("research_points", 100))
	# Progress per real second = (science_level / points) × time_scale
	_research_progress += (float(science_level) / points) * time_scale * delta
	_research_active    = true

	if _research_progress >= points:
		_complete_research()


func _complete_research() -> void:
	var tech_id: String  = _chosen_tech.get("id", "")
	var npc_name: String = _npc_data.get("name", "Scientist")

	if not tech_id.is_empty() and not Global.completed_research.has(tech_id):
		Global.completed_research.append(tech_id)

	# Award XP scaled to research complexity
	var points: float = float(_chosen_tech.get("research_points", 100))
	Global.add_research_xp(get_parent().npc_id, int(points * 0.05))

	# Apply profile_signature_cost if non-zero
	var sig_cost: float = float(_chosen_tech.get("profile_signature_cost", 0.0))
	if sig_cost > 0.0:
		Global.profile_signature = minf(Global.profile_signature + sig_cost, 1.0)

	print("[%s] Research complete: %s" % [npc_name, _chosen_tech.get("name", tech_id)])
	emit_signal("research_completed", tech_id, npc_name)

	_research_active   = false
	_chosen_tech       = {}
	_research_progress = 0.0
	_commander_suggestion = ""

	# Immediately look for the next tech
	_eval_timer = eval_interval


# ── Navigation helpers ────────────────────────────────────────────────────────

func _navigate_to_station() -> void:
	if spaceship_base == null or not spaceship_base.has_method("get_nearest_machine"):
		return
	var station: String  = _chosen_tech.get("research_station", "open_science_analyser")
	var npc: NPC         = get_parent() as NPC
	if npc == null:
		return
	var machine: Machine = spaceship_base.get_nearest_machine(station, npc.global_position)
	if machine != null:
		npc.move_to(machine.global_position)


## When no research is available, send the NPC to a random work machine so they
## don't stand idle.  Only moves if the NPC is currently idle.
func _navigate_to_work_station() -> void:
	if spaceship_base == null or not spaceship_base.has_method("get_random_work_machine"):
		return
	var npc: NPC = get_parent() as NPC
	if npc == null or npc.state != NPC.State.IDLE:
		return
	var machine: Machine = spaceship_base.get_random_work_machine()
	if machine != null:
		npc.move_to(machine.global_position)


func _on_long_ai_action_timeout() -> void:
	primary.set_get_next_action()
	var long_ai_action: Timer = $LongAIAction
	long_ai_action.wait_time = 20 + randf_range(-5, 5)
	long_ai_action.start()
