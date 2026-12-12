class_name ReceivingStation
extends StationBase
## RECEIVING: rack slot + terminal (port of UIRoot.openReceiving).
## Public integration surface: receive_samples().

var _epoch := 0
var _handle = null


func build_station() -> void:
	add_slot("receiving", "", Vector3(-0.45, 0.9, 0.05), "receiving")
	add_interactable("receiving terminal", Vector3(0.45, 1.05, -0.2), Vector3(0.35, 0.3, 0.15), _on_terminal)
	_connect_game()


func _on_terminal(_player: Player) -> void:
	var game := _game()
	var snap: Dictionary = game.engine.get_snapshot()
	if snap["status"] == "qc":
		game.ui.toast("Run morning QC first. Patient testing is locked until all three analyzers pass.", "warn")
		return
	var order = snap["activeOrder"]
	if order != null:
		game.ui.toast("%s's order is already on the bench." % order["patient"]["name"], "info")
		return
	if snap["status"] == "complete":
		game.ui.toast("Every sample for this shift has been received.")
		return
	_focus_then(func() -> void: _open_panel())


func _open_panel() -> void:
	var game := _game()
	var body := ReceivingPanel.new(_next_order_label())
	var epoch := _epoch
	var engine = game.engine
	var close := UiBits.button("Close", func() -> void: game.ui.close_panel(_handle))
	_handle = game.ui.open_panel("Receiving", body, [
		UiBits.button("Receive samples", func() -> void:
			if epoch != _epoch or game.engine != engine:
				return
			receive_samples(), "BtnPrimary"),
		close,
	], {"full": true, "pc": pc})


## Called by the panel's "Receive samples" button (and the integration driver).
## Guards: only receives when no order is active and the shift allows it.
func receive_samples() -> void:
	var game := _game()
	var snap: Dictionary = game.engine.get_snapshot()
	if snap["status"] == "qc":
		game.ui.toast("Run morning QC first. Patient testing is locked until all three analyzers pass.", "warn")
		return
	var order = snap["activeOrder"]
	if order != null:
		game.ui.toast("%s's order is already on the bench." % order["patient"]["name"], "info")
		return
	if snap["status"] == "complete":
		game.ui.toast("Every sample for this shift has been received.")
		return
	game.engine.receive_next_order()
	var received = game.engine.get_snapshot()["activeOrder"]
	if received != null:
		game.world.specimens.spawn_rack(received)
	if _handle != null:
		game.ui.close_panel(_handle)
		_handle = null
	game.ui.toast("Samples received. Carry the rack to accession.", "success")


func _next_order_label() -> String:
	var game := _game()
	var snap: Dictionary = game.engine.get_snapshot()
	var orders: Array = game.engine.get_def().get("orders", [])
	var index: int = snap["orderIndex"]
	if index < 0 or index >= orders.size():
		return ""
	var order: Dictionary = orders[index]
	var labels: Array = []
	for test in order["tests"]:
		labels.append(Copy.TEST_LABEL.get(test, test))
	return "%s · %s" % [order["patient"]["name"], " + ".join(labels)]


func _focus_then(on_arrived: Callable) -> void:
	var game := _game()
	if game == null or game.player == null:
		on_arrived.call()
		return
	var epoch := _epoch
	var index: int = game.engine.get_snapshot()["orderIndex"]
	game.player.focus_on(focus_transform(), func() -> void:
		if epoch != _epoch or game.engine.get_snapshot()["orderIndex"] != index:
			return
		on_arrived.call())


func reset_order() -> void:
	_epoch += 1
	_handle = null


func _connect_game() -> void:
	var game := _game()
	if game != null and not game.shift_reset.is_connected(_on_shift_reset):
		game.shift_reset.connect(_on_shift_reset)


func _on_shift_reset() -> void:
	_epoch += 1
	reset_order()


func _game() -> Node:
	return get_tree().root.get_node_or_null("Game")