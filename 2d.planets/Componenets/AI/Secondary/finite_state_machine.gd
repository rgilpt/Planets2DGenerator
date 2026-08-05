class_name FiniteStateMachine
extends Node

var previous_state = null
var current_state = null:
	get : return current_state
	set(value):
		current_state = value
@export var actor: CharacterBody2D = null

@export var primary: Node2D = null
@onready var fsm_work:                FSMWork               = $FSMWork
@onready var fsm_sleep_in_bed:        FSMSleepInBed         = $FSMSleepInBed
@onready var fsm_sleep_in_medical_bed: FSMSleepInMedicalBed = $FSMSleepInMedicalBed
@onready var fsm_cryogenics:          FSMCryogenics         = $FSMCryogenics

var is_on = false
var has_prize = false

func _physics_process(delta):
	if not is_on:
		return 
	if current_state != null:
		if current_state.has_method("action_state"):
			current_state.action_state()
	else:
		if primary != null:
			primary.set_get_next_action()
			
			
func set_state(new_state):
	current_state = new_state

func force_action_state():
	if current_state != null:
		if current_state.has_method("action_state"):
			current_state.action_state()
	
func set_state_name(new_state):
	for s in get_children():
		if s.name_state == new_state:
			current_state = s
			
func get_state_name(new_state):
	for s in get_children():
		if s.name_state == new_state:
			return s
			
	return null
	
func change_state():
	if primary != null:
		primary.set_get_next_action()
		
func set_spacecraft_base(spacecraft_base):
	fsm_work.spacecraft_main               = spacecraft_base
	fsm_sleep_in_bed.spacecraft_main       = spacecraft_base
	fsm_sleep_in_medical_bed.spacecraft_main = spacecraft_base
	if fsm_cryogenics != null:
		fsm_cryogenics.spacecraft_main     = spacecraft_base
