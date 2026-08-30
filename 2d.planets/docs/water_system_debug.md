# Water System Integration - Debug Guide

## The Issue (Fixed)

The water control wasn't appearing when pressing E because:
1. The Area2D for interactable detection wasn't being created during `_ready()`
2. The overlay wasn't connected to the water control
3. The player's interaction system couldn't find the water control

## The Fix

**Updated `OpenWaterControl.gd`:**
- Added `_setup_area_2d()` called in `_ready()` 
- Creates a circular Area2D (radius 20.0) automatically
- Registers with "Interactable" group for player detection
- Connected mouse enter/exit for tooltip display

**Key Changes:**
```gdscript
func _ready() -> void:
	_setup_area_2d()  # NEW: Create interactable area
	_setup_ui()       # Setup overlay UI
```

## How to Test

### Option 1: Use the Test Scene (Easiest)
1. Open `scenes/water_system_test.tscn`
2. Run the scene
3. Walk player near the water control (blue icon)
4. Press E to interact
5. Overlay should appear in top-left with toggle button

### Option 2: Add to Existing Scene
1. Instance `open_water_control.tscn` at position in your scene
2. Instance `open_water_overlay.tscn` at root level
3. Call `water_overlay.set_water_control(water_control_instance)`

## Debugging Checklist

If it still doesn't work:

- [ ] **Area2D visible?** - Add debug draw to check collision area
  ```gdscript
  # In _setup_area_2d(), after add_child(area):
  area.debug_color = Color.RED  # Make it visible
  ```

- [ ] **Player has interaction Area2D?** - Check `player.tscn` has Area2D child
  - Should see Area2D → CollisionShape2D in scene tree

- [ ] **Interactable group?** - Verify area is registered:
  ```gdscript
  # In player script near interaction detection:
  print("Nearby: ", _nearby_interactables)  # Should list water control
  ```

- [ ] **E key working?** - Check input map has `ui_action` bound to E
  - Project Settings → Input Map → ui_action

- [ ] **Overlay in scene tree?** - It should be added to `get_tree().root`
  - Not as a child of another node (needs screen-space positioning)

## Water Control Integration

Once interaction is working, the overlay will:
- Display current water status (ON/OFF)
- Show water level as percentage
- Display animated progress bar
- Toggle water with button click

The water system automatically:
- Fills at 5 units/sec when ON
- Depletes at 2 units/sec when hydroponics active
- Warns when below 50% and 20%
- Stops depletion if water OFF
