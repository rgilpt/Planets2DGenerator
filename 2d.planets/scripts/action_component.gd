class_name ActionComponent
extends Node

## Shared action dispatcher for Player and NPCs.
##
## Responsibilities:
##   1. Track which scene context the owner is currently in (surface / shuttle /
##      spacecraft) as an enum state variable.
##   2. Gate item use: check the item's "context" array in items.json against the
##      current context before dispatching.
##   3. Dispatch to a registered per-item Callable, or emit item_used for any
##      listener that hasn't pre-registered a handler.
##
## Usage (scene _ready):
##   player_node.actions.set_context(ActionComponent.Context.SURFACE)
##   player_node.actions.register_handler("med_kit", _on_use_med_kit)
##
## Usage (player / NPC):
##   var ok := actions.use_item(item_dict)   # returns false if context blocked


# ── Context enum ──────────────────────────────────────────────────────────────

enum Context { NONE, SURFACE, SHUTTLE, SPACECRAFT }

## String values used in items.json "context" arrays — must stay in sync.
const CONTEXT_NAMES: Dictionary = {
	Context.SURFACE:    "surface",
	Context.SHUTTLE:    "shuttle",
	Context.SPACECRAFT: "spacecraft",
}


# ── Signals ───────────────────────────────────────────────────────────────────

## Fired after a handler (or fallback) is called for a successfully used item.
signal item_used(item: Dictionary, context: int)

## Fired when use_item() is called but the item is not allowed in this context.
signal item_blocked(item: Dictionary, context: int)


# ── State ─────────────────────────────────────────────────────────────────────

## Current scene context.  Set by the active scene in _ready().
var context: Context = Context.NONE

## Registered per-item handlers.  Key: item id string.  Value: Callable(item).
var _handlers: Dictionary = {}


# ── Public API ────────────────────────────────────────────────────────────────

func set_context(ctx: Context) -> void:
	context = ctx


## Register a handler for a specific item id.
## The Callable receives one argument: the item Dictionary.
func register_handler(item_id: String, cb: Callable) -> void:
	_handlers[item_id] = cb


## Remove all registered handlers (call when leaving a scene).
func clear_handlers() -> void:
	_handlers.clear()


## Returns the items.json database entry for an inventory item dict.
## Falls back to name-based lookup when the inventory dict lacks an "id" field.
func _resolve_db_entry(item: Dictionary) -> Variant:
	var entry: Variant = Global.get_item(item.get("id", ""))
	if entry != null:
		return entry
	var name_str: String = item.get("name", "")
	if name_str.is_empty():
		return null
	for e in Global.items_db:
		if e.get("name", "") == name_str:
			return e
	return null


## Returns true when the item's declared context includes the current context.
## Items with no "context" field are usable everywhere.
func can_use(item: Dictionary) -> bool:
	if context == Context.NONE:
		return false
	var db_entry: Variant = _resolve_db_entry(item)
	if db_entry == null:
		return true
	var allowed: Array = db_entry.get("context", [])
	if allowed.is_empty():
		return true
	var ctx_name: String = CONTEXT_NAMES.get(context, "")
	return ctx_name in allowed


## Attempt to use an item.
## Returns true on success (handler called or item_used emitted).
## Returns false and emits item_blocked when context doesn't permit it.
func use_item(item: Dictionary) -> bool:
	if not can_use(item):
		item_blocked.emit(item, context)
		return false

	var item_id: String = item.get("id", "")
	# Inventory dicts often lack "id" — resolve it from the database by name.
	if item_id.is_empty() or not _handlers.has(item_id):
		var db_entry: Variant = _resolve_db_entry(item)
		if db_entry != null:
			item_id = db_entry.get("id", item_id)

	if _handlers.has(item_id):
		_handlers[item_id].call(item)
	else:
		item_used.emit(item, context)

	return true
