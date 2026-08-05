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

var _scale_btns: Array[Button] = []
var _ts_panel: PanelContainer = null

func _ready() -> void:
	_build_text_size_ui()

func _build_text_size_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)

	_ts_panel = PanelContainer.new()
	layer.add_child(_ts_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_ts_panel.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "TEXT SIZE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 9)
	hdr.add_theme_color_override("font_color", Color(0.55, 0.65, 0.60))
	vbox.add_child(hdr)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 4)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(btn_row)

	for i in Global.ui_options.size():
		var opt: Dictionary = Global.ui_options[i]
		var btn := Button.new()
		btn.text = opt.get("label", "")
		btn.custom_minimum_size = Vector2(68, 24)
		btn.add_theme_font_size_override("font_size", 9)
		var idx := i
		btn.pressed.connect(func() -> void: _on_scale_selected(idx))
		btn_row.add_child(btn)
		_scale_btns.append(btn)

	_refresh_scale_buttons()
	# Position after one layout pass so panel.size is populated
	call_deferred("_position_ts_panel")

func _position_ts_panel() -> void:
	if _ts_panel == null:
		return
	# Back button: x=204-311, Start: x=334-441, bottom y=497
	var cx := (204.0 + 441.0) * 0.5
	_ts_panel.position = Vector2(cx - _ts_panel.size.x * 0.5, 514.0)

func _on_scale_selected(idx: int) -> void:
	if idx >= Global.ui_options.size():
		return
	Global.ui_scale = float(Global.ui_options[idx].get("scale", 1.0))
	Global.apply_ui_scale()
	_refresh_scale_buttons()

func _refresh_scale_buttons() -> void:
	for i in _scale_btns.size():
		var scale_val := float(Global.ui_options[i].get("scale", 1.0))
		var active := is_equal_approx(scale_val, Global.ui_scale)
		_scale_btns[i].add_theme_color_override("font_color",
			Color(0.20, 0.90, 0.90) if active else Color(0.88, 0.88, 0.88))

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


func _on_back_pressed() -> void:
	Global.save_player_data()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
