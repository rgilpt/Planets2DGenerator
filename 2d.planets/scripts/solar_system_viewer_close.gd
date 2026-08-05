## Handles the close button and fuel display for the solar system viewer overlay.
## When the CloseButton is pressed, it emits a signal that SpacecraftBase connects to.
extends Control

signal close_requested
## Emitted when the player confirms travel; fuel is spent before this fires.
## SpacecraftBase connects to this to run the timed transit.
signal travel_requested(from_au: float, to_au: float, to_index: int, to_name: String)

@onready var solar_system_generator: Node2D = $PanelContainer/VBoxContainer/MarginContainer/SubViewportContainer/SubViewport/SolarSystemGenerator

# Fuel bars
@onready var chem_bar   : ProgressBar = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/FuelGrid/ChemBar
@onready var xenon_bar  : ProgressBar = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/FuelGrid/XenonBar
@onready var exotic_bar : ProgressBar = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/FuelGrid/ExoticBar
@onready var dark_bar   : ProgressBar = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/FuelGrid/DarkBar

# Info labels
@onready var cost_label    : Label  = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/CostLabel
@onready var jump_label    : Label  = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/JumpLabel
@onready var warn_label    : Label  = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/WarnLabel
@onready var travel_button : Button = $PanelContainer/VBoxContainer/FuelMargin/FuelPanel/InfoVBox/TravelButton


func _ready() -> void:
	Global.fuel_changed.connect(_refresh_fuel_display)
	solar_system_generator.target_selected.connect(_on_target_selected)
	solar_system_generator.target_cleared.connect(_on_target_cleared)
	solar_system_generator.navigation_blocked.connect(_on_nav_blocked)
	travel_button.visible = false
	_refresh_fuel_display()


func _on_CloseButton_pressed():
	close_requested.emit()


func _refresh_fuel_display() -> void:
	_update_bar(chem_bar,   Global.chemical_fuel, Global.MAX_CHEMICAL_FUEL)
	_update_bar(xenon_bar,  Global.xenon,          Global.MAX_XENON)
	_update_bar(exotic_bar, Global.exotic_matter,  Global.MAX_EXOTIC_MATTER)
	_update_bar(dark_bar,   Global.dark_energy,    Global.MAX_DARK_ENERGY)
	var can_jump := Global.can_jump()
	jump_label.text = "JUMP  EM:%.0f  DE:%.0f" % [Global.JUMP_EXOTIC_COST, Global.JUMP_DARK_COST]
	jump_label.add_theme_color_override("font_color",
		Color(0.2, 1.0, 0.4) if can_jump else Color(1.0, 0.25, 0.2))
	warn_label.visible = false


func _update_bar(bar: ProgressBar, val: float, max_val: float) -> void:
	bar.max_value = max_val
	bar.value = val
	var r := val / max_val
	if r > 0.4:
		bar.modulate = Color(0.2, 1.0, 0.4)
	elif r > 0.15:
		bar.modulate = Color(1.0, 0.85, 0.1)
	else:
		bar.modulate = Color(1.0, 0.25, 0.2)


func _on_target_selected(index: int, cost: Dictionary, affordable: bool) -> void:
	if not Global.shuttle_on_board:
		cost_label.text = "SHUTTLE NOT IN BAY"
		cost_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
		travel_button.visible = false
		return
	cost_label.text = "TRAVEL  CHEM:%.0f  XE:%.0f" % [
		cost.get("chemical", 0.0), cost.get("xenon", 0.0)]
	cost_label.add_theme_color_override("font_color",
		Color(0.2, 1.0, 0.4) if affordable else Color(1.0, 0.25, 0.2))
	travel_button.visible = true
	travel_button.disabled = not affordable
	travel_button.add_theme_color_override("font_color",
		Color(0.2, 1.0, 0.4) if affordable else Color(0.5, 0.5, 0.5))


func _on_target_cleared() -> void:
	cost_label.text = ""
	travel_button.visible = false


func _on_TravelButton_pressed() -> void:
	var gen   := solar_system_generator
	var to_idx = gen.target_planet_index
	if to_idx == -1:
		return
	var from_au = gen.planet_au_list[gen.current_spaceship_planet_index]
	var to_au   = gen.planet_au_list[to_idx]
	if not Global.can_travel(from_au, to_au):
		_on_nav_blocked()
		return
	Global.spend_travel(from_au, to_au)
	var to_name: String = gen.planet_stats_list[to_idx].get("planet_type_name", "Unknown")
	travel_requested.emit(from_au, to_au, to_idx, to_name)
	close_requested.emit()


func _on_nav_blocked() -> void:
	warn_label.text = "SHUTTLE NOT IN BAY" if not Global.shuttle_on_board \
		else "INSUFFICIENT FUEL"
	warn_label.visible = true
	await get_tree().create_timer(1.5).timeout
	warn_label.visible = false
