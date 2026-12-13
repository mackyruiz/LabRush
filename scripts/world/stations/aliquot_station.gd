class_name AliquotStation
extends StationBase

var holder: Slot
var cup_slot: Slot
var rig: PipetteRig
var panel: PipetteHud
var _handle
var _epoch := 0
var _engine
var _order_id := ""
var _source: LabItem
var _session_epoch := 0

func build_station() -> void:
	holder = add_slot("aliquot_holder", "", Vector3(-0.4, 0.925, 0.05), "spun tube holder")
	cup_slot = add_slot("aliquot_cup", "", Vector3(0.4, 0.9, 0.05), "sample cup")
	add_box(Vector3(0.14, 0.025, 0.14), Vector3(-0.4, 0.9125, 0.05), Color("132238"))
	rig = PipetteRig.new()
	add_child(rig)
	rig.dispensed.connect(_on_dispensed)
	rig.ejected.connect(_on_ejected)
	add_interactable("pipette", Vector3(0, 0.9, -0.26), Vector3(0.16, 0.42, 0.14), func(_player): open_pipette())
	Game.shift_reset.connect(_on_shift_reset)

func _fluid(test: String) -> String:
	return "plasma" if test == "PT_INR" else "serum"

func _needed_fluid(snapshot: Dictionary) -> String:
	var order = snapshot.get("activeOrder")
	if order != null:
		for specimen in order["specimens"]:
			if TestDefs.TESTS[specimen["test"]]["aliquot"] and not specimen["aliquoted"] and specimen["accessioned"] and not specimen["rejected"]:
				return _fluid(specimen["test"])
	return ""

func open_pipette() -> void:
	if is_instance_valid(panel):
		return
	var engine = Game.engine
	var snapshot: Dictionary = engine.get_snapshot()
	var source: LabItem = holder.item
	if source == null:
		if snapshot["objective"]["kind"] == "aliquot":
			Game.ui.toast("Place a spun %s tube in the holder first." % _needed_fluid(snapshot), "warn")
		else:
			Game.ui.toast("Nothing needs an aliquot right now.", "info")
		return
	if cup_slot.item != null:
		Game.ui.toast("Take the sample cup to the analyzer first.", "warn")
		return
	var specimen := PlacementRules.spec(snapshot, source.specimen_id)
	if specimen.is_empty() or not TestDefs.TESTS[source.test]["aliquot"] or specimen["aliquoted"] or specimen["rejected"]:
		Game.ui.toast("Nothing needs an aliquot right now.", "info")
		return
	if not specimen["centrifuged"]:
		Game.ui.toast("Place a spun %s tube in the holder first." % _fluid(source.test), "warn")
		return
	var epoch := _epoch
	var order_id: String = snapshot["activeOrder"]["id"]
	var xform := Transform3D(Basis.IDENTITY, to_global(Vector3(0, 1.5, 0.7))).looking_at(to_global(Vector3(0, 0.66, -0.05)), Vector3.UP)
	Game.player.focus_on(xform, func() -> void:
		if not _valid_session(epoch, engine, order_id, source):
			return
		_engine = engine
		_order_id = order_id
		_source = source
		_session_epoch = epoch
		rig.begin_session(source, _fluid(source.test))
		panel = PipetteHud.new(rig)
		_handle = Game.ui.open_panel("Aliquot", panel, [UiBits.button("Exit", _close_panel)],
			{"dock_bottom": true, "dock_height": 380, "see_through": true, "on_close": _on_panel_closed})
	)

func _valid_session(epoch: int, engine, order_id: String, source: LabItem) -> bool:
	if epoch != _epoch or engine != Game.engine or not is_instance_valid(source) or source.is_queued_for_deletion():
		return false
	var order = engine.get_snapshot().get("activeOrder")
	return order != null and order["id"] == order_id and holder.item == source

func _on_dispensed(result: Dictionary) -> void:
	if not _valid_session(_session_epoch, _engine, _order_id, _source):
		return
	_engine.aliquot(_source.test, result)
	var volume: int = result["volumeUl"]
	if PlacementRules.spec(_engine.get_snapshot(), _source.specimen_id).get("aliquoted", false):
		rig.mark_done()
		Game.world.specimens.spawn_cup(_source.specimen_id, _source.test, _fluid(_source.test))
		var tube := _source
		rig.release_source()
		_source = null
		Game.world.specimens.consume(tube)
		Game.sfx("glass2")
		if absi(volume - PipetteSim.TARGET_UL) <= 25:
			Game.ui.banner("Perfect · %d µL. Eject the tip into the tip waste." % volume, "perfect")
		else:
			Game.ui.banner("Good · %d µL, small accuracy hit. Eject the tip into the tip waste." % volume, "good")
	else:
		Game.sfx("error")
		if result["contaminated"]:
			Game.ui.banner("Contaminated aliquot: the cup is discarded. Eject the tip and start over.", "oops")
		else:
			Game.ui.banner("Oops · %d µL. The cup is rejected: eject the tip and try again." % volume, "oops")

func _on_ejected() -> void:
	if rig.done:
		_close_panel()

func _close_panel() -> void:
	if _handle != null:
		Game.ui.close_panel(_handle)

func _on_panel_closed() -> void:
	_epoch += 1
	var was_done := rig.done
	rig.end_session()
	panel = null
	_handle = null
	_source = null
	if was_done:
		Game.ui.toast("Aliquot ready. Take the cup to the analyzer.", "success")
	if rig.sim.has_tip and rig.sim.tip_used:
		Game.ui.toast("The used tip is still on the pipette. Eject it before the next aliquot.", "warn")

## Runs when the order changes; the dial and the tip carry over to the next order.
func reset_order() -> void:
	_epoch += 1
	if _handle != null:
		Game.ui.close_panel(_handle)
	else:
		rig.end_session()

func _on_shift_reset() -> void:
	reset_order()
	rig.reset()
