class_name SculptingPanel
extends Control

signal close_requested

## Each recipe: name, ingredients [{id, qty}], result item id, min sculpting level, xp awarded.
const RECIPES: Array = [
	{
		"name":        "Mini Statue",
		"ingredients": [{"id": "mineral_sample", "qty": 1}],
		"result":      "mini_statue",
		"min_level":   1,
		"xp":          20.0,
		"desc":        "A palm-sized figure chiselled from surface rock.",
	},
	{
		"name":        "Rock Figure",
		"ingredients": [{"id": "mineral_sample", "qty": 2}],
		"result":      "rock_figure",
		"min_level":   3,
		"xp":          50.0,
		"desc":        "A recognisable shape — a body, perhaps — after an hour of steady work.",
	},
	{
		"name":        "Crystal Figurine",
		"ingredients": [{"id": "crystal_fragment", "qty": 1}],
		"result":      "crystal_figurine",
		"min_level":   5,
		"xp":          100.0,
		"desc":        "The lattice bends light in ways the tools cannot fully explain.",
	},
	{
		"name":        "Planet Idol",
		"ingredients": [{"id": "mineral_sample", "qty": 2}, {"id": "crystal_fragment", "qty": 1}],
		"result":      "planet_idol",
		"min_level":   10,
		"xp":          220.0,
		"desc":        "A tribute to this world. The form came unbidden — between a face and a map.",
	},
	{
		"name":        "Stone Sentinel",
		"ingredients": [{"id": "mineral_sample", "qty": 4}, {"id": "crystal_fragment", "qty": 2}],
		"result":      "stone_sentinel",
		"min_level":   20,
		"xp":          550.0,
		"desc":        "Massive and precise. You do not know where the design came from.",
	},
]

const COLOR_AMBER  := Color(0.85, 0.65, 0.35, 1.0)
const COLOR_LIGHT  := Color(0.88, 0.92, 0.95, 1.0)
const COLOR_DIM    := Color(0.40, 0.44, 0.48, 1.0)
const COLOR_LOCKED := Color(0.32, 0.34, 0.36, 1.0)
const COLOR_OK     := Color(0.30, 0.90, 0.45, 1.0)
const COLOR_MISS   := Color(0.85, 0.30, 0.25, 1.0)

var _skills_ref:    SkillComponent     = null
var _inventory_ref: InventoryComponent = null
var _content_box:   VBoxContainer      = null
var _skill_lbl:     Label              = null


func setup(skills: SkillComponent, inventory: InventoryComponent) -> void:
	_skills_ref    = skills
	_inventory_ref = inventory


func _ready() -> void:
	_build_ui()


func populate() -> void:
	_rebuild_recipes()
	if _skill_lbl == null or _skills_ref == null:
		return
	var lv:  int   = _skills_ref.get_level(SkillComponent.SCULPTING)
	var xp:  float = _skills_ref.get_xp(SkillComponent.SCULPTING)
	var cap: float = SkillComponent.xp_for_next_level(lv)
	_skill_lbl.text = "Sculpting  Lv %d  ·  %.0f / %.0f XP" % [lv, xp, cap]


# ── UI construction ────────────────────────────────────────────────────────────

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color        = Color(0.0, 0.0, 0.0, 0.62)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 440)
	center.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)

	# Title
	var title := Label.new()
	title.text                 = "FIELD SCULPTING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", Global.fs(13))
	title.add_theme_color_override("font_color", COLOR_AMBER)
	outer.add_child(title)

	# Skill progress line
	_skill_lbl = Label.new()
	_skill_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_lbl.add_theme_font_size_override("font_size", Global.fs(8))
	_skill_lbl.add_theme_color_override("font_color", COLOR_DIM)
	outer.add_child(_skill_lbl)

	outer.add_child(HSeparator.new())

	# Scrollable recipe list
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size          = Vector2(0, 290)
	scroll.size_flags_vertical          = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode       = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 4)
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content_box)

	outer.add_child(HSeparator.new())

	# Materials hint
	var hint := Label.new()
	hint.text                 = "Collect Mineral Samples with the Sample Container  ·  Crystal Fragments are rare finds"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", Global.fs(7))
	hint.add_theme_color_override("font_color", COLOR_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(hint)

	var close_btn := Button.new()
	close_btn.text                  = "CLOSE"
	close_btn.custom_minimum_size   = Vector2(100, 30)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	outer.add_child(close_btn)


# ── Recipe list ────────────────────────────────────────────────────────────────

func _rebuild_recipes() -> void:
	for child in _content_box.get_children():
		child.queue_free()

	if _skills_ref == null or _inventory_ref == null:
		return

	var sculpt_lv: int = _skills_ref.get_level(SkillComponent.SCULPTING)
	for recipe: Dictionary in RECIPES:
		_content_box.add_child(_make_recipe_row(recipe, sculpt_lv))


func _make_recipe_row(recipe: Dictionary, sculpt_lv: int) -> Control:
	var min_lv:    int  = int(recipe.get("min_level", 1))
	var unlocked:  bool = sculpt_lv >= min_lv
	var can_craft: bool = unlocked and _has_ingredients(recipe)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	# ── Name row ──────────────────────────────────────────────────────────────
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	box.add_child(top)

	var name_lbl := Label.new()
	name_lbl.text                  = recipe.get("name", "?")
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", Global.fs(10))
	name_lbl.add_theme_color_override("font_color", COLOR_LIGHT if unlocked else COLOR_LOCKED)
	top.add_child(name_lbl)

	if min_lv > 1:
		var req_lbl := Label.new()
		req_lbl.text = "Lv %d" % min_lv
		req_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		req_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		req_lbl.add_theme_color_override("font_color",
			COLOR_AMBER if unlocked else COLOR_LOCKED)
		top.add_child(req_lbl)

	var craft_btn := Button.new()
	craft_btn.text                = "CRAFT"
	craft_btn.custom_minimum_size = Vector2(68, 22)
	craft_btn.disabled            = not can_craft
	craft_btn.add_theme_font_size_override("font_size", Global.fs(8))
	craft_btn.pressed.connect(_on_craft_pressed.bind(recipe))
	top.add_child(craft_btn)

	# ── Ingredients row ───────────────────────────────────────────────────────
	var ing_row := HBoxContainer.new()
	ing_row.add_theme_constant_override("separation", 10)
	box.add_child(ing_row)

	var prefix := Label.new()
	prefix.text = "  Needs:"
	prefix.add_theme_font_size_override("font_size", Global.fs(8))
	prefix.add_theme_color_override("font_color", COLOR_DIM)
	ing_row.add_child(prefix)

	for ing: Dictionary in recipe.get("ingredients", []):
		var ing_name: String = _id_to_name(ing.get("id", ""))
		var ing_qty:  int    = int(ing.get("qty", 1))
		var have:     bool   = _inventory_ref.has_item(ing_name, ing_qty)

		var ing_lbl := Label.new()
		ing_lbl.text = "%s x%d" % [ing_name, ing_qty]
		ing_lbl.add_theme_font_size_override("font_size", Global.fs(8))
		ing_lbl.add_theme_color_override("font_color", COLOR_OK if have else COLOR_MISS)
		ing_row.add_child(ing_lbl)

	# ── Description (unlocked recipes only) ──────────────────────────────────
	var desc: String = recipe.get("desc", "")
	if not desc.is_empty() and unlocked:
		var desc_lbl := Label.new()
		desc_lbl.text          = "  " + desc
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", Global.fs(7))
		desc_lbl.add_theme_color_override("font_color", COLOR_DIM)
		box.add_child(desc_lbl)

	box.add_child(HSeparator.new())
	return box


# ── Crafting logic ─────────────────────────────────────────────────────────────

func _on_craft_pressed(recipe: Dictionary) -> void:
	if not _has_ingredients(recipe):
		return
	# Remove ingredients first; result items are lighter so capacity is freed.
	for ing: Dictionary in recipe.get("ingredients", []):
		_inventory_ref.remove_item(_id_to_name(ing.get("id", "")), int(ing.get("qty", 1)))
	# Add result
	var result_id: String  = recipe.get("result", "")
	var db_entry:  Variant = Global.get_item(result_id)
	if db_entry != null:
		var item: Dictionary = db_entry.duplicate()
		item["quantity"] = 1
		_inventory_ref.add_item(item)
	# Award sculpting XP
	if _skills_ref != null:
		_skills_ref.add_xp(SkillComponent.SCULPTING, float(recipe.get("xp", 20.0)))
	populate()


func _has_ingredients(recipe: Dictionary) -> bool:
	for ing: Dictionary in recipe.get("ingredients", []):
		if not _inventory_ref.has_item(_id_to_name(ing.get("id", "")), int(ing.get("qty", 1))):
			return false
	return true


func _id_to_name(item_id: String) -> String:
	var db_entry: Variant = Global.get_item(item_id)
	if db_entry != null:
		return db_entry.get("name", item_id)
	return item_id
