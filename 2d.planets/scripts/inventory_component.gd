class_name InventoryComponent
extends Node

## Generic item bag shared by Player and NPCs.
##
## Each item is a Dictionary: { name, category, quantity, weight, [unit], [description] }
## weight is per unit; total carried weight = sum(item.weight * item.quantity).
##
## add_item() stacks by name automatically.
## Serialise / deserialise mirrors VitalsComponent for save/load parity.

signal inventory_changed

@export var max_weight: float = 30.0

## Extra carry weight contributed by team members (see Player.add_to_team).
## Added on top of max_weight for all capacity checks.
var bonus_capacity: float = 0.0

## Effective carrying limit = own strength + any team bonus.
func get_effective_capacity() -> float:
	return max_weight + bonus_capacity

## Base carry weight + 5 kg per strength level.
## Formula: 15 + level × 5  →  Lv1: 20 kg, Lv5: 40 kg, Lv10: 65 kg, Lv20: 115 kg.
const BASE_CARRY_WEIGHT    := 15.0
const CARRY_PER_STRENGTH   := 5.0

static func carry_capacity_for_strength(strength_level: int) -> float:
	return BASE_CARRY_WEIGHT + float(clampi(strength_level, 1, SkillComponent.MAX_LEVEL)) * CARRY_PER_STRENGTH

var _items: Array[Dictionary] = []


# ── Public API ────────────────────────────────────────────────────────────────

## Add item to inventory.  Returns false if carrying weight would exceed max_weight.
## If an item with the same name already exists its quantity is incremented.
func add_item(item: Dictionary) -> bool:
	var w := float(item.get("weight", 1)) * float(item.get("quantity", 1))
	if get_total_weight() + w > get_effective_capacity():
		return false
	var qty := int(item.get("quantity", 1))
	for existing in _items:
		if existing.get("name") == item.get("name"):
			existing["quantity"] = int(existing.get("quantity", 1)) + qty
			inventory_changed.emit()
			if item.get("category", "") == "RESOURCES":
				Global.resources_harvested += qty
			return true
	_items.append(item.duplicate())
	inventory_changed.emit()
	if item.get("category", "") == "RESOURCES":
		Global.resources_harvested += qty
	return true


## Remove qty units of item_name.  Returns false if not found or insufficient qty.
func remove_item(item_name: String, qty: int = 1) -> bool:
	for i in range(_items.size()):
		if _items[i].get("name") == item_name:
			var have: int = int(_items[i].get("quantity", 1))
			if have < qty:
				return false
			if have == qty:
				_items.remove_at(i)
			else:
				_items[i]["quantity"] = have - qty
			inventory_changed.emit()
			return true
	return false


func has_item(item_name: String, qty: int = 1) -> bool:
	for item in _items:
		if item.get("name") == item_name and int(item.get("quantity", 1)) >= qty:
			return true
	return false


## Returns a copy of the full item list (safe to iterate while modifying).
func get_items() -> Array:
	return _items.duplicate()


func get_item(item_name: String) -> Dictionary:
	for item in _items:
		if item.get("name") == item_name:
			return item
	return {}


func get_total_weight() -> float:
	var total := 0.0
	for item in _items:
		total += float(item.get("weight", 1)) * float(item.get("quantity", 1))
	return total


func is_empty() -> bool:
	return _items.is_empty()


func clear() -> void:
	_items.clear()
	inventory_changed.emit()


# ── Serialisation ─────────────────────────────────────────────────────────────

func serialize() -> Array:
	var out: Array = []
	for item in _items:
		out.append(item.duplicate())
	return out


func deserialize(data: Array) -> void:
	_items.clear()
	for item in data:
		_items.append(item.duplicate())
	inventory_changed.emit()
