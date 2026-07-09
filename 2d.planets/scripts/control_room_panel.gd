extends Control

signal close_requested

# Stat value labels
@onready var planet_type_value: Label    = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/PlanetTypeValue
@onready var temperature_value: Label    = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/TemperatureValue
@onready var atmosphere_value: Label     = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/AtmosphereValue
@onready var water_value: Label          = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/WaterValue
@onready var fertility_value: Label      = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/FertilityValue
@onready var life_value: Label           = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/LifeValue
@onready var volcanic_value: Label       = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/VolcanicValue
@onready var hazard_value: Label         = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/HazardValue
@onready var gravity_value: Label        = $PanelContainer/MarginContainer/VBoxContainer/StatsGrid/GravityValue
@onready var profile_bar: ProgressBar    = $PanelContainer/MarginContainer/VBoxContainer/ProfileBar
@onready var profile_label: Label        = $PanelContainer/MarginContainer/VBoxContainer/ProfileLabel


const COLOR_SAFE    := Color(0.2, 1.0, 0.4, 1.0)   # green
const COLOR_CAUTION := Color(1.0, 0.85, 0.1, 1.0)  # amber
const COLOR_DANGER  := Color(1.0, 0.25, 0.2, 1.0)  # red
const COLOR_DIM     := Color(0.6, 0.7, 0.65, 1.0)  # dim teal


func populate_stats(s: Dictionary) -> void:
	if s.is_empty():
		return

	planet_type_value.text  = s.get("planet_type_name", "UNKNOWN")
	temperature_value.text  = s.get("temperature", "---")
	atmosphere_value.text   = s.get("atmosphere", "---")
	water_value.text        = "%d %%" % s.get("water_coverage", 0)
	fertility_value.text    = "%d %%" % s.get("fertility", 0)
	gravity_value.text      = "%.2f g" % s.get("gravity", 1.0)
	volcanic_value.text     = s.get("volcanic_activity", "---")

	var life: bool = s.get("life_detected", false)
	life_value.text = "CONFIRMED" if life else "NONE DETECTED"
	life_value.add_theme_color_override("font_color", COLOR_SAFE if life else COLOR_DIM)

	var hazard: String = s.get("hazard_level", "UNKNOWN")
	hazard_value.text = hazard
	match hazard:
		"LOW":    hazard_value.add_theme_color_override("font_color", COLOR_SAFE)
		"MODERATE": hazard_value.add_theme_color_override("font_color", COLOR_CAUTION)
		"HIGH", "EXTREME": hazard_value.add_theme_color_override("font_color", COLOR_DANGER)

	var sig: float = s.get("profile_signature", 0.1)
	profile_bar.value = sig * 100.0
	var sig_pct := int(sig * 100.0)
	profile_label.text = "PROFILE SIGNATURE: %d%%" % sig_pct
	if sig < 0.35:
		profile_bar.modulate = COLOR_SAFE
	elif sig < 0.65:
		profile_bar.modulate = COLOR_CAUTION
	else:
		profile_bar.modulate = COLOR_DANGER


func _on_close_button_pressed() -> void:
	close_requested.emit()
