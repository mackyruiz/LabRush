class_name AnalyzerStation
extends StationBase

var analyzer_id: String
var port: Slot
var running := false
var screen_text: Label3D
var qc_lamp: MeshInstance3D
var _qc_material: StandardMaterial3D
var _epoch := 0

func build_station() -> void:
	analyzer_id = station_id.to_upper()
	var body := add_box(Vector3(1.2, 1.4, 0.8), Vector3(0, 0.7, 0), Color("e6edf5"))
	Kit.add_box_collider(body)
	add_box(Vector3(1.02, 0.52, 0.025), Vector3(0, 1.12, 0.405), Color("132238"))
	screen_text = add_label("", Vector3(0, 1.15, 0.423), 26, 0.0018)
	qc_lamp = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.04
	sphere.height = 0.08
	qc_lamp.mesh = sphere
	qc_lamp.position = Vector3(-0.45, 1.42, 0.3)
	_qc_material = material(Color("ef476f"))
	_qc_material.emission_enabled = true
	qc_lamp.material_override = _qc_material
	add_child(qc_lamp)
	port = add_slot("analyzer_port", analyzer_id, Vector3(0.35, 1.4, 0.2), analyzer_id + " sample port")
	port.before_place = func(_item: LabItem) -> Dictionary:
		return Game.engine.load_analyzer(analyzer_id)
	port.on_placed = func(item: LabItem) -> void:
		Game.ui.toast("%s loaded on %s." % [Copy.TEST_LABEL[item.test], analyzer_id], "success")
	add_box(Vector3(0.16, 0.04, 0.08), Vector3(-0.25, 1.42, 0.3), Color("06d6a0"))
	add_label("RUN", Vector3(-0.25, 1.48, 0.35), 20, 0.0015)
	add_interactable("RUN " + analyzer_id, Vector3(-0.25, 1.4, 0.3), Vector3(0.18, 0.1, 0.12), func(_player): await run_sample())
	Game.engine_changed.connect(_refresh)
	Game.shift_reset.connect(reset_order)
	_refresh(Game.engine.get_snapshot())

func _test_state(snapshot: Dictionary, test: String) -> Dictionary:
	var order = snapshot.get("activeOrder")
	if order != null:
		for state in order["testStates"]:
			if state["test"] == test:
				return state
	return {}

func _specimen_gate(specimen: Dictionary, state: Dictionary) -> String:
	if state["released"]: return "Released"
	if state["recollect"]: return "Recollect requested"
	if specimen["rejected"]: return "Rejected"
	if specimen["analyzed"]: return "Analyzed"
	if specimen["loaded"]: return "Loaded"
	if specimen["labelMismatch"]: return "Label mismatch"
	if not specimen["centrifuged"] and TestDefs.TESTS[specimen["test"]]["centrifuge"]: return "Needs centrifuge"
	if not specimen["aliquoted"] and TestDefs.TESTS[specimen["test"]]["aliquot"]: return "Needs aliquot"
	if specimen["accessioned"]: return "Ready to load"
	return "Not accessioned"

func _refresh(snapshot: Dictionary) -> void:
	var cleared: bool = snapshot["qc"][analyzer_id]["cleared"]
	var color := Color("06d6a0") if cleared else Color("ef476f")
	_qc_material.albedo_color = color
	_qc_material.emission = color
	var status := "Idle"
	var order = snapshot.get("activeOrder")
	if order != null:
		for specimen in order["specimens"]:
			if Rules.analyzer_for(specimen["test"]) != analyzer_id:
				continue
			var state := _test_state(snapshot, specimen["test"])
			if running:
				status = "Running %s…" % Copy.TEST_LABEL[specimen["test"]]
			elif state.get("results") != null:
				status = "Results ready · review at Report"
			else:
				status = _specimen_gate(specimen, state)
			break
	screen_text.text = "%s\nQC: %s\n%s" % [analyzer_id, "cleared" if cleared else "not run", status]

func run_sample() -> void:
	if running:
		return
	var engine = Game.engine
	var snapshot: Dictionary = engine.get_snapshot()
	var item: LabItem = port.item
	if item == null or _test_state(snapshot, item.test).get("results") != null:
		var blocked: Dictionary = engine.run_analyzer(analyzer_id)
		if not blocked["ok"]:
			Game.ui.toast(blocked["reason"], "error")
		return
	var epoch := _epoch
	var order_id: String = snapshot["activeOrder"]["id"]
	var test: String = item.test
	running = true
	_refresh(snapshot)
	Game.ui.toast("%s is running %s…" % [analyzer_id, Copy.TEST_LABEL[test]], "info")
	Game.sfx("run", 0.5)
	await get_tree().create_timer(2.0).timeout
	if epoch != _epoch or engine != Game.engine or not is_instance_valid(item) or item.is_queued_for_deletion():
		return
	var order = engine.get_snapshot().get("activeOrder")
	if order == null or order["id"] != order_id or port.item != item:
		return
	var result: Dictionary = engine.run_analyzer(analyzer_id)
	if result["ok"]:
		Game.ui.toast("%s results ready — review at report." % Copy.TEST_LABEL[test], "success")
		Game.world.specimens.consume(item)
	else:
		Game.ui.toast(result["reason"], "error")
	running = false
	_refresh(engine.get_snapshot())

func reset_order() -> void:
	_epoch += 1
	running = false
	if is_node_ready():
		_refresh(Game.engine.get_snapshot())
