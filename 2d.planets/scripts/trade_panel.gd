class_name TradePanelUI
extends Control

## Emitted when the player presses the team-carry toggle.
## player.gd connects this to add_to_team() / remove_from_team().
signal team_carry_requested(npc: NPC)

## Trade dialogue between the player and an NPC.
##
## Usage (player.gd):
##   _trade_panel.current_team_members = team_members  # set before open()
##   _trade_panel.open(inventory, npc)
##
## The NPC's full inventory stays hidden; only items the NPC is willing
## to trade are shown.  Both sides select one item; pressing "Propose Trade"
## swaps them if both selections are valid.
##
## "TEAM CARRY" button lets the player toggle a carry-assist partnership
## with the current NPC.  Emits team_carry_requested(npc) so player.gd
## can add/remove the team member without the panel needing a back-reference.

# ── Palette (matches PlayerHudPanel) ─────────────────────────────────────────

const COLOR_CYAN    := Color(0.20, 0.90, 0.90, 1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.60, 1.0)
const COLOR_DIM     := Color(0.30, 0.35, 0.40, 1.0)
const COLOR_VALUE   := Color(0.20, 1.00, 0.40, 1.0)
const COLOR_DANGER  := Color(1.00, 0.25, 0.20, 1.0)
const COLOR_SELECT  := Color(0.15, 0.55, 0.55, 0.40)

# ── State ─────────────────────────────────────────────────────────────────────

var _player_inv: InventoryComponent = null
var _npc:        NPC                = null

var _player_offer: Dictionary = {}
var _npc_offer:    Dictionary = {}
var _npc_offers:   Array      = []    # subset NPC is willing to trade

## Set by player.gd before calling open() so the button can show the right label.
var current_team_members: Array = []

# Row containers rebuilt on each open
var _player_rows:  VBoxContainer = null
var _npc_rows:     VBoxContainer = null
var _status_lbl:   Label         = null
var _trade_btn:    Button        = null
var _team_btn:     Button        = null
var _offer_lbl:    Label         = null
var _receive_lbl:  Label         = null
var _npc_name_lbl: Label         = null

# NPC vitals display
var _vitals_bars:  Array[ProgressBar] = []
var _vitals_conns: Array[Callable]    = []   # signal connections to disconnect on close
var _speak_btn:    Button             = null
var _talk_conn:    Callable           = Callable()


func _ready() -> void:
	_build_ui()
	visible = false


# ── Public API ────────────────────────────────────────────────────────────────

func open(player_inv: InventoryComponent, npc: NPC) -> void:
	_player_inv   = player_inv
	_npc          = npc
	_player_offer = {}
	_npc_offer    = {}
	_npc_offers   = _pick_npc_offers(npc)
	_npc_name_lbl.text = npc.npc_name.to_upper()
	_connect_vitals(npc)
	_refresh_vitals()
	_connect_talk(npc)
	_refresh_lists()
	_refresh_footer()
	_refresh_team_btn()
	if _speak_btn != null:
		_speak_btn.disabled = false
	visible = true


func _connect_vitals(npc: NPC) -> void:
	_disconnect_vitals()
	if npc.vitals == null:
		return
	var cb := Callable(self, "_refresh_vitals")
	for sig in [npc.vitals.health_changed, npc.vitals.food_changed,
				npc.vitals.mood_changed,   npc.vitals.daily_stamina_changed]:
		sig.connect(cb)
		_vitals_conns.append(cb)


func _disconnect_vitals() -> void:
	if _npc == null or _npc.vitals == null or _vitals_conns.is_empty():
		_vitals_conns.clear()
		return
	var cb := _vitals_conns[0]
	for sig in [_npc.vitals.health_changed, _npc.vitals.food_changed,
				_npc.vitals.mood_changed,   _npc.vitals.daily_stamina_changed]:
		if sig.is_connected(cb):
			sig.disconnect(cb)
	_vitals_conns.clear()


func _refresh_vitals(_unused: float = 0.0) -> void:
	if _npc == null or _npc.vitals == null or _vitals_bars.size() < 4:
		return
	var v := _npc.vitals
	_vitals_bars[0].value = v.health
	_vitals_bars[1].value = v.food
	_vitals_bars[2].value = v.mood
	_vitals_bars[3].value = v.daily_stamina


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Dim backdrop
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.50)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Centred card
	var wrap := CenterContainer.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(wrap)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 420)
	var sty := StyleBoxFlat.new()
	sty.bg_color = Color(0.05, 0.07, 0.10, 0.97)
	sty.border_color = Color(0.20, 0.90, 0.90, 0.30)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(5)
	sty.content_margin_left   = 0
	sty.content_margin_right  = 0
	sty.content_margin_top    = 0
	sty.content_margin_bottom = 0
	card.add_theme_stylebox_override("panel", sty)
	wrap.add_child(card)

	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_left",   16)
	outer.add_theme_constant_override("margin_right",  16)
	outer.add_theme_constant_override("margin_top",    12)
	outer.add_theme_constant_override("margin_bottom", 12)
	card.add_child(outer)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	outer.add_child(root)

	# ── Header ─────────────────────────────────────────────────────────────────
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	root.add_child(hdr)

	var title := Label.new()
	title.text = "TRADE  ·"
	title.add_theme_color_override("font_color", COLOR_KEY)
	title.add_theme_font_size_override("font_size", Global.fs(11))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(title)

	_npc_name_lbl = Label.new()
	_npc_name_lbl.add_theme_color_override("font_color", COLOR_CYAN)
	_npc_name_lbl.add_theme_font_size_override("font_size", Global.fs(12))
	_npc_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_npc_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hdr.add_child(_npc_name_lbl)

	var close := Button.new()
	close.text = "  ×  "
	close.flat = true
	close.add_theme_font_size_override("font_size", Global.fs(16))
	close.add_theme_color_override("font_color", COLOR_DIM)
	close.add_theme_color_override("font_hover_color", COLOR_LIGHT)
	close.pressed.connect(func(): _disconnect_vitals(); _disconnect_talk(); visible = false)
	hdr.add_child(close)

	# ── Separator ──────────────────────────────────────────────────────────────
	var sep := ColorRect.new()
	sep.color = Color(0.20, 0.90, 0.90, 0.15)
	sep.custom_minimum_size = Vector2(0, 1)
	root.add_child(sep)

	# ── NPC vitals row ─────────────────────────────────────────────────────────
	var vitals_row := HBoxContainer.new()
	vitals_row.add_theme_constant_override("separation", 6)
	root.add_child(vitals_row)

	const VITAL_COLORS: Array[Color] = [
		Color(0.85, 0.20, 0.20),   # health  — red
		Color(0.88, 0.58, 0.15),   # food    — orange
		Color(0.40, 0.80, 0.55),   # mood    — green
		Color(0.28, 0.48, 0.90),   # stamina — blue
	]
	const VITAL_LABELS: Array[String] = ["HP", "FOOD", "MOOD", "STAM"]

	for i in 4:
		var stat_box := HBoxContainer.new()
		stat_box.add_theme_constant_override("separation", 3)
		stat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vitals_row.add_child(stat_box)

		var lbl := Label.new()
		lbl.text = VITAL_LABELS[i]
		lbl.add_theme_font_size_override("font_size", Global.fs(7))
		lbl.add_theme_color_override("font_color", VITAL_COLORS[i].darkened(0.1))
		lbl.custom_minimum_size = Vector2(32, 0)
		stat_box.add_child(lbl)

		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value     = 100.0
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 6)
		var bg_sty := StyleBoxFlat.new()
		bg_sty.bg_color = Color(0.08, 0.10, 0.14)
		bg_sty.set_corner_radius_all(2)
		var fill_sty := StyleBoxFlat.new()
		fill_sty.bg_color = VITAL_COLORS[i]
		fill_sty.set_corner_radius_all(2)
		bar.add_theme_stylebox_override("background", bg_sty)
		bar.add_theme_stylebox_override("fill",       fill_sty)
		stat_box.add_child(bar)
		_vitals_bars.append(bar)

	var vitals_sep := ColorRect.new()
	vitals_sep.color = Color(0.20, 0.90, 0.90, 0.15)
	vitals_sep.custom_minimum_size = Vector2(0, 1)
	root.add_child(vitals_sep)

	# ── Two-column inventory area ───────────────────────────────────────────────
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	_player_rows = _build_column(cols, "YOUR ITEMS")
	var divider := ColorRect.new()
	divider.color = Color(0.20, 0.90, 0.90, 0.12)
	divider.custom_minimum_size = Vector2(1, 0)
	cols.add_child(divider)
	_npc_rows = _build_column(cols, "THEY OFFER")

	# ── Footer ─────────────────────────────────────────────────────────────────
	var footer_sep := ColorRect.new()
	footer_sep.color = Color(0.20, 0.90, 0.90, 0.15)
	footer_sep.custom_minimum_size = Vector2(0, 1)
	root.add_child(footer_sep)

	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 4)
	root.add_child(footer)

	_offer_lbl = Label.new()
	_offer_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	_offer_lbl.add_theme_color_override("font_color", COLOR_KEY)
	footer.add_child(_offer_lbl)

	_receive_lbl = Label.new()
	_receive_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	_receive_lbl.add_theme_color_override("font_color", COLOR_KEY)
	footer.add_child(_receive_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	footer.add_child(btn_row)

	_status_lbl = Label.new()
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	_status_lbl.add_theme_color_override("font_color", COLOR_VALUE)
	btn_row.add_child(_status_lbl)

	_team_btn = Button.new()
	_team_btn.text = "TEAM CARRY"
	_team_btn.flat = false
	_team_btn.add_theme_font_size_override("font_size", Global.fs(10))
	_team_btn.pressed.connect(_on_team_carry_pressed)
	btn_row.add_child(_team_btn)

	_trade_btn = Button.new()
	_trade_btn.text = "PROPOSE TRADE"
	_trade_btn.flat = false
	_trade_btn.add_theme_font_size_override("font_size", Global.fs(10))
	_trade_btn.pressed.connect(_on_trade_pressed)
	btn_row.add_child(_trade_btn)

	_speak_btn = Button.new()
	_speak_btn.text = "SPEAK"
	_speak_btn.flat = false
	_speak_btn.add_theme_font_size_override("font_size", Global.fs(10))
	_speak_btn.pressed.connect(_on_speak_pressed)
	btn_row.add_child(_speak_btn)


func _build_column(parent: HBoxContainer, heading: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	parent.add_child(col)

	var lbl := Label.new()
	lbl.text = heading
	lbl.add_theme_color_override("font_color", COLOR_KEY)
	lbl.add_theme_font_size_override("font_size", Global.fs(9))
	col.add_child(lbl)

	var sep := ColorRect.new()
	sep.color = COLOR_DIM
	sep.custom_minimum_size = Vector2(0, 1)
	col.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)

	return rows


# ── List population ────────────────────────────────────────────────────────────

func _refresh_lists() -> void:
	_clear_rows(_player_rows)
	_clear_rows(_npc_rows)

	var p_items := _player_inv.get_items() if _player_inv else []
	if p_items.is_empty():
		_placeholder(_player_rows, "Nothing to offer.")
	else:
		for item in p_items:
			_add_row(_player_rows, item, true)

	if _npc_offers.is_empty():
		_placeholder(_npc_rows, "Nothing available.")
	else:
		for item in _npc_offers:
			_add_row(_npc_rows, item, false)


func _clear_rows(box: VBoxContainer) -> void:
	for child in box.get_children():
		child.queue_free()


func _placeholder(box: VBoxContainer, msg: String) -> void:
	var lbl := Label.new()
	lbl.text = msg
	lbl.add_theme_color_override("font_color", COLOR_DIM)
	lbl.add_theme_font_size_override("font_size", Global.fs(9))
	box.add_child(lbl)


func _add_row(box: VBoxContainer, item: Dictionary, is_player_side: bool) -> void:
	# Wrapper so icon + button sit in one row.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(row)

	# Icon from atlas (look up DB entry by id or by name).
	var db_entry: Variant = Global.get_item(item.get("id", ""))
	if db_entry == null:
		for entry in Global.items_db:
			if entry.get("name", "") == item.get("name", ""):
				db_entry = entry
				break
	var icon_tex: Texture2D = Global.get_item_texture(db_entry) if db_entry != null else null
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(14, 14)
	icon.stretch_mode        = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if icon_tex != null:
		icon.texture = icon_tex
	else:
		icon.modulate = Color(0.3, 0.35, 0.4, 0.5)
	row.add_child(icon)

	var btn := Button.new()
	btn.text = "%s  ×%d" % [item.get("name", "?"), item.get("quantity", 1)]
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", Global.fs(9))
	btn.add_theme_color_override("font_color", COLOR_LIGHT)
	btn.add_theme_color_override("font_hover_color", COLOR_CYAN)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if is_player_side:
		btn.pressed.connect(func(): _select_player_item(item, btn))
	else:
		btn.pressed.connect(func(): _select_npc_item(item, btn))

	row.add_child(btn)


# ── Selection ─────────────────────────────────────────────────────────────────

func _select_player_item(item: Dictionary, btn: Button) -> void:
	_player_offer = item
	_highlight_selection(_player_rows, btn)
	_refresh_footer()


func _select_npc_item(item: Dictionary, btn: Button) -> void:
	_npc_offer = item
	_highlight_selection(_npc_rows, btn)
	_refresh_footer()


func _highlight_selection(box: VBoxContainer, selected: Button) -> void:
	for row in box.get_children():
		# Rows are now HBoxContainer wrappers containing [TextureRect, Button].
		if row is HBoxContainer:
			for child in row.get_children():
				if child is Button:
					child.add_theme_color_override("font_color",
						COLOR_CYAN if child == selected else COLOR_LIGHT)


func _refresh_footer() -> void:
	var has_offer   := not _player_offer.is_empty()
	var has_receive := not _npc_offer.is_empty()

	_offer_lbl.text   = "Offering:   %s" % _player_offer.get("name", "—")
	_receive_lbl.text = "Receiving:  %s" % _npc_offer.get("name", "—")
	_trade_btn.disabled  = not (has_offer and has_receive)
	_status_lbl.text     = ""


# ── Trade execution ───────────────────────────────────────────────────────────

func _on_trade_pressed() -> void:
	if _player_offer.is_empty() or _npc_offer.is_empty():
		return

	var offer_name:   String = _player_offer.get("name", "")
	var receive_name: String = _npc_offer.get("name", "")

	# Remove one unit of the offered item from the player
	if not _player_inv.remove_item(offer_name, 1):
		_status_lbl.text = "Trade failed — item no longer available."
		_status_lbl.add_theme_color_override("font_color", COLOR_DANGER)
		return

	# Give the NPC's offered item to the player
	var to_give := _npc_offer.duplicate()
	to_give["quantity"] = 1
	_player_inv.add_item(to_give)

	# Update NPC inventory: give them the player's item, remove theirs
	_npc.inventory.add_item({"name": offer_name, "category": _player_offer.get("category","MISC"),
							 "quantity": 1, "weight": _player_offer.get("weight", 1)})
	_npc.inventory.remove_item(receive_name, 1)

	# Remove trade offer if qty depleted
	for i in range(_npc_offers.size()):
		if _npc_offers[i].get("name") == receive_name:
			var q: int = int(_npc_offers[i].get("quantity", 1)) - 1
			if q <= 0:
				_npc_offers.remove_at(i)
			else:
				_npc_offers[i]["quantity"] = q
			break

	_status_lbl.add_theme_color_override("font_color", COLOR_VALUE)
	_status_lbl.text  = "Trade complete!"
	_player_offer = {}
	_npc_offer    = {}
	_refresh_lists()
	_refresh_footer()


# ── Team carry ────────────────────────────────────────────────────────────────

func _on_team_carry_pressed() -> void:
	team_carry_requested.emit(_npc)
	# Flip local state immediately so the button reflects the change.
	# player.gd will update current_team_members before the next open().
	if _npc in current_team_members:
		current_team_members.erase(_npc)
	else:
		current_team_members.append(_npc)
	_refresh_team_btn()


func _refresh_team_btn() -> void:
	if _team_btn == null:
		return
	var is_partner: bool = (_npc != null and _npc in current_team_members)
	if is_partner:
		_team_btn.text = "END TEAM CARRY"
		_team_btn.add_theme_color_override("font_color", COLOR_DANGER)
	else:
		_team_btn.text = "TEAM CARRY"
		_team_btn.remove_theme_color_override("font_color")


# ── Speak ─────────────────────────────────────────────────────────────────────

func _connect_talk(npc: NPC) -> void:
	_disconnect_talk()
	if npc.social == null:
		return
	_talk_conn = func(other: CharacterBody2D, _ctx: String, mood_delta: float) -> void:
		_on_npc_talked(other, mood_delta)
	npc.social.talked_to.connect(_talk_conn)


func _disconnect_talk() -> void:
	if _npc == null or _npc.social == null or not _talk_conn.is_valid():
		_talk_conn = Callable()
		return
	if _npc.social.talked_to.is_connected(_talk_conn):
		_npc.social.talked_to.disconnect(_talk_conn)
	_talk_conn = Callable()


func _on_speak_pressed() -> void:
	if _npc == null or _npc.social == null:
		return
	_npc.social.force_social_talk()
	_speak_btn.disabled = true
	# Re-enable after 3 s — long enough for the expression bubble to finish.
	get_tree().create_timer(3.0).timeout.connect(
		func() -> void:
			if is_instance_valid(_speak_btn):
				_speak_btn.disabled = false)


func _on_npc_talked(_other: CharacterBody2D, mood_delta: float) -> void:
	if _status_lbl == null:
		return
	if mood_delta >= 0.0:
		_status_lbl.add_theme_color_override("font_color", COLOR_VALUE)
		_status_lbl.text = "+%.0f mood — friendly exchange" % mood_delta
	else:
		_status_lbl.add_theme_color_override("font_color", COLOR_DANGER)
		_status_lbl.text = "%.0f mood — tense exchange" % mood_delta


# ── NPC offer generation ──────────────────────────────────────────────────────

func _pick_npc_offers(npc: NPC) -> Array:
	## Return up to 4 items from the NPC's inventory that they're willing to trade.
	## A fresh NPC with no inventory returns an empty list.
	var all := npc.inventory.get_items()
	if all.is_empty():
		return []
	all.shuffle()
	var out: Array = []
	for item in all:
		if int(item.get("quantity", 1)) > 0:
			var copy = item.duplicate()
			copy["quantity"] = mini(int(item.get("quantity", 1)), 3)
			out.append(copy)
		if out.size() >= 4:
			break
	return out
