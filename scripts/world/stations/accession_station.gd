class_name AccessionStation
extends StationBase
## ACCESSION: rack slot, scanner with verify decisions, reject trays, order of draw
## (port of AccessionScene). Public integration surface: guide(), decide(),
## open_order_panel(), select_draw_tube(), undo_draw(), confirm_draw().

class ScannerSlot extends Slot:
	var guide_fn: Callable

	func interact(player: Node) -> void:
		if player.held == null and item == null and guide_fn.is_valid():
			guide_fn.call(player)
		else:
			super.interact(player)


var _epoch := 0
var decisions: Array = []
var draw_order: Array = []
var started := false
var _decided_ids: Array = []
var _rack_slot: Slot
var _scanner: ScannerSlot
var _reject_slots: Array[Slot] = []
var _strip: MeshInstance3D
var _pending_tube: LabItem
var _decided_flag := false
var _accession_handle = null
var _order_handle = null
var _order_panel: OrderOfDrawPanel


func build_station() -> void:
	_rack_slot = add_slot("accession_rack", "", Vector3(-0.5, 0.9, 0.05), "accession rack")
	_rack_slot.ctx_fn = _ctx
	_rack_slot.on_placed = func(_rack: LabItem) -> void:
		_game().world.specimens.place_rack_at_accession()
	add_box(Vector3(0.25, 0.3, 0.2), Vector3(0.05, 1.05, -0.12), Color("0e1a2b"))
	_strip = add_box(Vector3(0.18, 0.02, 0.01), Vector3(0.05, 1.0, -0.015), Color("2ec4b6"))
	_strip.material_override = _emissive(Color("2ec4b6"))
	_scanner = ScannerSlot.new()
	_scanner.slot_kind = "scanner"
	_scanner.slot_arg = ""
	_scanner.label = "scanner"
	_scanner.position = Vector3(0.05, 0.9, 0.12)
	_scanner.ctx_fn = _ctx
	_scanner.guide_fn = guide
	_scanner.on_placed = _on_scan_placed
	add_child(_scanner)
	_register(_scanner)
	add_box(Vector3(0.36, 0.04, 0.12), Vector3(0.55, 0.92, 0.12), Color("b01b32"))
	for i in 3:
		_reject_slots.append(add_slot("reject_tray", str(i), Vector3(0.43 + i * 0.12, 0.94, 0.12), "reject tray %d" % (i + 1)))
	_connect_game()


func _ctx() -> Dictionary:
	return {"decided": _decided_ids.duplicate(), "accessionStarted": started, "rackAtAccession": true}


## Called with empty hands on the scanner (and by the integration driver).
func guide(_player: Node = null) -> void:
	var game := _game()
	var order = game.engine.get_snapshot()["activeOrder"]
	if order == null:
		game.ui.toast("Receive a sample at the receiving window first.", "info")
		return
	if _rack_slot.item == null:
		game.ui.toast("Place the specimen rack on the accession bench first.", "info")
		return
	var collected_exists := false
	for specimen in order["specimens"]:
		if specimen["status"] == "collected":
			collected_exists = true
			break
	if not collected_exists:
		game.ui.toast("This rack is already accessioned.", "info")
		return
	if _all_decided():
		_focus_then(func() -> void: open_order_panel())
		return
	game.ui.toast("Pick up a tube from the rack and place it on the scanner.", "info")


func _on_scan_placed(tube: LabItem) -> void:
	var game := _game()
	game.sfx("scan")
	started = true
	_sweep_strip()
	_pending_tube = tube
	_decided_flag = false
	_focus_then(func() -> void: _open_accession_panel(tube))


func _sweep_strip() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_strip, "position:y", 1.18, 0.3)
	tween.tween_property(_strip, "position:y", 1.0, 0.3)


func _open_accession_panel(tube: LabItem) -> void:
	var game := _game()
	var order = game.engine.get_snapshot()["activeOrder"]
	if order == null:
		return
	var spec := PlacementRules.spec(game.engine.get_snapshot(), tube.specimen_id)
	if spec.is_empty():
		return
	var body := AccessionPanel.new(order, spec)
	body.decided.connect(_on_panel_decided.bind(tube))
	_accession_handle = game.ui.open_panel("Accession", body, [
		UiBits.button("Exit", func() -> void: game.ui.close_panel(_accession_handle)),
	], {"full": true, "pc": pc, "on_close": func() -> void: _panel_closed(tube)})


## Decides the currently scanned tube (panel Accept/Reject reason buttons).
func decide(accepted: bool, reason: String = "") -> void:
	var tube: LabItem = _pending_tube
	if tube == null:
		return
	var game := _game()
	var decision := {"specimenId": tube.specimen_id, "accepted": accepted}
	if not accepted and reason != "":
		decision["reason"] = reason
	decisions.append(decision)
	_decided_ids.append(tube.specimen_id)
	_decided_flag = true
	game.sfx("confirm" if accepted else "error", 0.5)
	if accepted:
		game.world.specimens.move_to(tube, "rack_slot:" + tube.specimen_id)
	else:
		var tray := _next_free_reject()
		if tray != null:
			game.world.specimens.move_to(tube, "reject_tray:" + tray.slot_arg)
	var advance_draw := _all_decided() and _distinct_tubes().size() >= 2
	if advance_draw:
		open_order_panel()
	if _accession_handle != null:
		game.ui.close_panel(_accession_handle)
	if _all_decided() and not advance_draw:
		game.engine.accession({"decisions": decisions})


func _on_panel_decided(accepted: bool, reason: String, tube: LabItem) -> void:
	decide(accepted, reason)


func _panel_closed(tube: LabItem) -> void:
	var decided_this := _decided_flag and _pending_tube == tube
	_pending_tube = null
	_decided_flag = false
	_accession_handle = null
	if decided_this:
		return
	var game := _game()
	if _scanner.item == tube:
		var anchor: Slot = game.world.specimens.get_slot("rack_slot", tube.specimen_id)
		if anchor != null and anchor.item == null:
			game.world.specimens.move_to(tube, "rack_slot:" + tube.specimen_id)
	game.ui.toast("Left the station. The objective is unchanged.", "info")


## Opens the order-of-draw panel (auto-called after the last decision).
func open_order_panel() -> void:
	var game := _game()
	var order = game.engine.get_snapshot()["activeOrder"]
	if order == null or _order_panel != null:
		return
	_order_panel = OrderOfDrawPanel.new(order, draw_order)
	_order_panel.submitted.connect(_on_order_submitted)
	_order_handle = game.ui.open_panel("Order of draw", _order_panel, [
		UiBits.button("Close", func() -> void: game.ui.close_panel(_order_handle)),
	], {"full": true, "pc": pc, "on_close": func() -> void: _order_panel_closed()})


func _order_panel_closed() -> void:
	_order_panel = null
	_order_handle = null


## Appends a tube to the draw order (panel tube taps and the integration driver).
func select_draw_tube(tube: String) -> void:
	if _order_panel != null:
		_order_panel.select(tube)


func undo_draw() -> void:
	if _order_panel != null:
		_order_panel.undo()


## Confirms the draw order (banner rules incl. the 1.7 s wrong-order delay),
## then submits engine.accession and closes the panel.
func confirm_draw() -> void:
	if _order_panel == null:
		return
	await _order_panel.confirm()


func _on_order_submitted(selected: Array) -> void:
	var game := _game()
	draw_order = selected.duplicate()
	var payload := {"decisions": decisions}
	if draw_order.size() >= 2:
		payload["orderOfDraw"] = draw_order
	game.engine.accession(payload)
	if _order_handle != null:
		game.ui.close_panel(_order_handle)


func _all_decided() -> bool:
	var game := _game()
	var order = game.engine.get_snapshot()["activeOrder"]
	if order == null:
		return false
	return _decided_ids.size() == order["specimens"].size()


func _distinct_tubes() -> Array:
	var game := _game()
	var order = game.engine.get_snapshot()["activeOrder"]
	var seen: Array = []
	if order == null:
		return seen
	for specimen in order["specimens"]:
		if not seen.has(specimen["tube"]):
			seen.append(specimen["tube"])
	return seen


func _next_free_reject() -> Slot:
	for tray in _reject_slots:
		if tray.item == null:
			return tray
	return null


func _register(anchor: Slot) -> void:
	get_tree().root.get_node("Game").world.specimens.register_slot(anchor)


static func _emissive(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	return mat


func _focus_then(on_arrived: Callable) -> void:
	var game := _game()
	if game == null or game.player == null:
		on_arrived.call()
		return
	var epoch := _epoch
	var order_id := _active_order_id()
	game.player.focus_on(focus_transform(), func() -> void:
		if epoch != _epoch or _active_order_id() != order_id:
			return
		on_arrived.call())


func _active_order_id() -> String:
	var game := _game()
	if game == null or game.engine == null:
		return ""
	var order = game.engine.get_snapshot().get("activeOrder")
	return order["id"] if order != null else ""


func reset_order() -> void:
	_epoch += 1
	decisions = []
	draw_order = []
	started = false
	_decided_ids = []
	_pending_tube = null
	_decided_flag = false


func _connect_game() -> void:
	var game := _game()
	if game != null and not game.shift_reset.is_connected(_on_shift_reset):
		game.shift_reset.connect(_on_shift_reset)


func _on_shift_reset() -> void:
	_epoch += 1
	reset_order()


func _game() -> Node:
	return get_tree().root.get_node_or_null("Game")