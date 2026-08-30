extends Node2D
## Draws hull-damage percentage labels above the room oxygen shader overlays.
## Must be a child of spacecraft_base with z_index = 60 (oxygen polys are at 50).

func _draw() -> void:
	if Global.room_damage.is_empty():
		return
	var parent := get_parent()
	if parent == null:
		return

	var repair_tasks: Dictionary  = parent.get("_repair_tasks")       if parent.get("_repair_tasks")       != null else {}
	var player_room:  String      = parent.get("_player_repair_room") if parent.get("_player_repair_room") != null else ""
	var room_centers: Dictionary  = parent.get("ROOM_CENTERS")        if parent.get("ROOM_CENTERS")        != null else {}
	var font := ThemeDB.fallback_font

	for room_id: String in Global.room_damage:
		var hp: float = Global.room_damage.get(room_id, 0.0)
		var pct: int = int(hp * 100)
		if pct <= 0:
			continue  # rounds to 0% — treat as fully repaired, don't draw a stuck label
		var pos: Vector2 = room_centers.get(room_id, Vector2.ZERO)
		if pos == Vector2.ZERO:
			continue
		var r := 3.5 + hp * 2.5
		var repairing: bool = (repair_tasks.has(room_id) and is_instance_valid(repair_tasks.get(room_id))) \
			or player_room == room_id
		var pct_text := "%d%%" % pct
		var label_col := Color(0.25, 1.00, 0.45, 0.95) if repairing \
			else Color(1.0, 0.55, 0.15, 0.90)
		draw_string(font, pos + Vector2(-20.0, -r - 5.0),
			pct_text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, 9, label_col)
