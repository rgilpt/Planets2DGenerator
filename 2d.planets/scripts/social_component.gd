class_name SocialComponent
extends Node

## Passive social system for crew NPCs.
##
## Ticks on its own timer. When it fires, looks for a nearby crew member or
## the player and initiates a brief conversation. The mood delta depends on
## context — conversations during a social activity (eating, leisure) have a
## much higher chance of lifting mood than conversations on the job.
##
## Context "work":   p_positive = 0.50  ±  small delta
## Context "social": p_positive = 0.85  +  larger delta
##
## Attach as a child of NPC (npc.gd creates it at runtime).

## Expression sprite sheet — three 16×16 sprites in the first row:
##   col 0 = general talking (small positive)
##   col 1 = admiration      (large positive / social)
##   col 2 = insult          (negative)
const EXPRESSIONS := preload("res://assets/expressions.png")
const EXPR_TALKING    := Rect2( 0, 0, 16, 16)
const EXPR_ADMIRATION := Rect2(16, 0, 16, 16)
const EXPR_INSULT     := Rect2(32, 0, 16, 16)

const BUBBLE_OFFSET := Vector2(0, -10)
const BUBBLE_SCALE  := Vector2(1.0, 1.0)
var BUBBLE_DURATION: float = 2.5

signal talked_to(other: CharacterBody2D, context: String, mood_delta: float)

## Pixels — how close two characters need to be for a conversation to happen.
const TALK_RANGE := 48.0

var P_POSITIVE_WORK:   float = 0.50
var P_POSITIVE_SOCIAL: float = 0.85

var WORK_POS_MIN:   float =  2.0
var WORK_POS_MAX:   float =  8.0
var WORK_NEG_MIN:   float =  2.0
var WORK_NEG_MAX:   float =  5.0
var SOCIAL_POS_MIN: float =  5.0
var SOCIAL_POS_MAX: float = 15.0
var SOCIAL_NEG_MIN: float =  1.0
var SOCIAL_NEG_MAX: float =  4.0

var INTERVAL_MIN: float = 30.0
var INTERVAL_MAX: float = 60.0

var _timer: float = 0.0


func _ready() -> void:
	P_POSITIVE_WORK   = Global.bget("mood", "talk_work_positive_prob",   P_POSITIVE_WORK)
	P_POSITIVE_SOCIAL = Global.bget("mood", "talk_social_positive_prob", P_POSITIVE_SOCIAL)
	WORK_POS_MIN      = Global.bget("mood", "talk_work_pos_min",         WORK_POS_MIN)
	WORK_POS_MAX      = Global.bget("mood", "talk_work_pos_max",         WORK_POS_MAX)
	WORK_NEG_MIN      = Global.bget("mood", "talk_work_neg_min",         WORK_NEG_MIN)
	WORK_NEG_MAX      = Global.bget("mood", "talk_work_neg_max",         WORK_NEG_MAX)
	SOCIAL_POS_MIN    = Global.bget("mood", "talk_social_pos_min",       SOCIAL_POS_MIN)
	SOCIAL_POS_MAX    = Global.bget("mood", "talk_social_pos_max",       SOCIAL_POS_MAX)
	SOCIAL_NEG_MIN    = Global.bget("mood", "talk_social_neg_min",       SOCIAL_NEG_MIN)
	SOCIAL_NEG_MAX    = Global.bget("mood", "talk_social_neg_max",       SOCIAL_NEG_MAX)
	INTERVAL_MIN      = Global.bget("mood", "talk_interval_min",         INTERVAL_MIN)
	INTERVAL_MAX      = Global.bget("mood", "talk_interval_max",         INTERVAL_MAX)
	# Stagger so all NPCs don't fire at the same moment.
	_timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)
	_try_talk(_current_context())


## Called by FSMSocialize to trigger an immediate social conversation without
## waiting for the autonomous timer.
func force_social_talk() -> void:
	_try_talk("social")
	_timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)


# ── Private ───────────────────────────────────────────────────────────────────

func _current_context() -> String:
	var fsm := get_parent().get_node_or_null("AI/Secondary/FiniteStateMachine") as FiniteStateMachine
	if fsm == null or fsm.current_state == null:
		return "work"
	return "social" if fsm.current_state.name_state == "eat" else "work"


func _try_talk(context: String) -> void:
	if context.is_empty():
		return
	var actor := get_parent() as CharacterBody2D
	if actor == null:
		return

	var other := _nearest_crew_member(actor)
	if other == null:
		return

	var p_pos  := P_POSITIVE_SOCIAL if context == "social" else P_POSITIVE_WORK
	var positive := randf() < p_pos

	var mag: float
	if context == "social":
		mag = randf_range(SOCIAL_POS_MIN, SOCIAL_POS_MAX) if positive \
			  else randf_range(SOCIAL_NEG_MIN, SOCIAL_NEG_MAX)
	else:
		mag = randf_range(WORK_POS_MIN, WORK_POS_MAX) if positive \
			  else randf_range(WORK_NEG_MIN, WORK_NEG_MAX)

	var delta := mag if positive else -mag

	# Apply to self.
	var my_vitals: VitalsComponent = actor.get("vitals") as VitalsComponent
	if my_vitals != null:
		my_vitals.restore_mood(delta)

	# Apply a slightly varied delta to the other party.
	var other_vitals: VitalsComponent = other.get("vitals") as VitalsComponent
	if other_vitals != null:
		other_vitals.restore_mood(delta * randf_range(0.7, 1.3))

	# Reset the other party's autonomous timer so they don't double-fire.
	var other_social := other.get_node_or_null("SocialComponent") as SocialComponent
	if other_social != null:
		other_social._timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)

	talked_to.emit(other, context, delta)

	var expr_region: Rect2
	if not positive:
		expr_region = EXPR_INSULT
	elif context == "social":
		expr_region = EXPR_ADMIRATION
	else:
		expr_region = EXPR_TALKING
	_show_expression_on(actor, expr_region)
	_show_expression_on(other, expr_region)


func _nearest_crew_member(actor: CharacterBody2D) -> CharacterBody2D:
	# Collect all candidates within talk range.
	var candidates: Array = []
	for node in actor.get_tree().get_nodes_in_group("crew_npc"):
		var body := node as CharacterBody2D
		if body == null or body == actor:
			continue
		var d := body.global_position.distance_to(actor.global_position)
		if d < TALK_RANGE:
			candidates.append({"body": body, "dist": d})
	for node in actor.get_tree().get_nodes_in_group("Player"):
		var body := node as CharacterBody2D
		if body == null:
			continue
		var d := body.global_position.distance_to(actor.global_position)
		if d < TALK_RANGE:
			candidates.append({"body": body, "dist": d})

	if candidates.is_empty():
		return null

	# Sort nearest first, then return the first one with clear line of sight.
	candidates.sort_custom(func(a, b): return a.dist < b.dist)
	var space_state := actor.get_world_2d().direct_space_state
	for c in candidates:
		if _has_line_of_sight(space_state, actor, c.body):
			return c.body
	return null


## Returns true when no wall stands between from_body and to_body.
## Uses collision mask 1 (wall layer only) so NPCs/player are transparent to the ray.
func _has_line_of_sight(space_state: PhysicsDirectSpaceState2D,
		from_body: CharacterBody2D, to_body: CharacterBody2D) -> bool:
	var query := PhysicsRayQueryParameters2D.create(
		from_body.global_position,
		to_body.global_position,
		1,                     # mask: only layer 1 (walls / StaticBody2D)
		[from_body.get_rid()]  # exclude the caster itself
	)
	return space_state.intersect_ray(query).is_empty()


func _show_expression_on(target: Node2D, region: Rect2) -> void:
	if not is_instance_valid(target):
		return
	if target.get_node_or_null("_expression_bubble") != null:
		return
	var atlas := AtlasTexture.new()
	atlas.atlas = EXPRESSIONS
	atlas.region = region
	var sprite := Sprite2D.new()
	sprite.name = "_expression_bubble"
	sprite.texture = atlas
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = BUBBLE_OFFSET
	sprite.scale = BUBBLE_SCALE
	target.add_child(sprite)
	await get_tree().create_timer(BUBBLE_DURATION).timeout
	if is_instance_valid(sprite):
		sprite.queue_free()
