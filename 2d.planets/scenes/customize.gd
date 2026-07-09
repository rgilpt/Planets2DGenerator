extends Node2D
@onready var hair: Sprite2D = $PlayerComposition/Hair
@onready var beard: Sprite2D = $PlayerComposition/Beard
@onready var torso: Sprite2D = $PlayerComposition/Torso
@onready var top: Sprite2D = $PlayerComposition/Top
@onready var color_picker_button: ColorPickerButton = $HBoxContainer/ColorPickerButton
@onready var bra: Sprite2D = $PlayerComposition/Bra
@onready var bottom: Sprite2D = $PlayerComposition/Bottom

var select_element = null
var female = false

func _on_hair_previous_pressed() -> void:
	hair.frame -= 1

func _on_hair_next_pressed() -> void:
	hair.frame += 1

func _on_bear_previous_pressed() -> void:
	beard.frame -= 1

func _on_bear_next_pressed() -> void:
	beard.frame += 1


func _on_button_pressed() -> void:
	Global.hair_style  = hair.frame
	Global.beard_style = beard.frame
	Global.female      = female
	Global.torso       = torso.frame
	Global.top         = top.frame
	Global.top_color   = top.modulate
	Global.bottom      = bottom.frame
	Global.bottom_color = bottom.modulate
	Global.save_player_data()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_skin_previous_pressed() -> void:
	torso.frame -= 1


func _on_skin_next_pressed() -> void:
	torso.frame += 1


func _on_top_previous_pressed() -> void:
	top.visible = true
	top.frame -= 1
	select_element = top
	color_picker_button.visible = true


func _on_top_next_pressed() -> void:
	top.visible = true
	top.frame += 1
	select_element = top
	color_picker_button.visible = true


func _on_color_picker_button_color_changed(color: Color) -> void:
	if select_element != null:
		select_element.modulate = color


func _on_male_pressed() -> void:
	bra.visible = false
	female = false


func _on_female_pressed() -> void:
	bra.visible = true
	female = true


func _on_bottom_previous_pressed() -> void:
	bottom.visible = true
	bottom.frame -= 1
	select_element = bottom
	color_picker_button.visible = true


func _on_bottom_next_pressed() -> void:
	bottom.visible = true
	bottom.frame += 1
	select_element = bottom
	color_picker_button.visible = true
