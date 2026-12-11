class_name SpecimenWorld
extends Node3D

var slots: Dictionary = {}
## Tubes and cups have independent lifetimes but share the specimen identifier.
var items: Dictionary = {}
var cups: Dictionary = {}
var rack: LabItem
var balance: LabItem
var _order_id: String = ""
var _placing := false
var _pending_snapshot: Dictionary = {}

func _ready() -> void:
	var game := _game()
	game.engine_changed.connect(sync)
	game.shift_reset.connect(reset)

func _game() -> Node:
	return get_tree().root.get_node("Game")

static func slot_key(kind: String, arg: String = "") -> String:
	return "%s:%s" % [kind, arg]

func register_slot(anchor: Slot) -> void:
	var key := slot_key(anchor.slot_kind, anchor.slot_arg)
	assert(not slots.has(key) or not is_instance_valid(slots[key]), "Duplicate slot: " + key)
	slots[key] = anchor

func get_slot(kind: String, arg: String = "") -> Slot:
	return slots.get(slot_key(kind, arg))

func finish_build() -> void:
	balance = LabItem.make_balance()
	add_child(balance)
	_bind_pick(balance)
	move_to(balance, "balance_home")

func _bind_pick(item: LabItem) -> void:
	item.set_meta("specimen_world", self)
	item.on_interact = func(_player):
		var owner = item.get_meta("specimen_world", null)
		if owner != null and owner.is_inside_tree() and is_instance_valid(item):
			owner.try_pick(item)

func _ctx(anchor: Slot) -> Dictionary:
	if anchor != null and anchor.ctx_fn.is_valid():
		return anchor.ctx_fn.call()
	return {}

func _failure(result: Dictionary) -> bool:
	var game := _game()
	if game.ui != null and game.ui.has_method("toast"):
		game.ui.toast(result["reason"], "error")
	if game.has_method("sfx"):
		game.sfx("error")
	return false

## Whether `item` could be placed in the empty `anchor` right now (no toast, no side effects).
func can_place_here(item: LabItem, anchor: Slot) -> bool:
	if anchor.item != null:
		return false
	var ctx := _ctx(anchor)
	ctx["occupied"] = false
	return PlacementRules.can_place(anchor.slot_kind, anchor.slot_arg, item.to_dict(), _game().engine.get_snapshot(), ctx)["ok"]

func try_place(item: LabItem, anchor: Slot) -> bool:
	var game := _game()
	var ctx := _ctx(anchor)
	ctx["occupied"] = anchor.item != null
	var result := PlacementRules.can_place(anchor.slot_kind, anchor.slot_arg, item.to_dict(), game.engine.get_snapshot(), ctx)
	if not result["ok"]:
		return _failure(result)
	# Engine hooks emit synchronously. Reconcile their latest snapshot only after
	# physical ownership has committed (or the hook has vetoed the placement).
	_placing = true
	if anchor.before_place.is_valid():
		result = anchor.before_place.call(item)
	if result["ok"]:
		_attach(item, anchor)
		if game.has_method("sfx"):
			game.sfx("glass")
		if anchor.on_placed.is_valid():
			anchor.on_placed.call(item)
	_placing = false
	if not _pending_snapshot.is_empty():
		var latest := _pending_snapshot
		_pending_snapshot = {}
		sync(latest)
	if not result["ok"]:
		return _failure(result)
	return true

func try_pick(item: LabItem) -> bool:
	var game := _game()
	if game.player.held != null:
		return false
	var result := PlacementRules.can_pick(item.to_dict(), game.engine.get_snapshot(), _ctx(item.slot))
	if not result["ok"]:
		return _failure(result)
	_vacate(item)
	item.reparent(game.player.hand_anchor, false)
	item.transform = Transform3D.IDENTITY
	item.collision_layer = 0
	if item.kind == "rack":
		_rack_collisions(false)
	game.player.held = item
	if game.has_method("sfx"):
		game.sfx("click")
	return true

func _vacate(item: LabItem) -> void:
	var old := item.slot
	item.slot = null
	if old != null and is_instance_valid(old) and old.item == item:
		old.item = null
		if old.on_removed.is_valid():
			old.on_removed.call(item)
	var player = _game().player
	if player != null and player.held == item:
		player.held = null

func _attach(item: LabItem, anchor: Slot) -> void:
	assert(anchor.item == null or anchor.item == item, "Cannot overwrite an occupied slot")
	_vacate(item)
	if item.get_parent() == null:
		anchor.add_child(item)
	else:
		item.reparent(anchor, false)
	item.transform = Transform3D.IDENTITY
	item.slot = anchor
	item.home_slot = anchor
	anchor.item = item
	item.collision_layer = 2
	if item.kind == "rack":
		_rack_collisions(anchor.slot_kind == "accession_rack")

func _rack_collisions(at_accession: bool) -> void:
	rack.set_tubes_targetable(at_accession)
	for child in rack.find_children("*", "StaticBody3D", true, false):
		if child is Interactable:
			child.collision_layer = 2 if at_accession else 0

func return_held() -> void:
	var item: LabItem = _game().player.held
	if item == null:
		return
	assert(is_instance_valid(item.home_slot), "A held item must retain its home slot")
	assert(item.home_slot.item == null, "A held item's home must stay vacant")
	if item.home_slot.item != null:
		push_error("Cannot return held item: its home slot was occupied")
		return
	_attach(item, item.home_slot)

func move_to(item: LabItem, key: String) -> void:
	var normalized := key if key.contains(":") else key + ":"
	var anchor: Slot = slots.get(normalized)
	assert(anchor != null, "Unknown slot: " + key)
	if anchor.item != null and anchor.item != item:
		push_error("Cannot overwrite occupied slot: " + key)
		return
	_attach(item, anchor)

func spawn_rack(order_view: Dictionary) -> LabItem:
	_clear_order()
	_order_id = order_view["id"]
	rack = LabItem.make_rack(order_view)
	add_child(rack)
	_bind_pick(rack)
	for child in rack.get_children():
		if child is LabItem:
			items[child.specimen_id] = child
			_bind_pick(child)
	move_to(rack, "receiving")
	return rack

func place_rack_at_accession(_rack: LabItem = null) -> void:
	if rack == null:
		return
	var children := rack.get_children()
	var accession := get_slot("accession_rack")
	for child in children:
		if not child is LabItem:
			continue
		var anchor := Slot.new()
		anchor.slot_kind = "rack_slot"
		anchor.slot_arg = child.specimen_id
		anchor.label = child.label
		anchor.position = child.position
		anchor.ctx_fn = accession.ctx_fn
		rack.add_child(anchor)
		register_slot(anchor)
		_attach(child, anchor)

func spawn_cup(specimen_id: String, test: String, fluid: String) -> LabItem:
	assert(not cups.has(specimen_id), "A specimen already has a sample cup")
	var cup := LabItem.make_cup(specimen_id, test, fluid, _order_id)
	cups[specimen_id] = cup
	add_child(cup)
	_bind_pick(cup)
	move_to(cup, "aliquot_cup")
	return cup

func consume(item: LabItem) -> void:
	_vacate(item)
	if item.kind == "cup":
		cups.erase(item.specimen_id)
	elif item.kind == "tube":
		items.erase(item.specimen_id)
	item.queue_free()

func sync(snapshot: Dictionary) -> void:
	if _placing:
		_pending_snapshot = snapshot
		return
	var order = snapshot.get("activeOrder")
	if not _order_id.is_empty() and (order == null or order["id"] != _order_id):
		_clear_order()
		_reset_stations()
		return
	if order == null:
		return
	for specimen in order["specimens"]:
		var item: LabItem = items.get(specimen["id"])
		if item == null:
			continue
		if specimen.get("rejected", false) and (item.slot == null or item.slot.slot_kind != "reject_tray"):
			for anchor in slots.values():
				if anchor.slot_kind == "reject_tray" and anchor.item == null:
					_attach(item, anchor)
					var game := _game()
					if game.ui != null and game.ui.has_method("toast"):
						game.ui.toast("%s moved to the reject tray." % item.label, "warn")
					break

func _clear_order() -> void:
	var owned: Array = items.values() + cups.values()
	if is_instance_valid(rack):
		owned.append(rack)
	for item in owned:
		if is_instance_valid(item):
			_vacate(item)
			item.queue_free()
	for key in slots.keys():
		if key.begins_with("rack_slot:"):
			slots.erase(key)
	items.clear()
	cups.clear()
	rack = null
	_order_id = ""

func _reset_stations() -> void:
	for station in _game().world.stations.values():
		station.reset_order()

func reset() -> void:
	_placing = false
	_pending_snapshot = {}
	_clear_order()
	if is_instance_valid(balance) and get_slot("balance_home") != null:
		move_to(balance, "balance_home")
	_reset_stations()
