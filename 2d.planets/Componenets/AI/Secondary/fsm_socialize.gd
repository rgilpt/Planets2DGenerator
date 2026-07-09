class_name FSMSocialize
extends Node

## Dedicated social-break FSM state.
##
## When the NN selects "meeting", the NPC enters this state instead of Idle.
## The NPC stops moving, immediately attempts a social conversation, then waits
## a random duration before returning control to the NN via change_state().

@export var actor: CharacterBody2D = null
@export var navigation_agent: NavigationAgent2D = null
@export var memory_locations: MemoryLocations = null

var name_state := "Socialize"

const DURATION_MIN_MS := 10_000   ## 10 real seconds
const DURATION_MAX_MS := 25_000   ## 25 real seconds

var _end_msec: int = 0
var _active:   bool = false


func action_state() -> void:
	if not _active:
		_active   = true
		_end_msec = Time.get_ticks_msec() \
					+ randi_range(DURATION_MIN_MS, DURATION_MAX_MS)
		# Stop movement and fire the first social interaction.
		if actor != null:
			actor.velocity = Vector2.ZERO
		_fire_social_talk()

	if Time.get_ticks_msec() >= _end_msec:
		_active = false
		get_parent().change_state()


func _fire_social_talk() -> void:
	var npc := actor as NPC
	if npc == null:
		return
	var social := npc.get_node_or_null("SocialComponent") as SocialComponent
	if social != null:
		social.force_social_talk()
