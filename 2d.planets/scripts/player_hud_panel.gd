class_name PlayerHudPanel
extends Control

## Player character sheet — toggled with the I key.
## Two tabs: SKILLS (levels + XP bars) and INVENTORY (personal items).
## Built entirely in code; attach as a child of a CanvasLayer on the player.

# ── Palette ────────────────────────────────────────────────────────────────────
const COLOR_CYAN    := Color(0.2,  0.9,  0.9,  1.0)
const COLOR_CAUTION := Color(1.0,  0.85, 0.1,  1.0)
const COLOR_VALUE   := Color(0.2,  1.0,  0.4,  1.0)
const COLOR_DANGER  := Color(1.0,  0.25, 0.2,  1.0)
const COLOR_KEY     := Color(0.55, 0.65, 0.6,  1.0)
const COLOR_LIGHT   := Color(0.88, 0.88, 0.88, 1.0)
const COLOR_DIM     := Color(0.3,  0.35, 0.4,  1.0)

const TINT_ACTIVE   := Color(1.0,  1.0,  1.0,  1.0)
const TINT_INACTIVE := Color(0.4,  0.4,  0.4,  1.0)

## Accent colour per skill — extend when new skills are added to SkillComponent.
const SKILL_COLORS: Dictionary = {
	SkillComponent.STRENGTH:    Color(0.95, 0.30, 0.30, 1.0),  # red
	SkillComponent.PILOTING:    Color(1.0,  0.65, 0.1,  1.0),  # orange
	SkillComponent.NAVIGATION:  Color(0.3,  0.7,  1.0,  1.0),  # blue
	SkillComponent.BIOLOGY:     Color(0.3,  0.95, 0.45, 1.0),  # green
	SkillComponent.ENGINEERING: Color(0.9,  0.6,  0.2,  1.0),  # amber
	SkillComponent.SCIENCE:     Color(0.2,  0.9,  0.9,  1.0),  # cyan
	SkillComponent.COOKING:     Color(0.95, 0.5,  0.25, 1.0),  # warm orange
	SkillComponent.SCULPTING:   Color(0.85, 0.65, 0.35, 1.0),  # sandy amber
}

enum Tab { SKILLS, INVENTORY }

var _current_tab:   Tab                = Tab.INVENTORY
var _skills_ref:    SkillComponent     = null
var _inventory_ref: InventoryComponent = null
var _player_ref:    Node               = null

# Runtime node refs
var _skills_view:    Control
var _inventory_view: Control
var _tab_skills_btn: Button
var _tab_inv_btn:    Button
var _skill_rows_box: VBoxContainer  # rebuilt on each open

# Inventory transfer UI — rebuilt on each populate()
var _shuttle_rows_box:   VBoxContainer = null
var _player_rows_box:    VBoxContainer = null
var _shuttle_weight_lbl: Label         = null
var _player_weight_lbl:  Label         = null
var _o2_refill_row:      Control       = null
var _o2_refill_btn:      Button        = null
var _eva_toggle_btn:     Button        = null
var _eva_o2_bar:         ProgressBar   = null

# Shuttle Hold column + its divider — hidden unless near the shuttle or the
# ship's Ship Storage machine (see _rebuild_inventory_rows()). Its contents
# aren't reachable from anywhere else, so showing it unconditionally implied
# the shuttle hold was always at hand, which it isn't.
var _shuttle_col:     Control = null
var _shuttle_col_div: Control = null


func _ready() -> void:
	_build_ui()


# ── Public API ─────────────────────────────────────────────────────────────────

## Call this with the player's SkillComponent and InventoryComponent before making the panel visible.
func setup(skills: SkillComponent, inv: InventoryComponent = null, player: Node = null) -> void:
	_skills_ref    = skills
	_inventory_ref = inv
	_player_ref    = player


## Refresh all displayed data from the current game state.
func populate() -> void:
	_rebuild_skill_rows()
	_rebuild_inventory_rows()
	_set_tab(_current_tab)


## Lightweight refresh of the player weight label only — call when team changes.
func refresh_weight() -> void:
	_rebuild_player_column()


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks pass through backdrop edges

	# Semi-transparent backdrop
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.45)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	# Centred card
	var center_wrap := CenterContainer.new()
	center_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center_wrap)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 480)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color     = Color(0.06, 0.08, 0.11, 0.97)
	card_style.border_color = Color(0.2, 0.9, 0.9, 0.35)
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(5)
	card_style.content_margin_left = 0.0
	card_style.content_margin_right  = 0.0
	card_style.content_margin_top  = 0.0
	card_style.content_margin_bottom = 0.0
	card.add_theme_stylebox_override("panel", card_style)
	center_wrap.add_child(card)

	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_left",   16)
	outer.add_theme_constant_override("margin_right",  16)
	outer.add_theme_constant_override("margin_top",    12)
	outer.add_theme_constant_override("margin_bottom", 12)
	card.add_child(outer)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	outer.add_child(root_vbox)

	# ── Header ─────────────────────────────────────────────────────────────────
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header_row)

	var name_lbl := Label.new()
	name_lbl.text = Global.player_name.to_upper()
	name_lbl.add_theme_color_override("font_color", COLOR_CYAN)
	name_lbl.add_theme_font_size_override("font_size", Global.fs(13))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.text = Global.player_role.to_upper()
	role_lbl.add_theme_color_override("font_color", COLOR_KEY)
	role_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	role_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(role_lbl)

	# ── Tab row ────────────────────────────────────────────────────────────────
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	root_vbox.add_child(tab_row)

	_tab_skills_btn = _make_tab_btn("SKILLS")
	_tab_skills_btn.pressed.connect(func(): _set_tab(Tab.SKILLS))
	tab_row.add_child(_tab_skills_btn)

	_tab_inv_btn = _make_tab_btn("INVENTORY")
	_tab_inv_btn.pressed.connect(func(): _set_tab(Tab.INVENTORY))
	tab_row.add_child(_tab_inv_btn)

	# Spacer + close button
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "  X  "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color",       Color(0.55, 0.55, 0.55))
	close_btn.add_theme_color_override("font_hover_color", COLOR_LIGHT)
	close_btn.add_theme_font_size_override("font_size", Global.fs(16))
	close_btn.pressed.connect(func(): visible = false)
	tab_row.add_child(close_btn)

	# Separator
	var sep := ColorRect.new()
	sep.color = Color(0.2, 0.9, 0.9, 0.18)
	sep.custom_minimum_size = Vector2(0, 1)
	root_vbox.add_child(sep)

	# ── Skills view ────────────────────────────────────────────────────────────
	_skills_view = _build_skills_view()
	_skills_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_skills_view)

	# ── Inventory view ─────────────────────────────────────────────────────────
	_inventory_view = _build_inventory_view()
	_inventory_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_inventory_view)

	# ── Hint footer ────────────────────────────────────────────────────────────
	var hint := Label.new()
	hint.text = "[I] toggle  ·  [ESC] close"
	hint.add_theme_color_override("font_color", Color(0.3, 0.35, 0.4, 0.8))
	hint.add_theme_font_size_override("font_size", Global.fs(8))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root_vbox.add_child(hint)


# ── Skills tab ─────────────────────────────────────────────────────────────────

func _build_skills_view() -> Control:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL

	_skill_rows_box = VBoxContainer.new()
	_skill_rows_box.add_theme_constant_override("separation", 10)
	_skill_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_skill_rows_box)

	return scroll


func _rebuild_skill_rows() -> void:
	for child in _skill_rows_box.get_children():
		child.queue_free()

	if _skills_ref == null:
		var placeholder := Label.new()
		placeholder.text = "No skill data."
		placeholder.add_theme_color_override("font_color", COLOR_KEY)
		_skill_rows_box.add_child(placeholder)
		return

	for skill_name in SkillComponent.SKILL_NAMES:
		_skill_rows_box.add_child(_make_skill_row(skill_name))

	# Also show any extra skills registered at runtime (mods, DLC…)
	for skill_name in _skills_ref.get_skill_names():
		if skill_name not in SkillComponent.SKILL_NAMES:
			_skill_rows_box.add_child(_make_skill_row(skill_name))


func _make_skill_row(skill_name: String) -> Control:
	var accent: Color = SKILL_COLORS.get(skill_name, COLOR_CYAN)
	var level:  int   = _skills_ref.get_level(skill_name)
	var xp:     float = _skills_ref.get_xp(skill_name)
	var prog:   float = _skills_ref.get_xp_progress(skill_name)
	var xp_cap: float = SkillComponent.xp_for_next_level(level)
	var is_max: bool  = level >= SkillComponent.MAX_LEVEL

	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)

	# ── Top line: skill name + level badge ────────────────────────────────────
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	row.add_child(top)

	var name_lbl := Label.new()
	name_lbl.text = skill_name.to_upper()
	name_lbl.add_theme_color_override("font_color", COLOR_LIGHT)
	name_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)

	# Level badge
	var badge_panel := Panel.new()
	badge_panel.custom_minimum_size = Vector2(44, 18)
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color     = Color(accent.r, accent.g, accent.b, 0.15)
	badge_style.border_color = accent
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(2)
	badge_panel.add_theme_stylebox_override("panel", badge_style)

	var badge_lbl := Label.new()
	badge_lbl.text = "Lv %d" % level if not is_max else "MAX"
	badge_lbl.add_theme_color_override("font_color", accent)
	badge_lbl.add_theme_font_size_override("font_size", Global.fs(9))
	badge_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	badge_panel.add_child(badge_lbl)
	top.add_child(badge_panel)

	# ── XP bar ────────────────────────────────────────────────────────────────
	var bar_bg := Panel.new()
	bar_bg.custom_minimum_size = Vector2(0, 6)
	bar_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar_bg_style := StyleBoxFlat.new()
	bar_bg_style.bg_color = Color(0.1, 0.12, 0.16, 1.0)
	bar_bg_style.set_corner_radius_all(2)
	bar_bg.add_theme_stylebox_override("panel", bar_bg_style)
	row.add_child(bar_bg)

	var fill_pct := prog if not is_max else 1.0
	if fill_pct > 0.0:
		var bar_fill := ColorRect.new()
		bar_fill.color = Color(accent.r, accent.g, accent.b, 0.8)
		bar_fill.set_anchor(SIDE_LEFT,   0.0)
		bar_fill.set_anchor(SIDE_RIGHT,  fill_pct)
		bar_fill.set_anchor(SIDE_TOP,    0.0)
		bar_fill.set_anchor(SIDE_BOTTOM, 1.0)
		bar_fill.set_offset(SIDE_LEFT,   0)
		bar_fill.set_offset(SIDE_RIGHT,  0)
		bar_fill.set_offset(SIDE_TOP,    0)
		bar_fill.set_offset(SIDE_BOTTOM, 0)
		bar_bg.add_child(bar_fill)

	# ── XP sub-label ──────────────────────────────────────────────────────────
	var xp_lbl := Label.new()
	if is_max:
		xp_lbl.text = "Mastered"
	else:
		xp_lbl.text = "%.0f / %.0f XP" % [xp, xp_cap]
	xp_lbl.add_theme_color_override("font_color", COLOR_KEY)
	xp_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(xp_lbl)

	return row


# ── Inventory tab ──────────────────────────────────────────────────────────────

func _build_inventory_view() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# Hint
	var hint := Label.new()
	hint.text = "Drag to transfer  ·  Double-click carried item to equip [1]/[2]  ·  Double-click shuttle item to take it"
	hint.add_theme_color_override("font_color", COLOR_DIM)
	hint.add_theme_font_size_override("font_size", Global.fs(8))
	root.add_child(hint)

	# ── Shuttle quick-actions (visible only when near shuttle) ─────────────────
	_o2_refill_row = HBoxContainer.new()
	_o2_refill_row.add_theme_constant_override("separation", 8)
	_o2_refill_row.visible = false
	root.add_child(_o2_refill_row)

	var o2_icon_lbl := Label.new()
	o2_icon_lbl.text = "SHUTTLE"
	o2_icon_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	o2_icon_lbl.add_theme_color_override("font_color", COLOR_KEY)
	o2_icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_o2_refill_row.add_child(o2_icon_lbl)

	_o2_refill_btn = Button.new()
	_o2_refill_btn.text = "REFILL O2"
	_o2_refill_btn.custom_minimum_size = Vector2(90, 22)
	_o2_refill_btn.add_theme_font_size_override("font_size", Global.fs(9))
	_o2_refill_btn.add_theme_color_override("font_color", Color(0.25, 0.65, 1.0))
	_o2_refill_btn.pressed.connect(_on_o2_refill_pressed)
	_o2_refill_row.add_child(_o2_refill_btn)

	# ── Two columns ────────────────────────────────────────────────────────────
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	# Shuttle column
	var sh_col := VBoxContainer.new()
	sh_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	sh_col.add_theme_constant_override("separation", 4)
	cols.add_child(sh_col)
	_shuttle_col = sh_col

	var sh_hdr := Label.new()
	sh_hdr.text = "SHUTTLE HOLD"
	sh_hdr.add_theme_color_override("font_color", COLOR_KEY)
	sh_hdr.add_theme_font_size_override("font_size", Global.fs(9))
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
	_shuttle_weight_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	sh_col.add_child(_shuttle_weight_lbl)

	# Divider
	var div := ColorRect.new()
	div.color = Color(0.20, 0.90, 0.90, 0.12)
	div.custom_minimum_size = Vector2(1, 0)
	cols.add_child(div)
	_shuttle_col_div = div

	# Player column
	var pl_col := VBoxContainer.new()
	pl_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl_col.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	pl_col.add_theme_constant_override("separation", 4)
	cols.add_child(pl_col)

	var pl_hdr := Label.new()
	pl_hdr.text = "CARRIED"
	pl_hdr.add_theme_color_override("font_color", COLOR_KEY)
	pl_hdr.add_theme_font_size_override("font_size", Global.fs(9))
	pl_col.add_child(pl_hdr)

	var pl_sep := ColorRect.new()
	pl_sep.color = COLOR_DIM
	pl_sep.custom_minimum_size = Vector2(0, 1)
	pl_col.add_child(pl_sep)

	# ── EVA suit slot ─────────────────────────────────────────────────────────
	var eva_row := HBoxContainer.new()
	eva_row.add_theme_constant_override("separation", 5)
	pl_col.add_child(eva_row)

	var eva_lbl := Label.new()
	eva_lbl.text = "EVA SUIT"
	eva_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	eva_lbl.add_theme_color_override("font_color", Color(0.25, 0.65, 1.0))
	eva_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eva_row.add_child(eva_lbl)

	_eva_o2_bar = ProgressBar.new()
	_eva_o2_bar.min_value        = 0.0
	_eva_o2_bar.max_value        = 100.0
	_eva_o2_bar.value            = 100.0
	_eva_o2_bar.show_percentage  = false
	_eva_o2_bar.custom_minimum_size = Vector2(50, 10)
	_eva_o2_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_eva_o2_bar.modulate         = Color(0.25, 0.65, 1.0)
	eva_row.add_child(_eva_o2_bar)

	_eva_toggle_btn = Button.new()
	_eva_toggle_btn.custom_minimum_size = Vector2(62, 18)
	_eva_toggle_btn.add_theme_font_size_override("font_size", Global.fs(8))
	_eva_toggle_btn.pressed.connect(_on_eva_toggle)
	eva_row.add_child(_eva_toggle_btn)

	var eva_sep := ColorRect.new()
	eva_sep.color = COLOR_DIM
	eva_sep.custom_minimum_size = Vector2(0, 1)
	pl_col.add_child(eva_sep)

	var pl_drop := _DropZone.new()
	pl_drop.accept_source = "shuttle"
	pl_drop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pl_drop.on_drop = _transfer_to_player
	pl_drop.on_hand_drop = _on_hand_drop_to_inventory
	pl_col.add_child(pl_drop)

	_player_rows_box = VBoxContainer.new()
	_player_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_rows_box.add_theme_constant_override("separation", 2)
	pl_drop.add_child(_player_rows_box)

	_player_weight_lbl = Label.new()
	_player_weight_lbl.add_theme_color_override("font_color", COLOR_DIM)
	_player_weight_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	pl_col.add_child(_player_weight_lbl)

	return root


func _rebuild_inventory_rows() -> void:
	var is_near: bool = _player_ref != null and bool(_player_ref.get("near_shuttle"))
	if _o2_refill_row != null:
		_o2_refill_row.visible = is_near
	if _o2_refill_btn != null:
		_o2_refill_btn.text     = "REFILL O2"
		_o2_refill_btn.disabled = false

	# Shuttle Hold is only reachable when near the shuttle (surface or ship's
	# shuttle bay) or the ship's Ship Storage machine — see spacecraft_base.gd's
	# _tick_cargo_proximity() and shuttle.gd's Area2D for where these are set.
	var can_reach_shuttle: bool = is_near \
		or (_player_ref != null and bool(_player_ref.get("near_ship_storage")))
	if _shuttle_col != null:
		_shuttle_col.visible = can_reach_shuttle
	if _shuttle_col_div != null:
		_shuttle_col_div.visible = can_reach_shuttle

	_refresh_eva_slot()
	_rebuild_shuttle_column()
	_rebuild_player_column()


func _get_eva_suit() -> EvaSuit:
	var comp := _get_player_composition()
	return comp.get("eva_suit") if comp != null else null


func _get_player_composition() -> PlayerComposition:
	if _player_ref == null:
		return null
	return _player_ref.get("player_composition")


func _refresh_eva_slot() -> void:
	var suit := _get_eva_suit()
	if _eva_toggle_btn == null or _eva_o2_bar == null:
		return
	if suit == null:
		_eva_toggle_btn.text     = "N/A"
		_eva_toggle_btn.disabled = true
		_eva_o2_bar.value        = 0.0
		return
	_eva_o2_bar.value = suit.oxygen
	if suit.active:
		_eva_toggle_btn.text = "TAKE OFF"
		_eva_toggle_btn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.2))
	else:
		_eva_toggle_btn.text = "PUT ON"
		_eva_toggle_btn.add_theme_color_override("font_color", Color(0.25, 0.65, 1.0))
	_eva_toggle_btn.disabled = false


func _on_eva_toggle() -> void:
	var suit := _get_eva_suit()
	if suit == null:
		return
	if suit.active:
		var actions = _player_ref.get("actions") if _player_ref != null else null
		if actions != null and actions.context == ActionComponent.Context.SURFACE:
			_confirm_suit_removal(suit)
		else:
			suit.deactivate()
			_set_suit_visual(false)
			_refresh_eva_slot()
	else:
		suit.activate()
		_set_suit_visual(true)
		_refresh_eva_slot()


## Swaps the player's sprite between clothes and EVA suit — deactivate()/
## activate() only touch oxygen tracking, so callers must pair them with
## this (matches the EVA Station panel's suit.deactivate()+set_suit_mode()
## pattern in spacecraft_base.gd's _finish_eva_suit_change()).
func _set_suit_visual(wearing: bool) -> void:
	var comp := _get_player_composition()
	if comp != null:
		comp.set_suit_mode(wearing)


func _confirm_suit_removal(suit: EvaSuit) -> void:
	var warning: String
	if Global.atmosphere_is_safe_to_breathe():
		warning = "The air here is breathable, but unfiltered exposure will tire you out. Remove suit anyway?"
	else:
		warning = "This atmosphere is NOT safe to breathe. Removing your suit will start damaging your health. Remove suit anyway?"
	var dialog := ConfirmationDialog.new()
	dialog.title       = "Remove EVA Suit"
	dialog.dialog_text = warning
	dialog.confirmed.connect(func() -> void:
		suit.deactivate()
		_set_suit_visual(false)
		_refresh_eva_slot())
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	get_tree().current_scene.add_child(dialog)
	dialog.popup_centered()


func _on_o2_refill_pressed() -> void:
	if _player_ref == null:
		return
	var eva = _player_ref.get("player_composition")
	if eva == null:
		return
	var suit = eva.get("eva_suit")
	if suit == null:
		return
	suit.refill(EvaSuit.MAX_OXYGEN)
	if _o2_refill_btn != null:
		_o2_refill_btn.text = "O2 FULL"
		_o2_refill_btn.disabled = true


func _rebuild_shuttle_column() -> void:
	if _shuttle_rows_box == null:
		return
	for c in _shuttle_rows_box.get_children():
		c.queue_free()

	# Crew aren't draggable cargo — everything else in the hold (equipment,
	# mined resources, etc.) belongs here so this matches what the Shuttle
	# Cargo Manifest shows.
	var hold_items := Global.shuttle_inventory.filter(
		func(i): return i.get("category", "") != "PERSONNEL" and int(i.get("quantity", 0)) > 0
	)

	if hold_items.is_empty():
		_add_placeholder(_shuttle_rows_box, "Shuttle hold is empty.")
	else:
		for item in hold_items:
			_shuttle_rows_box.add_child(_make_draggable(item, "shuttle"))

	var used := _shuttle_total_weight()
	_shuttle_weight_lbl.text = "Weight: %d / %d" % [used, Global.SHUTTLE_MAX_CAPACITY]


func _rebuild_player_column() -> void:
	if _player_rows_box == null:
		return
	for c in _player_rows_box.get_children():
		c.queue_free()

	var items: Array = _inventory_ref.get_items() if _inventory_ref != null else []

	if items.is_empty():
		_add_placeholder(_player_rows_box, "Nothing carried.")
	else:
		for item in items:
			_player_rows_box.add_child(_make_draggable(item, "player"))

	var carried  := _inventory_ref.get_total_weight()    if _inventory_ref != null else 0.0
	var capacity := _inventory_ref.get_effective_capacity() if _inventory_ref != null else 0.0
	var members: Array = _player_ref.get("team_members") if _player_ref != null else []
	if not members.is_empty():
		var names := ", ".join(members.map(func(n: NPC) -> String: return n.npc_name))
		var bonus := _inventory_ref.bonus_capacity if _inventory_ref != null else 0.0
		_player_weight_lbl.text = "Weight: %.0f / %.0f  [TEAM: %s  +%.0fkg]" % [
			carried, capacity, names, bonus
		]
		_player_weight_lbl.add_theme_color_override("font_color", Color(0.20, 0.90, 0.90, 1.0))
	else:
		_player_weight_lbl.text = "Weight: %.0f / %.0f" % [carried, capacity]
		_player_weight_lbl.remove_theme_color_override("font_color")


func _add_placeholder(box: VBoxContainer, msg: String) -> void:
	var lbl := Label.new()
	lbl.text = msg
	lbl.add_theme_color_override("font_color", COLOR_DIM)
	lbl.add_theme_font_size_override("font_size", Global.fs(9))
	box.add_child(lbl)


func _make_draggable(item: Dictionary, source: String) -> Control:
	var db_entry: Variant = Global.get_item(item.get("id", ""))
	if db_entry == null:
		for e in Global.items_db:
			if e.get("name", "") == item.get("name", ""):
				db_entry = e
				break
	var tex: Texture2D = Global.get_item_texture(db_entry if db_entry != null else item)

	var equip_cb := Callable()
	if source == "player" and _player_ref != null:
		equip_cb = func(it: Dictionary) -> void:
			var hand: int = int(_player_ref.get("active_hand"))
			_player_ref.call("_equip_to_hand", hand, it)
	elif source == "shuttle":
		# Same as dragging the item onto the CARRIED column — one unit at a
		# time, respecting carry weight. Was previously drag-only, which made
		# items placed in the shuttle hold on the surface unreachable once
		# back aboard ship without a mouse drag across both columns.
		equip_cb = _transfer_to_player

	var slot := _DraggableItem.new()
	slot.init(item, source, tex, equip_cb)
	return slot


# ── Transfer logic ─────────────────────────────────────────────────────────────

func _transfer_to_player(item_data: Dictionary) -> void:
	var iname: String = item_data.get("name", "")
	for i in range(Global.shuttle_inventory.size()):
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
				_rebuild_inventory_rows()
			return


## Dragging an equipped item from a hand slot onto this panel unequips it —
## the item was never removed from inventory when equipped, so there's
## nothing to "transfer"; just clear the hand slot's reference to it.
func _on_hand_drop_to_inventory(data: Dictionary) -> void:
	var hand_idx: int = int(data.get("hand_idx", -1))
	if hand_idx < 0 or _player_ref == null:
		return
	_player_ref.call("_equip_to_hand", hand_idx, {})


func _transfer_to_shuttle(item_data: Dictionary) -> void:
	var iname: String = item_data.get("name", "")
	if _inventory_ref != null and _inventory_ref.remove_item(iname, 1):
		var found := false
		for sh_item in Global.shuttle_inventory:
			if sh_item.get("name") == iname:
				sh_item["quantity"] = int(sh_item.get("quantity", 0)) + 1
				found = true
				break
		if not found:
			var to_add := item_data.duplicate()
			to_add["quantity"] = 1
			Global.shuttle_inventory.append(to_add)
		_unequip_hand_if_orphaned(iname)
		_rebuild_inventory_rows()


## Equipping never removes the item from the carried inventory (see
## player.gd), so storing away the last unit of something that's currently
## equipped would otherwise leave the hand slot showing a stale icon until
## the player next tries to use it. Clear it right away instead.
func _unequip_hand_if_orphaned(iname: String) -> void:
	if _player_ref == null or _inventory_ref == null or _inventory_ref.has_item(iname):
		return
	if String(_player_ref.get("left_hand").get("name", "")) == iname:
		_player_ref.call("_equip_to_hand", 0, {})
	if String(_player_ref.get("right_hand").get("name", "")) == iname:
		_player_ref.call("_equip_to_hand", 1, {})


func _shuttle_total_weight() -> int:
	var total := 0
	for item in Global.shuttle_inventory:
		total += int(item.get("weight", 1)) * int(item.get("quantity", 1))
	return total


# ── Inner classes ──────────────────────────────────────────────────────────────

## Draggable item row.  Drag initiates automatically on mouse-button press + move.
## Double-click runs the on_equip callback with this item — equips to the
## active hand for "player"-sourced rows, transfers one unit into the
## player's inventory for "shuttle"-sourced rows (see _make_draggable()).
class _DraggableItem extends Control:
	var _item:     Dictionary  = {}
	var _source:   String      = ""
	var _tex:      Texture2D   = null
	var _on_equip: Callable    = Callable()

	func init(item: Dictionary, source: String, tex: Texture2D, equip_cb: Callable = Callable()) -> void:
		_item     = item
		_source   = source
		_tex      = tex
		_on_equip = equip_cb
		mouse_filter          = Control.MOUSE_FILTER_STOP
		custom_minimum_size   = Vector2(0, 34)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)

		# Icon — fixed 32×32 regardless of source texture size.
		var icon := TextureRect.new()
		icon.custom_minimum_size   = Vector2(32, 32)
		icon.expand_mode           = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode          = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		icon.size_flags_vertical   = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter          = Control.MOUSE_FILTER_IGNORE
		if tex != null:
			icon.texture = tex
		row.add_child(icon)

		# Name
		var name_lbl := Label.new()
		name_lbl.text = item.get("name", "?")
		name_lbl.add_theme_font_size_override("font_size", Global.fs(9))
		name_lbl.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.mouse_filter          = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_lbl)

		# Quantity
		var qty_lbl := Label.new()
		qty_lbl.text = "x%d" % item.get("quantity", 1)
		qty_lbl.add_theme_font_size_override("font_size", Global.fs(9))
		qty_lbl.add_theme_color_override("font_color", Color(0.20, 1.00, 0.40))
		qty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(qty_lbl)

		# Weight
		var w_lbl := Label.new()
		w_lbl.text = "%dkg" % (int(item.get("weight", 1)) * int(item.get("quantity", 1)))
		w_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		w_lbl.add_theme_color_override("font_color", Color(0.55, 0.65, 0.60))
		w_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(w_lbl)

		# Drag cursor hint
		var drag_lbl := Label.new()
		drag_lbl.text = "⠿"
		drag_lbl.add_theme_font_size_override("font_size", Global.fs(9))
		drag_lbl.add_theme_color_override("font_color", Color(0.30, 0.35, 0.40))
		drag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(drag_lbl)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton \
				and event.button_index == MOUSE_BUTTON_LEFT \
				and event.double_click \
				and event.pressed \
				and _on_equip.is_valid():
			_on_equip.call(_item)
			accept_event()

	func _get_drag_data(at_position: Vector2) -> Variant:
		# Build a tidy drag preview.
		var preview := PanelContainer.new()
		var sty := StyleBoxFlat.new()
		sty.bg_color = Color(0.08, 0.12, 0.16, 0.96)
		sty.border_color = Color(0.20, 0.90, 0.90, 0.60)
		sty.set_border_width_all(1)
		sty.set_corner_radius_all(3)
		preview.add_theme_stylebox_override("panel", sty)

		var inner := HBoxContainer.new()
		inner.add_theme_constant_override("separation", 5)
		preview.add_child(inner)

		if _tex != null:
			var picon := TextureRect.new()
			picon.texture          = _tex
			picon.custom_minimum_size = Vector2(14, 14)
			picon.stretch_mode     = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			inner.add_child(picon)

		var plbl := Label.new()
		plbl.text = " %s " % _item.get("name", "?")
		plbl.add_theme_font_size_override("font_size", Global.fs(9))
		plbl.add_theme_color_override("font_color", Color(0.20, 0.90, 0.90))
		inner.add_child(plbl)

		set_drag_preview(preview)
		return {"item": _item.duplicate(), "source": _source}


## Scrollable drop zone.  Only accepts drags from the opposite inventory side.
class _DropZone extends ScrollContainer:
	var accept_source: String   = ""
	var on_drop:       Callable = Callable()

	## Optional — when set, a drag originating from a hand slot ("source":
	## "hand") is routed here instead of on_drop, regardless of accept_source.
	## Used by the player's own inventory column to unequip on drop (there
	## was previously no valid drop target for a "hand"-sourced drag at all,
	## so dragging an equipped item back to the inventory silently did
	## nothing — see player.gd's _HandSlot for the matching double-click fix).
	var on_hand_drop: Callable = Callable()

	func _can_drop_data(_at_pos: Vector2, data: Variant) -> bool:
		if not data is Dictionary:
			return false
		if data.get("source", "") == "hand" and on_hand_drop.is_valid():
			return true
		# Crew aren't draggable cargo (mirrors the shuttle-hold listing
		# filter) — everything else (equipment, mined resources, etc.) is.
		return (data.get("source", "") == accept_source
			and data.get("item", {}).get("category", "") != "PERSONNEL")

	func _drop_data(_at_pos: Vector2, data: Variant) -> void:
		if data.get("source", "") == "hand" and on_hand_drop.is_valid():
			on_hand_drop.call(data)
			return
		if on_drop.is_valid():
			on_drop.call(data["item"])


# ── Tab switching ──────────────────────────────────────────────────────────────

func _set_tab(tab: Tab) -> void:
	_current_tab = tab
	_skills_view.visible    = (tab == Tab.SKILLS)
	_inventory_view.visible = (tab == Tab.INVENTORY)
	_tab_skills_btn.modulate = TINT_ACTIVE   if tab == Tab.SKILLS     else TINT_INACTIVE
	_tab_inv_btn.modulate    = TINT_ACTIVE   if tab == Tab.INVENTORY  else TINT_INACTIVE


# ── Helpers ────────────────────────────────────────────────────────────────────

func _make_tab_btn(label: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.flat = true
	btn.add_theme_font_size_override("font_size", Global.fs(10))
	btn.add_theme_color_override("font_color",        COLOR_LIGHT)
	btn.add_theme_color_override("font_hover_color",  COLOR_CYAN)
	btn.add_theme_color_override("font_focus_color",  COLOR_CYAN)
	return btn
