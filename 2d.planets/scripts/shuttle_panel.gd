class_name ShuttlePanel
extends Control

## Shuttle interaction panel (opened on the surface when the player presses E
## near the shuttle).
## Two tabs:
##   BOARD  — big "BOARD SHUTTLE" button that ascends immediately.
##   CARGO  — shuttle hold ↔ player carried drag-and-drop transfer.
##
## Usage (world.gd):
##   var panel := ShuttlePanel.new()
##   layer.add_child(panel)
##   panel.setup(player_node.inventory)
##   panel.board_requested.connect(ascend_shuttle)
##   panel.close_requested.connect(_close_shuttle_panel)

signal board_requested
signal close_requested

# ── Palette ────────────────────────────────────────────────────────────────────
const COLOR_CYAN    := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.60, 1.0)
const COLOR_DIM     := Color(0.30, 0.35, 0.40, 1.0)
const COLOR_VALUE   := Color(0.20, 1.00, 0.40, 1.0)
const COLOR_WARM    := Color(1.00, 0.70, 0.20, 1.0)
const TINT_ACTIVE   := Color(1.0, 1.0, 1.0, 1.0)
const TINT_INACTIVE := Color(0.5, 0.5, 0.5, 1.0)

enum Tab { BOARD, CARGO }

var _current_tab    := Tab.BOARD
var _inventory_ref: InventoryComponent = null
var _player_ref:    Node               = null

var _board_view:        Control        = null
var _cargo_view:        Control        = null
var _tab_board_btn:     Button         = null
var _tab_cargo_btn:     Button         = null
var _shuttle_rows_box:  VBoxContainer  = null
var _player_rows_box:   VBoxContainer  = null
var _shuttle_weight_lbl: Label         = null
var _player_weight_lbl: Label          = null
var _o2_btn:            Button         = null
var _tank_lbl:          Label          = null
var _board_tank_lbl:    Label          = null


func setup(inv: InventoryComponent, player: Node = null) -> void:
	_inventory_ref = inv
	_player_ref    = player
	_build_ui()
	_set_tab(Tab.BOARD)
	populate()


func populate() -> void:
	_rebuild_shuttle_column()
	_rebuild_player_column()
	_refresh_o2_btn()
	_refresh_tank_lbl()


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.50)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 440)
	var sty := StyleBoxFlat.new()
	sty.bg_color     = Color(0.06, 0.08, 0.11, 0.97)
	sty.border_color = Color(0.20, 0.90, 0.90, 0.35)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(4)
	card.add_theme_stylebox_override("panel", sty)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	# ── Header ────────────────────────────────────────────────────────────────
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.text = "SHUTTLE"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", COLOR_CYAN)
	title.add_theme_font_size_override("font_size", 11)
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", COLOR_DIM)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	hdr.add_child(close_btn)

	# ── Tab bar ───────────────────────────────────────────────────────────────
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 0)
	vbox.add_child(tabs)

	_tab_board_btn = _make_tab_btn("BOARD")
	_tab_board_btn.pressed.connect(func() -> void: _set_tab(Tab.BOARD))
	tabs.add_child(_tab_board_btn)

	_tab_cargo_btn = _make_tab_btn("CARGO")
	_tab_cargo_btn.pressed.connect(func() -> void: _set_tab(Tab.CARGO))
	tabs.add_child(_tab_cargo_btn)

	var tab_fill := Control.new()
	tab_fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(tab_fill)

	var sep := ColorRect.new()
	sep.color = Color(0.20, 0.90, 0.90, 0.20)
	sep.custom_minimum_size = Vector2(0, 1)
	vbox.add_child(sep)

	# ── Tab content ───────────────────────────────────────────────────────────
	_board_view = _build_board_view()
	_board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_board_view)

	_cargo_view = _build_cargo_view()
	_cargo_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_cargo_view)


func _build_board_view() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	root.alignment = BoxContainer.ALIGNMENT_CENTER

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	root.add_child(spacer)

	var board_btn := Button.new()
	board_btn.text = "BOARD SHUTTLE  ↑"
	board_btn.custom_minimum_size = Vector2(260, 56)
	board_btn.add_theme_color_override("font_color", COLOR_WARM)
	board_btn.add_theme_font_size_override("font_size", 14)
	board_btn.pressed.connect(func() -> void: board_requested.emit())
	root.add_child(board_btn)

	var hint := Label.new()
	hint.text = "Ascend to spacecraft"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", COLOR_DIM)
	hint.add_theme_font_size_override("font_size", 9)
	root.add_child(hint)

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 3)
	root.add_child(status_box)

	var status_hdr := Label.new()
	status_hdr.text = "SHUTTLE TANKS"
	status_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_hdr.add_theme_color_override("font_color", COLOR_KEY)
	status_hdr.add_theme_font_size_override("font_size", 8)
	status_box.add_child(status_hdr)

	_board_tank_lbl = Label.new()
	_board_tank_lbl.text = "O2: %.0f / %.0f" % [Global.shuttle_o2, Global.MAX_SHUTTLE_O2]
	_board_tank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_board_tank_lbl.add_theme_color_override("font_color", Color(0.20, 1.00, 0.40))
	_board_tank_lbl.add_theme_font_size_override("font_size", 9)
	status_box.add_child(_board_tank_lbl)

	return root


func _build_cargo_view() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var hint := Label.new()
	hint.text = "Drag equipment between shuttle hold and your pack"
	hint.add_theme_color_override("font_color", COLOR_DIM)
	hint.add_theme_font_size_override("font_size", 8)
	root.add_child(hint)

	# ── Quick actions ─────────────────────────────────────────────────────────
	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 8)
	root.add_child(actions_row)

	var svc_lbl := Label.new()
	svc_lbl.text = "SERVICES"
	svc_lbl.add_theme_font_size_override("font_size", 8)
	svc_lbl.add_theme_color_override("font_color", COLOR_KEY)
	svc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions_row.add_child(svc_lbl)

	_o2_btn = Button.new()
	_o2_btn.text                = "REFILL O2"
	_o2_btn.custom_minimum_size = Vector2(90, 22)
	_o2_btn.add_theme_font_size_override("font_size", 9)
	_o2_btn.add_theme_color_override("font_color", Color(0.25, 0.65, 1.0))
	_o2_btn.pressed.connect(_on_o2_refill_pressed)
	actions_row.add_child(_o2_btn)

	_tank_lbl = Label.new()
	_tank_lbl.text = "Tank: %.0f / %.0f" % [Global.shuttle_o2, Global.MAX_SHUTTLE_O2]
	_tank_lbl.add_theme_font_size_override("font_size", 8)
	_tank_lbl.add_theme_color_override("font_color", Color(0.20, 1.00, 0.40))
	_tank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions_row.add_child(_tank_lbl)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	# ── Shuttle hold column ───────────────────────────────────────────────────
	var sh_col := VBoxContainer.new()
	sh_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	sh_col.add_theme_constant_override("separation", 4)
	cols.add_child(sh_col)

	var sh_hdr := Label.new()
	sh_hdr.text = "SHUTTLE HOLD"
	sh_hdr.add_theme_color_override("font_color", COLOR_KEY)
	sh_hdr.add_theme_font_size_override("font_size", 9)
	sh_col.add_child(sh_hdr)

	var sh_sep := ColorRect.new()
	sh_sep.color = COLOR_DIM
	sh_sep.custom_minimum_size = Vector2(0, 1)
	sh_col.add_child(sh_sep)

	var sh_drop := _DropZone.new()
	sh_drop.accept_source = "player"
	sh_drop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sh_drop.on_drop = _transfer_to_shuttle
	sh_col.add_child(sh_drop)

	_shuttle_rows_box = VBoxContainer.new()
	_shuttle_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shuttle_rows_box.add_theme_constant_override("separation", 2)
	sh_drop.add_child(_shuttle_rows_box)

	_shuttle_weight_lbl = Label.new()
	_shuttle_weight_lbl.add_theme_color_override("font_color", COLOR_DIM)
	_shuttle_weight_lbl.add_theme_font_size_override("font_size", 8)
	sh_col.add_child(_shuttle_weight_lbl)

	# Divider
	var div := ColorRect.new()
	div.color = Color(0.20, 0.90, 0.90, 0.12)
	div.custom_minimum_size = Vector2(1, 0)
	cols.add_child(div)

	# ── Player column ─────────────────────────────────────────────────────────
	var pl_col := VBoxContainer.new()
	pl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pl_col.add_theme_constant_override("separation", 4)
	cols.add_child(pl_col)

	var pl_hdr := Label.new()
	pl_hdr.text = "CARRIED"
	pl_hdr.add_theme_color_override("font_color", COLOR_KEY)
	pl_hdr.add_theme_font_size_override("font_size", 9)
	pl_col.add_child(pl_hdr)

	var pl_sep := ColorRect.new()
	pl_sep.color = COLOR_DIM
	pl_sep.custom_minimum_size = Vector2(0, 1)
	pl_col.add_child(pl_sep)

	var pl_drop := _DropZone.new()
	pl_drop.accept_source = "shuttle"
	pl_drop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pl_drop.on_drop = _transfer_to_player
	pl_col.add_child(pl_drop)

	_player_rows_box = VBoxContainer.new()
	_player_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_rows_box.add_theme_constant_override("separation", 2)
	pl_drop.add_child(_player_rows_box)

	_player_weight_lbl = Label.new()
	_player_weight_lbl.add_theme_color_override("font_color", COLOR_DIM)
	_player_weight_lbl.add_theme_font_size_override("font_size", 8)
	pl_col.add_child(_player_weight_lbl)

	return root


func _make_tab_btn(label: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.flat = true
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_color_override("font_color",       COLOR_LIGHT)
	btn.add_theme_color_override("font_hover_color", COLOR_CYAN)
	btn.add_theme_color_override("font_focus_color", COLOR_CYAN)
	return btn


# ── Inventory columns ─────────────────────────────────────────────────────────

func _rebuild_shuttle_column() -> void:
	if _shuttle_rows_box == null:
		return
	for c in _shuttle_rows_box.get_children():
		c.queue_free()

	var equipment: Array = Global.shuttle_inventory.filter(
		func(i: Dictionary) -> bool:
			return i.get("category", "") == "EQUIPMENT" and int(i.get("quantity", 0)) > 0
	)
	if equipment.is_empty():
		var lbl := Label.new()
		lbl.text = "Shuttle hold is empty."
		lbl.add_theme_color_override("font_color", COLOR_DIM)
		lbl.add_theme_font_size_override("font_size", 9)
		_shuttle_rows_box.add_child(lbl)
	else:
		for item: Dictionary in equipment:
			_shuttle_rows_box.add_child(_make_draggable(item, "shuttle"))

	var used := _shuttle_total_weight()
	if _shuttle_weight_lbl != null:
		_shuttle_weight_lbl.text = "Weight: %d / %d" % [used, Global.SHUTTLE_MAX_CAPACITY]


func _rebuild_player_column() -> void:
	if _player_rows_box == null:
		return
	for c in _player_rows_box.get_children():
		c.queue_free()

	var items: Array = _inventory_ref.get_items() if _inventory_ref != null else []
	if items.is_empty():
		var lbl := Label.new()
		lbl.text = "Nothing carried."
		lbl.add_theme_color_override("font_color", COLOR_DIM)
		lbl.add_theme_font_size_override("font_size", 9)
		_player_rows_box.add_child(lbl)
	else:
		for item: Dictionary in items:
			_player_rows_box.add_child(_make_draggable(item, "player"))

	if _player_weight_lbl != null and _inventory_ref != null:
		_player_weight_lbl.text = "Weight: %.0f / %.0f" % [
			_inventory_ref.get_total_weight(),
			_inventory_ref.get_effective_capacity()
		]


func _make_draggable(item: Dictionary, source: String) -> Control:
	var db_entry: Variant = Global.get_item(item.get("id", ""))
	if db_entry == null:
		for e: Dictionary in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db_entry = e
				break
	var tex: Texture2D = Global.get_item_texture(db_entry) if db_entry != null else null
	var slot := _DraggableItem.new()
	slot.init(item, source, tex)
	return slot


# ── Transfer logic ────────────────────────────────────────────────────────────

func _transfer_to_player(item_data: Dictionary) -> void:
	var iname: String = item_data.get("name", "")
	for i: int in range(Global.shuttle_inventory.size()):
		if Global.shuttle_inventory[i].get("name") == iname:
			var available: int = int(Global.shuttle_inventory[i].get("quantity", 1))
			if available <= 0:
				return
			var to_add := item_data.duplicate()
			to_add["quantity"] = 1
			if _inventory_ref != null and _inventory_ref.add_item(to_add):
				if available == 1:
					Global.shuttle_inventory.remove_at(i)
				else:
					Global.shuttle_inventory[i]["quantity"] = available - 1
				_rebuild_shuttle_column()
				_rebuild_player_column()
			return


func _transfer_to_shuttle(item_data: Dictionary) -> void:
	var iname: String = item_data.get("name", "")
	if _inventory_ref != null and _inventory_ref.remove_item(iname, 1):
		var found := false
		for sh_item: Dictionary in Global.shuttle_inventory:
			if sh_item.get("name") == iname:
				sh_item["quantity"] = int(sh_item.get("quantity", 0)) + 1
				found = true
				break
		if not found:
			var to_add := item_data.duplicate()
			to_add["quantity"] = 1
			Global.shuttle_inventory.append(to_add)
		_rebuild_shuttle_column()
		_rebuild_player_column()


func _shuttle_total_weight() -> int:
	var total := 0
	for item: Dictionary in Global.shuttle_inventory:
		total += int(item.get("weight", 1)) * int(item.get("quantity", 1))
	return total


# ── O2 refill ─────────────────────────────────────────────────────────────────

func _on_o2_refill_pressed() -> void:
	if _player_ref == null:
		return
	if Global.shuttle_o2 <= 0.0:
		_refresh_o2_btn()
		return
	var comp = _player_ref.get("player_composition")
	if comp == null:
		return
	var suit = comp.get("eva_suit")
	if suit == null:
		return
	var needed: float = EvaSuit.MAX_OXYGEN - suit.oxygen
	var transferred: float = minf(needed, Global.shuttle_o2)
	suit.refill(transferred)
	Global.shuttle_o2 -= transferred
	Global.eva_oxygen = suit.oxygen
	_refresh_o2_btn()
	_refresh_tank_lbl()


func _refresh_o2_btn() -> void:
	if _o2_btn == null or _player_ref == null:
		return
	var comp = _player_ref.get("player_composition")
	var suit = comp.get("eva_suit") if comp != null else null
	var pct: float = suit.get_pct() if suit != null else 1.0
	if Global.shuttle_o2 <= 0.0:
		_o2_btn.text     = "TANK EMPTY"
		_o2_btn.disabled = true
	elif pct >= 1.0:
		_o2_btn.text     = "O2 FULL"
		_o2_btn.disabled = true
	else:
		_o2_btn.text     = "REFILL O2"
		_o2_btn.disabled = false


func _refresh_tank_lbl() -> void:
	var text := "Tank: %.0f / %.0f" % [Global.shuttle_o2, Global.MAX_SHUTTLE_O2]
	if _tank_lbl != null:
		_tank_lbl.text = text
	if _board_tank_lbl != null:
		_board_tank_lbl.text = "O2: %.0f / %.0f" % [Global.shuttle_o2, Global.MAX_SHUTTLE_O2]


# ── Tab switching ─────────────────────────────────────────────────────────────

func _set_tab(tab: Tab) -> void:
	_current_tab = tab
	if _board_view != null:
		_board_view.visible = (tab == Tab.BOARD)
	if _cargo_view != null:
		_cargo_view.visible = (tab == Tab.CARGO)
	if _tab_board_btn != null:
		_tab_board_btn.modulate = TINT_ACTIVE   if tab == Tab.BOARD else TINT_INACTIVE
	if _tab_cargo_btn != null:
		_tab_cargo_btn.modulate = TINT_ACTIVE   if tab == Tab.CARGO else TINT_INACTIVE


# ── Inner classes ─────────────────────────────────────────────────────────────

class _DraggableItem extends Control:
	var _item:   Dictionary = {}
	var _source: String     = ""
	var _tex:    Texture2D  = null

	func init(item: Dictionary, source: String, tex: Texture2D) -> void:
		_item   = item
		_source = source
		_tex    = tex
		mouse_filter          = Control.MOUSE_FILTER_STOP
		custom_minimum_size   = Vector2(0, 20)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(16, 16)
		icon.stretch_mode        = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter        = Control.MOUSE_FILTER_IGNORE
		if tex != null:
			icon.texture = tex
		row.add_child(icon)

		var name_lbl := Label.new()
		name_lbl.text = item.get("name", "?")
		name_lbl.add_theme_font_size_override("font_size", 9)
		name_lbl.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.mouse_filter          = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_lbl)

		var qty_lbl := Label.new()
		qty_lbl.text = "×%d" % item.get("quantity", 1)
		qty_lbl.add_theme_font_size_override("font_size", 9)
		qty_lbl.add_theme_color_override("font_color", Color(0.20, 1.00, 0.40))
		qty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(qty_lbl)

		var w_lbl := Label.new()
		w_lbl.text = "%dkg" % (int(item.get("weight", 1)) * int(item.get("quantity", 1)))
		w_lbl.add_theme_font_size_override("font_size", 8)
		w_lbl.add_theme_color_override("font_color", Color(0.55, 0.65, 0.60))
		w_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(w_lbl)

		var drag_lbl := Label.new()
		drag_lbl.text = "⠿"
		drag_lbl.add_theme_font_size_override("font_size", 9)
		drag_lbl.add_theme_color_override("font_color", Color(0.30, 0.35, 0.40))
		drag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(drag_lbl)

	func _get_drag_data(_at_position: Vector2) -> Variant:
		var preview := PanelContainer.new()
		var sty := StyleBoxFlat.new()
		sty.bg_color     = Color(0.08, 0.12, 0.16, 0.96)
		sty.border_color = Color(0.20, 0.90, 0.90, 0.60)
		sty.set_border_width_all(1)
		sty.set_corner_radius_all(3)
		preview.add_theme_stylebox_override("panel", sty)

		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 5)
		preview.add_child(inner)

		if _tex != null:
			var picon := TextureRect.new()
			picon.texture             = _tex
			picon.custom_minimum_size = Vector2(14, 14)
			picon.stretch_mode        = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			inner.add_child(picon)

		var plbl := Label.new()
		plbl.text = " %s " % _item.get("name", "?")
		plbl.add_theme_font_size_override("font_size", 9)
		plbl.add_theme_color_override("font_color", Color(0.20, 0.90, 0.90))
		inner.add_child(plbl)

		set_drag_preview(preview)
		return {"item": _item.duplicate(), "source": _source}


class _DropZone extends ScrollContainer:
	var accept_source: String   = ""
	var on_drop:       Callable = Callable()

	func _can_drop_data(_at_pos: Vector2, data: Variant) -> bool:
		return (data is Dictionary
			and data.get("source", "") == accept_source
			and data.get("item", {}).get("category", "") == "EQUIPMENT")

	func _drop_data(_at_pos: Vector2, data: Variant) -> void:
		if on_drop.is_valid():
			on_drop.call(data["item"])
