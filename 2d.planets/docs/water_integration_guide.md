# Water System Integration into spacecraft_base.tscn

## Simple Integration Steps

### Option 1: Add to Interactables JSON (Recommended)

Add this entry to `data/interactables.json` after the last machine entry (before the closing `]`):

```json
,
{"name":"Hydroponics Water Control", "action": "toggle_water_overlay", "initial":"true", "type": "work", "subtype": "science", "actor_limit": 1,
"file":"interactables.png", "x_pos": 96, "y_pos": 16, "width": 16, "height": 16,
"area_x": 0, "area_y": 0, "area_width": 12, "area_height": 10,
"spacecraft_x_pos":-10, "spacecraft_y_pos":-42, "offset_x": 2, "offset_y": -3
}
```

### Option 2: Add Method to spacecraft_base.gd

Add this method to `scripts/spacecraft_base.gd`:

```gdscript
func toggle_water_overlay() -> void:
	if _water_layer == null:
		_water_layer = CanvasLayer.new()
		_water_layer.layer = 8
		add_child(_water_layer)
		
		_water_overlay = preload("res://scenes/open_water_overlay.tscn").instantiate()
		_water_layer.add_child(_water_overlay)
		
		# Find water control if it exists
		if has_node("WaterControl"):
			_water_overlay.set_water_control(get_node("WaterControl"))
	elif _water_overlay != null and _water_overlay.visible:
		_water_overlay.visible = false
	else:
		_water_overlay.visible = true
```

Also add these member variables at the top of the class:

```gdscript
var _water_layer: CanvasLayer = null
var _water_overlay: OpenWaterOverlay = null
```

### Option 3: Manual Scene Setup (Simplest for Testing)

1. Open `spacecraft_base.tscn` in the Godot editor
2. Add a new `Node2D` child named `WaterControl`
3. Set its position to approximately `(-10, -42)` (in the hydroponics bay area)
4. Instance `open_water_control.tscn` as a child
5. Add `open_water_overlay.tscn` as a direct child of the root node
6. The overlay will auto-connect when the scene loads

## Testing

Once integrated, you should be able to:
1. Walk near the hydroponics bay in spacecraft
2. Press E to see the water control in the interaction menu
3. Select it to toggle the water system overlay
4. See the water level display and control button
