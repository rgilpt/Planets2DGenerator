class_name ActionSelection2
extends Node

@export var actor:PhysicsBody2D = null
@export var change_level:StaticBody2D = null

@export var finite_state_machine: FiniteStateMachine = null
@export var memory_locations: MemoryLocations = null

@export var train_filename: String = "res://data/AI/general_train_data.json"
@export var nn_filename: String = "res://data/AI/NN/nn_action_selection.json"

@export var is_on:bool = false

@export var input_neurons: int = 1
@export var output_neurons: int = 1
@export var hidden_layers_neurons: Array = [1]

@export var ai: Node2D = null



var model_action_selection: NeuralNetwork3
const EPOCHS = 300000

@export var verbose_level = 2

var has_started = false
var set_get_next_action = false : 
	get : return set_get_next_action
	set(value):
		set_get_next_action = value



enum actions{
	move,
	sprint,
	eat,
	sleep_in_bed,
	sleep_in_medical_bed,
	rest,
	refill_eva_oxygen_station,
	meeting,
	work,
	cryogenics
}

func get_action_input(action):
	if action == null:
		return [0.5]
	var one_hot = [0]
	one_hot[action] = 1
	
	return one_hot

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	
	pass # Replace with function body.



func init():
	if not is_on:
		return
	create_nn()
	
	model_action_selection.load(nn_filename)
	
	#train()
	#model_action_selection.store(nn_filename)
	
	
func create_nn():
	####Inputs 13
	## current_action 5 inputs -> 0 - 1.0 each
	## player_visible 	0 - 1		-> 0 - 1.0
	## health 			0 - 100 	-> 0 - 1.0
	## player_health  	0 - 100 	-> 0 - 1.0
	## friends_nearby 	0 - 10  	-> 0 - 1.0
	## my_defense		1.0 - 2.0  	-> 0 - 1.0
	## my_attack		0 - 100  	-> 0 - 1.0
	## player_defense	1.0 - 2.0  	-> 0 - 1.0
	## player_attack	0 - 100  	-> 0 - 1.0
	
	####Outputs 5 - number of actions
	
	# 13 Inputs, 30 neurons on hidden layer, 5 Outputs
	#model_action_selection = NeuralNetwork3.new(5, [6, 10], 9)
	model_action_selection = NeuralNetwork3.new(input_neurons, hidden_layers_neurons, output_neurons)

func load_tranning_data():
	var file = train_filename
	var json_as_text = FileAccess.get_file_as_string(file)
	var json_as_dict = JSON.parse_string(json_as_text)
	if json_as_dict:
		#print(json_as_dict)
		return json_as_dict["data"]

func store_model():
	model_action_selection.store(nn_filename)

func load_model():
	model_action_selection.load(nn_filename)

func train():
	var inputs = load_tranning_data()
	for i in range(EPOCHS):
		var input = inputs[randi() % inputs.size()]
		model_action_selection.train(input[0], input[1])
		if i % 1000 == 0:
			print("ite %s / %s" % [str(i), str(EPOCHS)])

func check_change_level_requirements():
	if change_level != null:
		return change_level.check_requirements(actor.inventory)
	else:
		return null
	
	
func get_next_action(set_inputs=null, current_success=false, temperature=0.5):
	
	#Input Vector
	var current_input = set_inputs
	var vector = []
	
	#current_input[0] = (1 if current_input[0] else 0)
	var result = model_action_selection.predict(current_input)
	if verbose_level > 2:
		var out_actions = ""
		var index_r = 0
		for a in actions.keys():
			out_actions += a + ": " + "%0.2f" % result[index_r] + ", "
			index_r += 1
		print(out_actions)
	elif verbose_level > 1:
		var result_print = ""
		for r in result:
			result_print += "%0.4f" % r +", "
		print("All outputs: {result}".format({'result': result_print}))
	var result_action = get_action_temperature(temperature, result)
	if verbose_level > 1:
		print("action: {action} with {value}".format({'action': actions.keys()[result_action], 'value': result[result_action]}) )
	return result_action

func get_action_temperature(temperature, action_vector):
	var list_actions = action_vector.filter(func(proba): return proba > temperature)
	if len(list_actions) > 0:
		var select = action_vector.find(list_actions[randi() % list_actions.size()])
		return select
	else:
		var max_index = action_vector.find(action_vector.max())
		return max_index

func mapping_value_linear(input:float, min_input:float, max_input:float, min_value:float, max_value:float):
	return (input - min_value) / (max_input - min_input) * (max_value - min_value) + min_value

func start():
	if not is_on:
		return
	has_started = true
	set_get_next_action = true

func _process(delta: float) -> void:
	if has_started:
		if set_get_next_action:
			
			var inputs = inputs_builder()
			print("Inputs")
			print(inputs)
			var next_action = get_next_action(inputs)
			match(next_action):
				actions.move:
					var state = finite_state_machine.get_state_name("PathFinding")
					var key_location = memory_locations.get_next_key()
					#if sequence[step].has("target_path"):
						#print(sequence[step].target_path)
						#var target = get_node("/root").get_child(0).get_node(sequence[step].target_path)
						#if target != null:
							#state.set_target(target)
					if key_location != null:
						state.set_target(key_location.obj)
						#state.set_movement_target(Vector2(key_location.location_x, 
													  #key_location.location_y))
						finite_state_machine.set_state(state)
					else:
						state = finite_state_machine.get_state_name("Explore")
						finite_state_machine.set_state(state)
						
				actions.sprint:
					var state = finite_state_machine.get_state_name("PathFinding")
					var change_location = memory_locations.get_change_of_level()
					if change_location != null:
						state.set_target(change_location.obj)
						finite_state_machine.set_state(state)
				
				actions.eat:
					var state = finite_state_machine.get_state_name("eat")
					finite_state_machine.set_state(state)
				actions.sleep_in_bed:
					var state = finite_state_machine.get_state_name("sleep_in_bed")
					if state != null:
						finite_state_machine.set_state(state)
					else:
						finite_state_machine.set_state(finite_state_machine.get_state_name("idle"))
				actions.sleep_in_medical_bed:
					var state = finite_state_machine.get_state_name("sleep_in_medical_bed")
					if state != null:
						finite_state_machine.set_state(state)
					else:
						finite_state_machine.set_state(finite_state_machine.get_state_name("idle"))
				actions.work:
					var state = finite_state_machine.get_state_name("work")
					finite_state_machine.set_state(state)
				actions.meeting:
					var state = finite_state_machine.get_state_name("Socialize")
					if state != null:
						finite_state_machine.set_state(state)
					else:
						finite_state_machine.set_state(finite_state_machine.get_state_name("idle"))
				_:
					var state = finite_state_machine.get_state_name("idle")
					finite_state_machine.set_state(state)
			set_get_next_action = false
	else:
		var state = null
		#if has_prize:
			#state = finite_state_machine.get_state_name("ReturnPrize")
		#else:
			#state = finite_state_machine.get_state_name("GetPrize")
		if finite_state_machine == null:
			return
		#state = finite_state_machine.get_state_name("work")
		#finite_state_machine.set_state(state)

func inputs_builder():
	var inputs = []
	
	#vitals
	#var vitals = ai.vitals_component
	inputs.append(mapping_value_linear(ai.vitals_component.health,0, 100, 0, 1))  
	inputs.append(mapping_value_linear(ai.vitals_component.food,0, 100, 0, 1))
	inputs.append(mapping_value_linear(ai.vitals_component.mood,0, 100, 0, 1))
	inputs.append(mapping_value_linear(ai.vitals_component.instant_stamina,0, 100, 0, 1))
	inputs.append(mapping_value_linear(ai.vitals_component.daily_stamina,0, 100, 0, 1))
	inputs.append(1.0 if Global.go_to_cryogenics else 0.0)
	inputs.append(1.0 if Global.player_on_surface else 0.0)
	
	#skills
	#inputs.append(mapping_value_linear(actor.skills.get_level("strength"),1, 10, 0, 1))
	#inputs.append(mapping_value_linear(actor.skills.get_level("piloting"),1, 10, 0, 1))
	#inputs.append(mapping_value_linear(actor.skills.get_level("navigation"),1, 10, 0, 1)) 
	#inputs.append(mapping_value_linear(actor.skills.get_level("biology"),1, 10, 0, 1))
	#inputs.append(mapping_value_linear(actor.skills.get_level("engineering"),1, 10, 0, 1))
	#inputs.append(mapping_value_linear(actor.skills.get_level("science"),1, 10, 0, 1))
	#inputs.append(mapping_value_linear(actor.skills.get_level("cooking"),1, 10, 0, 1))
	#inputs.append(mapping_value_linear(actor.skills.get_level("sculpting"),1, 10, 0, 1))
	
	return inputs
