## Lab analyzers. The machines are original primitive geometry inspired by real instrument classes
## (floor-standing chemistry system, bench-top hematology and coagulation analyzers); the brand
## names on them are fictional.
class_name AnalyzerStation
extends StationBase

const SCREEN_FONT := 22 # design px; glyph is about 22 * 0.0014 = 3.1 cm
const SCREEN_PIXEL := 0.0014
const BENCH_TOP := 0.88
const SAMPLER_TOP := 0.95

var analyzer_id: String
var port: Slot
var running := false
var screen_text: Label3D
var qc_lamp: MeshInstance3D
var _qc_material: StandardMaterial3D
var _epoch := 0

func build_station() -> void:
	analyzer_id = station_id.to_upper()
	var builders := {"CHEM": _build_chemistry, "HEMA": _build_hematology, "COAG": _build_coagulation}
	assert(builders.has(analyzer_id), "No analyzer model for " + analyzer_id)
	var layout: Dictionary = builders[analyzer_id].call()
	screen_text = add_label("", Vector3(0, 0, 0.024), SCREEN_FONT, SCREEN_PIXEL)
	screen_text.reparent(layout["screen"], false)
	screen_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	screen_text.width = layout["screen_width"] / screen_text.pixel_size
	qc_lamp = layout["lamp"]
	_qc_material = material(Color("ef476f"))
	_qc_material.emission_enabled = true
	_qc_material.emission_energy_multiplier = 0.6
	qc_lamp.material_override = _qc_material
	port = add_slot("analyzer_port", analyzer_id, layout["port"], analyzer_id + " sample port")
	port.before_place = func(_item: LabItem) -> Dictionary:
		return Game.engine.load_analyzer(analyzer_id)
	port.on_placed = func(item: LabItem) -> void:
		Game.ui.toast("%s loaded on %s." % [Copy.TEST_LABEL[item.test], analyzer_id], "success")
	var run: Vector3 = layout["run"]
	add_box(Vector3(0.16, 0.04, 0.08), run + Vector3(0, 0.02, 0), Color("06d6a0"))
	add_label("RUN", run + Vector3(0, 0.08, 0.05), 20, 0.0015)
	add_interactable("RUN " + analyzer_id, run, Vector3(0.18, 0.1, 0.12), func(_player): await run_sample())
	Game.engine_changed.connect(_refresh)
	Game.shift_reset.connect(reset_order)
	_refresh(Game.engine.get_snapshot())

func _part(parent: Node3D, size: Vector3, pos: Vector3, color: Color, roughness := 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	var mat := material(color)
	mat.roughness = roughness
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, roughness := 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.position = pos
	var mat := material(color)
	mat.roughness = roughness
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _glass(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	return mat

func _pivot(pos: Vector3, tilt_deg: float) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	node.rotation.x = deg_to_rad(tilt_deg)
	add_child(node)
	return node

func _monitor(pos: Vector3, tilt_deg: float, size: Vector2) -> Node3D:
	var pivot := _pivot(pos, tilt_deg)
	_part(pivot, Vector3(size.x, size.y, 0.03), Vector3.ZERO, Color("1b2029"), 0.4)
	var display := _part(pivot, Vector3(size.x - 0.04, size.y - 0.04, 0.006), Vector3(0, 0, 0.018), Color("0f1d30"), 0.3)
	var mat := display.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = Color("16304d")
	mat.emission_energy_multiplier = 0.5
	return pivot

func _badge(text: String, pos: Vector3, font_size := 16) -> Label3D:
	var label := add_label(text, pos, font_size, 0.0012)
	label.modulate = Color("4a5563")
	Fonts.set_label3d_outline(label, 0)
	return label

func _bench() -> void:
	_part(self, Vector3(1.36, 0.06, 0.70), Vector3(0, 0.03, -0.04), Color("2b3038"), 0.8)
	Kit.add_box_collider(_part(self, Vector3(1.4, 0.78, 0.76), Vector3(0, 0.45, -0.02), Color("d3d9e0"), 0.6))
	_part(self, Vector3(0.006, 0.70, 0.004), Vector3(0, 0.45, 0.362), Color("aab4bf"))
	for sx in [-1.0, 1.0]:
		_part(self, Vector3(0.16, 0.02, 0.02), Vector3(0.35 * sx, 0.76, 0.37), Color("8a96a3"), 0.4)
	Kit.add_box_collider(_part(self, Vector3(1.4, 0.04, 0.8), Vector3(0, 0.86, 0), Color("2f3640"), 0.35))

func _ipu_monitor() -> Node3D:
	_part(self, Vector3(0.20, 0.012, 0.14), Vector3(0.42, 0.886, -0.16), Color("2b3038"))
	_part(self, Vector3(0.04, 0.20, 0.03), Vector3(0.42, 0.99, -0.15), Color("2b3038"))
	var monitor := _monitor(Vector3(0.42, 1.22, -0.12), -10.0, Vector2(0.54, 0.36))
	_part(self, Vector3(0.36, 0.016, 0.12), Vector3(0.42, 0.888, 0.22), Color("2b3038"))
	_part(self, Vector3(0.33, 0.004, 0.095), Vector3(0.42, 0.898, 0.22), Color("4a5563"))
	return monitor

## Floor-standing integrated chemistry system.
func _build_chemistry() -> Dictionary:
	_part(self, Vector3(1.56, 0.08, 0.72), Vector3(0, 0.04, -0.02), Color("2b3038"), 0.8)
	Kit.add_box_collider(_part(self, Vector3(1.6, 1.0, 0.78), Vector3(0, 0.58, -0.01), Color("e8ecf0")))
	for sx in [-1.0, 1.0]:
		_part(self, Vector3(0.008, 0.86, 0.004), Vector3(0.267 * sx, 0.58, 0.382), Color("b8c1cb"))
	for x in [-0.533, 0.0, 0.533]:
		_part(self, Vector3(0.12, 0.018, 0.02), Vector3(x, 0.98, 0.39), Color("8a96a3"), 0.4)
	_part(self, Vector3(1.62, 0.07, 0.8), Vector3(0, 1.115, 0), Color("2b3038"), 0.6)
	var strip := _part(self, Vector3(1.2, 0.014, 0.006), Vector3(0, 1.115, 0.403), Color("ef476f"))
	Kit.add_box_collider(_part(self, Vector3(1.6, 0.25, 0.78), Vector3(0, 1.275, -0.01), Color("f3f5f7"), 0.45))
	_badge("VELTRA  CX-900", Vector3(0.45, 1.30, 0.381), 18)
	_part(self, Vector3(0.44, 0.004, 0.30), Vector3(0.40, 1.400, 0.17), Color("39424e"))
	var cover := _part(self, Vector3(1.0, 0.10, 0.34), Vector3(-0.25, 1.45, -0.19), Color.WHITE)
	cover.material_override = _glass(Color(0.12, 0.2, 0.28, 0.45))
	_cyl(self, 0.14, 0.02, Vector3(-0.45, 1.41, -0.19), Color("56657a"))
	for i in 8:
		var theta := i * TAU / 8.0
		var pack := _part(self, Vector3(0.04, 0.05, 0.06), Vector3(-0.45 + 0.10 * cos(theta), 1.445, -0.19 + 0.10 * sin(theta)), Color("d9dee5"))
		pack.rotation.y = -theta
	_cyl(self, 0.09, 0.02, Vector3(0.0, 1.41, -0.19), Color("7a8796"))
	_cyl(self, 0.03, 0.03, Vector3(0.0, 1.415, -0.19), Color("2b3038"))
	_cyl(self, 0.018, 0.14, Vector3(-0.54, 1.47, 0.02), Color("9aa5b1"), 0.4)
	var screen := _monitor(Vector3(-0.54, 1.66, 0.04), 0.0, Vector2(0.50, 0.34))
	return {"port": Vector3(0.40, 1.402, 0.17), "run": Vector3(-0.12, 1.40, 0.28), "screen": screen, "screen_width": 0.44, "lamp": strip}

## Bench-top hematology analyzer with a front rack sampler.
func _build_hematology() -> Dictionary:
	_bench()
	var screen := _ipu_monitor()
	Kit.add_box_collider(_part(self, Vector3(0.76, 0.60, 0.46), Vector3(-0.28, 1.18, -0.13), Color("f4f6f8"), 0.45))
	_part(self, Vector3(0.72, 0.40, 0.02), Vector3(-0.28, 1.255, 0.11), Color("e9edf1"), 0.4)
	_part(self, Vector3(0.72, 0.006, 0.004), Vector3(-0.28, 1.05, 0.122), Color("b8c1cb"))
	_part(self, Vector3(0.76, 0.08, 0.02), Vector3(-0.28, 0.99, 0.11), Color("3d5a80"))
	var led := _part(self, Vector3(0.24, 0.014, 0.008), Vector3(-0.28, 1.425, 0.124), Color("ef476f"))
	_badge("NORIKAN", Vector3(-0.53, 1.40, 0.122))
	_badge("HX-10", Vector3(-0.03, 1.40, 0.122))
	_part(self, Vector3(0.08, 0.10, 0.012), Vector3(0.0, 1.12, 0.126), Color("1f2630"))
	_cyl(self, 0.004, 0.06, Vector3(0.0, 1.10, 0.136), Color("c0c7cf"), 0.3)
	for i in 3:
		_part(self, Vector3(0.5, 0.004, 0.012), Vector3(-0.28, 1.482, -0.30 + 0.05 * i), Color("c3cad2"))
	_part(self, Vector3(0.78, 0.07, 0.26), Vector3(-0.28, 0.915, 0.23), Color("dfe4ea"))
	for z in [0.205, 0.345]:
		_part(self, Vector3(0.74, 0.003, 0.01), Vector3(-0.28, 0.9515, z), Color("1f2630"))
	_part(self, Vector3(0.50, 0.05, 0.045), Vector3(-0.40, 0.975, 0.16), Color("6b7785"))
	for i in 10:
		_cyl(self, 0.012, 0.004, Vector3(-0.6025 + 0.045 * i, 1.001, 0.16), Color("1f2630"))
	return {"port": Vector3(-0.02, SAMPLER_TOP, 0.26), "run": Vector3(-0.52, SAMPLER_TOP, 0.30), "screen": screen, "screen_width": 0.48, "lamp": led}

## Bench-top coagulation analyzer with a sloped smoked cover and a front rack sampler.
func _build_coagulation() -> Dictionary:
	_bench()
	var screen := _ipu_monitor()
	Kit.add_box_collider(_part(self, Vector3(0.76, 0.32, 0.50), Vector3(-0.28, 1.04, -0.11), Color("f1f3f5"), 0.45))
	_part(self, Vector3(0.76, 0.12, 0.16), Vector3(-0.28, 1.26, -0.28), Color("f1f3f5"), 0.45)
	_part(self, Vector3(0.76, 0.12, 0.02), Vector3(-0.28, 0.96, 0.15), Color("c9d1da"))
	_part(self, Vector3(0.76, 0.02, 0.004), Vector3(-0.28, 1.03, 0.142), Color("3d5a80"))
	var led := _part(self, Vector3(0.18, 0.014, 0.008), Vector3(-0.52, 1.12, 0.144), Color("ef476f"))
	_badge("NORIKAN", Vector3(-0.18, 1.12, 0.142))
	_badge("CG-5000", Vector3(0.0, 1.12, 0.142))
	var cover := _part(self, Vector3(0.74, 0.012, 0.36), Vector3(-0.28, 1.26, -0.02), Color.WHITE)
	cover.material_override = _glass(Color(0.25, 0.38, 0.52, 0.42))
	cover.rotation.x = deg_to_rad(20)
	_part(self, Vector3(0.30, 0.015, 0.02), Vector3(-0.28, 1.205, 0.155), Color("b8c1cb"))
	_cyl(self, 0.11, 0.03, Vector3(-0.48, 1.215, -0.12), Color("5b6b7d"))
	for i in 8:
		var theta := i * TAU / 8.0
		_cyl(self, 0.018, 0.03, Vector3(-0.48 + 0.075 * cos(theta), 1.245, -0.12 + 0.075 * sin(theta)), Color("e9edf1") if i % 2 == 0 else Color("9fb7d0"))
	for i in 10:
		_part(self, Vector3(0.016, 0.03, 0.016), Vector3(-0.26 + 0.03 * i, 1.215, 0.04), Color("d7e6f5"), 0.3)
	_part(self, Vector3(0.32, 0.018, 0.018), Vector3(-0.14, 1.25, -0.14), Color("9aa5b1"), 0.4)
	_cyl(self, 0.004, 0.05, Vector3(0.0, 1.225, -0.14), Color("c0c7cf"), 0.3)
	_part(self, Vector3(0.44, 0.07, 0.22), Vector3(-0.06, 0.915, 0.26), Color("dfe4ea"))
	for z in [0.20, 0.33]:
		_part(self, Vector3(0.40, 0.003, 0.01), Vector3(-0.06, 0.9515, z), Color("1f2630"))
	_part(self, Vector3(0.26, 0.07, 0.22), Vector3(-0.52, 0.915, 0.26), Color("2b3038"), 0.6)
	return {"port": Vector3(-0.04, SAMPLER_TOP, 0.27), "run": Vector3(-0.52, SAMPLER_TOP, 0.28), "screen": screen, "screen_width": 0.48, "lamp": led}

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
