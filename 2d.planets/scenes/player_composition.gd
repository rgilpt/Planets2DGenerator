class_name PlayerComposition
extends Node2D

@onready var torso:    Sprite2D = $Torso
@onready var top:      Sprite2D = $Top
@onready var bottom:   Sprite2D = $Bottom
@onready var bra:      Sprite2D = $Bra
@onready var hair:     Sprite2D = $Hair
@onready var beard:    Sprite2D = $Beard
@onready var eva_suit: EvaSuit  = $EvaSuit

var _is_female: bool = false   # cached from apply(); needed to restore bra after suit-off


## Apply an appearance + role dictionary.
## Appearance keys: hair_style, beard_style, female, torso, top, top_color, bottom, bottom_color.
## top_color / bottom_color are dicts with r, g, b, a keys (0.0–1.0).
## Role key: "role" (String) — drives the EVA suit frame.
func apply(data: Dictionary) -> void:
	_is_female      = bool(data.get("female", false))
	torso.frame     = int(data.get("torso", 0))
	top.frame       = int(data.get("top", 0))
	top.modulate    = _parse_color(data.get("top_color", {}))
	top.visible     = true
	bottom.frame    = int(data.get("bottom", 0))
	bottom.modulate = _parse_color(data.get("bottom_color", {}))
	bottom.visible  = true
	bra.visible     = _is_female
	hair.frame      = int(data.get("hair_style", 0))
	beard.frame     = int(data.get("beard_style", 0))
	eva_suit.setup(data.get("role", ""))


## Apply the player's current Global appearance vars.
func _set_globals_elements() -> void:
	apply({
		"role":         Global.player_role,
		"torso":        Global.torso,
		"top":          Global.top,
		"top_color":    { "r": Global.top_color.r,    "g": Global.top_color.g,    "b": Global.top_color.b,    "a": Global.top_color.a    },
		"bottom":       Global.bottom,
		"bottom_color": { "r": Global.bottom_color.r, "g": Global.bottom_color.g, "b": Global.bottom_color.b, "a": Global.bottom_color.a },
		"female":       Global.female,
		"hair_style":   Global.hair_style,
		"beard_style":  Global.beard_style,
	})


## Toggle between character clothes and EVA suit.
## wearing=true → hide clothes, show suit.  wearing=false → show clothes, hide suit.
func set_suit_mode(wearing: bool) -> void:
	torso.visible    = not wearing
	top.visible      = not wearing
	bottom.visible   = not wearing
	bra.visible      = not wearing and _is_female
	hair.visible     = not wearing
	beard.visible    = not wearing
	eva_suit.visible = wearing


func set_eva_suit_visible(v: bool) -> void:
	eva_suit.visible = v


func _parse_color(c: Variant) -> Color:
	if c is Dictionary:
		return Color(float(c.get("r", 1.0)), float(c.get("g", 1.0)), float(c.get("b", 1.0)), float(c.get("a", 1.0)))
	return Color.WHITE
