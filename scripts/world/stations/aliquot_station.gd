class_name AliquotStation
extends StationBase

signal dispense_finished

var holder: Slot
var cup_slot: Slot
var panel: PipetteHud
var _handle
var _epoch := 0
var _dispensing := false
var _liquid: MeshInstance3D
var _liquid_material: StandardMaterial3D

func build_station() -> void:
	holder = add_slot("aliquot_holder", "", Vector3(-0.4, 0.925, 0.05), "spun tube holder")
	cup_slot = add_slot("aliquot_cup", "", Vector3(0.4, 0.9, 0.05), "sample cup")
	add_box(Vector3(0.14, 0.025, 0.14), Vector3(-0.4, 0.9125, 0.05), Color("132238"))
	add_box(Vector3(0.16, 0.025, 0.16), Vector3(0, 0.9125, 0), Color("9fb3c8"))
	add_box(Vector3(0.025, 0.4, 0.025), Vector3(-0.07, 1.12, -0.04), Color("9fb3c8"))
	add_box(Vector3(0.12, 0.02, 0.05), Vector3(-0.025, 1.3, -0.02), Color("9fb3c8"))
	var shell := _cylinder(0.015, 0.25, Vector3(0, 1.175, 0), Color(0.81, 0.91, 0.9, 0.4))
	(shell.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_cylinder(0.023, 0.025, Vector3(0, 1.325, 0), Color("2ec4b6"))
	var tip := _cylinder(0.008, 0.1, Vector3(0, 1.0, 0), Color("dfe9f5"))
	(tip.mesh as CylinderMesh).bottom_radius = 0.001
	_liquid = _cylinder(0.01, 0.2, Vector3(0, 1.18, 0), Color("f2d16b"))
	_liquid_material = _liquid.material_override
	_liquid.hide()
	add_interactable("pipette", Vector3(0, 0.9, 0), Vector3(0.18, 0.48, 0.18), func(_player): open_pipette())
	Game.shift_reset.connect(reset_order)

func _cylinder(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = material(color)
	add_child(mi)
	return mi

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
	var xform := Transform3D(Basis.IDENTITY, to_global(Vector3(0, 1.45, 0.55))).looking_at(to_global(Vector3(0, 0.95, 0)), Vector3.UP)
	Game.player.focus_on(xform, func() -> void:
		if not _valid_session(epoch, engine, order_id, source):
			return
		var fluid := _fluid(source.test)
		_liquid_material.albedo_color = Color("e8e3b0") if fluid == "plasma" else Color("f2d16b")
		panel = PipetteHud.new({"test": source.test, "fluid": fluid}, func(result: Dictionary):
			await _on_dispense(result, source, engine, order_id, epoch))
		var close := UiBits.button("Exit", _close_panel)
		_handle = Game.ui.open_panel("Aliquot", panel, [close], {"dock_bottom": true, "dock_height": 380, "on_close": _on_panel_closed})
	)

func _valid_session(epoch: int, engine, order_id: String, source: LabItem) -> bool:
	if epoch != _epoch or engine != Game.engine or not is_instance_valid(source) or source.is_queued_for_deletion():
		return false
	var order = engine.get_snapshot().get("activeOrder")
	return order != null and order["id"] == order_id and holder.item == source

func _on_dispense(result: Dictionary, source: LabItem, engine, order_id: String, epoch: int) -> void:
	if not _valid_session(epoch, engine, order_id, source):
		return
	if not result["success"]:
		engine.aliquot(source.test, result)
		panel.reset_pipette()
		return
	_dispensing = true
	await get_tree().create_timer(0.9).timeout
	if epoch != _epoch:
		return
	if not _valid_session(epoch, engine, order_id, source):
		_dispensing = false
		if is_instance_valid(panel):
			panel.busy = false
			panel.reset_pipette()
		dispense_finished.emit()
		return
	engine.aliquot(source.test, result)
	var specimen := PlacementRules.spec(engine.get_snapshot(), source.specimen_id)
	if specimen.get("aliquoted", false):
		Game.world.specimens.spawn_cup(source.specimen_id, source.test, _fluid(source.test))
		Game.world.specimens.consume(source)
		_close_panel()
		Game.ui.toast("Aliquot ready. Take the cup to the analyzer.", "success")
	else:
		_dispensing = false
		panel.busy = false
		panel.reset_pipette()
		dispense_finished.emit()

func dispense() -> void:
	if not is_instance_valid(panel):
		return
	panel.dispense()
	if _dispensing:
		await dispense_finished

func aspirate(down: bool) -> void:
	if not is_instance_valid(panel):
		return
	if down:
		panel.start_aspirate()
	else:
		panel.stop_aspirate()

func reset_pipette() -> void:
	if is_instance_valid(panel):
		panel.reset_pipette()

func _process(_delta: float) -> void:
	if _liquid == null:
		return
	var fraction := clampf(panel.volume / PipetteHud.MAX_VOLUME, 0, 1) if is_instance_valid(panel) else 0.0
	_liquid.visible = fraction > 0
	if fraction > 0:
		_liquid.scale.y = fraction
		_liquid.position.y = 1.08 + 0.1 * fraction

func _close_panel() -> void:
	if _handle != null:
		Game.ui.close_panel(_handle)

func _on_panel_closed() -> void:
	_epoch += 1
	if is_instance_valid(panel):
		panel.stop_aspirate()
	panel = null
	_handle = null
	if _dispensing:
		_dispensing = false
		dispense_finished.emit()

func reset_order() -> void:
	_epoch += 1
	if _handle != null:
		Game.ui.close_panel(_handle)
	else:
		_on_panel_closed()
	if _liquid != null:
		_liquid.hide()
