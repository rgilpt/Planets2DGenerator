## UI controller for the Interstellar Navigation Computer panel.
## Mirrors solar_system_viewer_close.gd in structure.
extends Control

signal close_requested

@onready var interstellar_generator: Node2D = $PanelContainer/VBoxContainer/MarginContainer/SubViewportContainer/SubViewport/InterstellarGenerator

@onready var em_bar    : ProgressBar = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/FuelGrid/EMBar
@onready var de_bar    : ProgressBar = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/FuelGrid/DEBar
@onready var cost_label: Label       = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/CostLabel
@onready var warn_label: Label       = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/WarnLabel
@onready var jump_btn  : Button      = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/JumpButton


func _ready() -> void:
	Global.fuel_changed.connect(_refresh_fuel_display)
	interstellar_generator.target_selected.connect(_on_target_selected)
	interstellar_generator.target_cleared.connect(_on_target_cleared)
	interstellar_generator.navigation_blocked.connect(_on_nav_blocked)
	jump_btn.visible = false
	_refresh_fuel_display()


func _on_CloseButton_pressed() -> void:
	close_requested.emit()


func _refresh_fuel_display() -> void:
	_update_bar(em_bar, Global.exotic_matter, Global.MAX_EXOTIC_MATTER)
	_update_bar(de_bar, Global.dark_energy,   Global.MAX_DARK_ENERGY)


func _update_bar(bar: ProgressBar, val: float, max_val: float) -> void:
	bar.max_value = max_val
	bar.value     = val
	var r := val / max_val
	if r > 0.4:
		bar.modulate = Color(0.2, 1.0, 0.4)
	elif r > 0.15:
		bar.modulate = Color(1.0, 0.85, 0.1)
	else:
		bar.modulate = Color(1.0, 0.25, 0.2)


func _on_target_selected(index: int, cost_em: float, cost_de: float, affordable: bool) -> void:
	if not Global.shuttle_on_board:
		cost_label.text = "SHUTTLE NOT IN BAY"
		cost_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
		jump_btn.visible = false
		return
	cost_label.text = "WARP  EM:%.0f  DE:%.0f" % [cost_em, cost_de]
	cost_label.add_theme_color_override("font_color",
		Color(0.2, 1.0, 0.4) if affordable else Color(1.0, 0.25, 0.2))
	jump_btn.visible  = true
	jump_btn.disabled = not affordable
	jump_btn.add_theme_color_override("font_color",
		Color(0.2, 1.0, 0.4) if affordable else Color(0.5, 0.5, 0.5))


func _on_target_cleared() -> void:
	cost_label.text  = ""
	jump_btn.visible = false


func _on_JumpButton_pressed() -> void:
	interstellar_generator.execute_jump()


func _on_nav_blocked() -> void:
	warn_label.text    = "SHUTTLE NOT IN BAY" if not Global.shuttle_on_board \
		else "INSUFFICIENT EXOTIC MATTER / DARK ENERGY"
	warn_label.visible = true
	await get_tree().create_timer(1.8).timeout
	warn_label.visible = false
