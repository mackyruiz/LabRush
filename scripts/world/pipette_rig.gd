class_name PipetteRig extends Node3D
## The aliquot bench: a P1000 in the player's hand, tip box, tip waste, stand and empty cup.
## Added at the aliquot station's origin, so every constant is station-local. `end` is the
## point the player steers: the tip's point with a tip on, the nozzle end without one.

signal dispensed(result: Dictionary)
signal ejected

const HOLDER := Vector3(-0.4, 0.925, 0.05)
const CUP := Vector3(0.4, 0.9, 0.05)
const TIP_BOX := Vector3(-0.12, 0.9, -0.12)
const TIP_BOX_SIZE := Vector3(0.12, 0.085, 0.09)
const WASTE := Vector3(0.15, 0.9, -0.12)
const WASTE_SIZE := Vector3(0.10, 0.10, 0.10)
const REST := Vector3(0, 0.9, -0.28)
const REST_END := Vector3(0, 1.0, -0.26)
const START_END := Vector3(0, 1.12, 0)
const TIP_LENGTH := 0.075
const TUBE_RIM_H := 0.13
const TUBE_OPEN_R := 0.016
const TUBE_OUTER_R := 0.025
const TUBE_FLOOR_H := 0.008
const CUP_RIM_H := 0.0585
const CUP_OPEN_R := 0.028
const CUP_OUTER_R := 0.034
const CUP_FLOOR_H := 0.003
const WALL_BAND := 0.008
const WASTE_EJECT_H := 0.06
const BOUNDS_MIN := Vector3(-0.62, 0.903, -0.32)
const BOUNDS_MAX := Vector3(0.62, 1.25, 0.3)
const WHEEL_STEP := 0.003
const TILT_SPEED := 60.0
const MAX_TILT := 45.0
const DISPENSE_TILT_MIN := 10.0
const NO_TIP := "Put on a fresh tip first: lower the pipette onto the tip box."

var sim := PipetteSim.new()
var end := REST_END
var tilt_deg := 0.0
var source: LabItem
var active := false
var done := false
var taken_by_specimen := {}
var _inside := ""

var _pipette: Node3D
var _body: Node3D
var _tip: MeshInstance3D
var _tip_liquid: MeshInstance3D
var _plunger_button: MeshInstance3D
var _dial_label: Label3D
var _cup: Node3D
var _cup_liquid: MeshInstance3D

func _ready() -> void:
	_build_pipette()
	_build_tip_box()
	_build_waste()
	_build_stand()
	_build_cup()
	sim.note.connect(func(text: String, tone: String) -> void:
		if active:
			Game.ui.banner(text, tone))
	_sync()

static func _part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, roughness := 0.5) -> MeshInstance3D:
	return MeshKit.part(parent, mesh, pos, MeshKit.material(color, roughness))

static func _glass(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var mat := MeshKit.material(color, 0.2)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return MeshKit.part(parent, mesh, pos, mat)

func _build_pipette() -> void:
	_pipette = Node3D.new()
	add_child(_pipette)
	_body = Node3D.new()
	_pipette.add_child(_body)
	var nozzle := CylinderMesh.new()
	nozzle.top_radius = 0.006
	nozzle.bottom_radius = 0.0035
	nozzle.height = 0.05
	_part(_body, nozzle, Vector3(0, 0.025, 0), Color("e6e9ee"))
	_part(_body, MeshKit.cylinder(0.0075, 0.02), Vector3(0, 0.06, 0), Color("c9ced6"))
	_part(_body, MeshKit.rounded_box(Vector3(0.03, 0.12, 0.026), 0.012), Vector3(0, 0.13, 0), Color("dfe3e8"))
	_part(_body, MeshKit.rounded_box(Vector3(0.012, 0.02, 0.03), 0.004), Vector3(0, 0.18, -0.022), Color("8a94a3"))
	var window := QuadMesh.new()
	window.size = Vector2(0.022, 0.01)
	_part(_body, window, Vector3(0, 0.12, 0.0135), Color("0f1620"))
	_dial_label = Label3D.new()
	_dial_label.position = Vector3(0, 0.12, 0.0145)
	Fonts.style_label3d(_dial_label, 32, 0.00022, 0)
	_dial_label.modulate = ThemeBuilder.TEAL_SOFT
	_body.add_child(_dial_label)
	_part(_body, MeshKit.cylinder(0.004, 0.04), Vector3(0, 0.21, 0), Color("c9ced6"))
	_plunger_button = _part(_body, MeshKit.cylinder(0.009, 0.012), Vector3(0, 0.235, 0), Color("2b6cd6"))
	_part(_body, MeshKit.rounded_box(Vector3(0.012, 0.02, 0.01), 0.004), Vector3(0.017, 0.205, 0), Color("8a94a3"))
	var tip_mesh := CylinderMesh.new()
	tip_mesh.top_radius = 0.0045
	tip_mesh.bottom_radius = 0.0009
	tip_mesh.height = TIP_LENGTH
	_tip = _glass(_pipette, tip_mesh, Vector3(0, TIP_LENGTH / 2.0, 0), Color(0.55, 0.75, 1.0, 0.45))
	var liquid_mesh := CylinderMesh.new()
	liquid_mesh.top_radius = 0.0035
	liquid_mesh.bottom_radius = 0.0009
	liquid_mesh.height = TIP_LENGTH * 0.8
	_tip_liquid = _part(_pipette, liquid_mesh, Vector3.ZERO, Color("f2d16b"))

func _build_tip_box() -> void:
	_part(self, MeshKit.rounded_box(TIP_BOX_SIZE, 0.006), TIP_BOX + Vector3(0, 0.0425, 0), Color("aab4c0"))
	_part(self, MeshKit.rounded_box(Vector3(0.12, 0.004, 0.09), 0.0015), TIP_BOX + Vector3(0, 0.085, 0), Color("2b6cd6"))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = MeshKit.cylinder(0.004, 0.02)
	multi.instance_count = 48
	for j in 6:
		for i in 8:
			multi.set_instance_transform(j * 8 + i, Transform3D(Basis.IDENTITY, TIP_BOX + Vector3(-0.0455 + i * 0.013, 0.077, -0.0325 + j * 0.013)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = MeshKit.material(Color("8fb8ff"), 0.4)
	add_child(instance)

func _build_waste() -> void:
	_part(self, MeshKit.rounded_box(WASTE_SIZE, 0.006), WASTE + Vector3(0, 0.05, 0), Color("f2c230"))
	_part(self, MeshKit.rounded_box(Vector3(0.084, 0.002, 0.084), 0.0008), WASTE + Vector3(0, 0.1, 0), Color("1a1a1a"))
	var label := Label3D.new()
	label.text = "TIP WASTE"
	label.position = WASTE + Vector3(0, 0.06, 0.051)
	Fonts.style_label3d(label, 24, 0.0012, 0)
	label.modulate = Color("1a1a1a")
	add_child(label)

func _build_stand() -> void:
	var color := Color("2b3038")
	_part(self, MeshKit.rounded_box(Vector3(0.10, 0.012, 0.10), 0.003), REST + Vector3(0, 0.006, 0), color)
	_part(self, MeshKit.rounded_box(Vector3(0.012, 0.30, 0.012), 0.003), REST + Vector3(0, 0.15, -0.03), color)
	_part(self, MeshKit.rounded_box(Vector3(0.04, 0.01, 0.03), 0.003), REST + Vector3(0, 0.29, -0.012), color)

func _build_cup() -> void:
	_cup = Node3D.new()
	_cup.position = CUP
	add_child(_cup)
	_glass(_cup, MeshKit.cylinder(0.034, 0.0585), Vector3(0, 0.02925, 0), Color(0.875, 0.914, 0.96, 0.45))
	_cup_liquid = _part(_cup, MeshKit.cylinder(0.03, 0.0325), Vector3(0, 0.002, 0), Color("f2d16b"))
	_cup.hide()

# --- session -----------------------------------------------------------------

func begin_session(item: LabItem, fluid: String) -> void:
	source = item
	active = true
	done = false
	tilt_deg = 0.0
	_inside = ""
	end = START_END
	item.set_capped(false)
	sim.begin_tube(fluid, taken_by_specimen.get(item.specimen_id, 0.0))
	_cup.show()
	_sync()

func end_session() -> void:
	if is_instance_valid(source):
		taken_by_specimen[source.specimen_id] = sim.taken_ul
		source.set_capped(true)
	sim.cancel_attempt()
	source = null
	active = false
	done = false
	tilt_deg = 0.0
	_inside = ""
	_cup.hide()
	_sync()

func reset() -> void:
	end_session()
	sim.reset()
	taken_by_specimen.clear()
	_sync()

func mark_done() -> void:
	done = true
	_cup.hide()
	_sync()

func release_source() -> void:
	source = null

# --- moves -------------------------------------------------------------------

func set_dial(ul: int) -> bool:
	var msg := sim.set_dial(ul)
	if msg != "":
		Game.ui.banner(msg, "warn")
	_sync()
	return msg == ""

func set_tilt(deg: float) -> void:
	tilt_deg = clampf(deg, -MAX_TILT, MAX_TILT)
	_sync()

func nudge_height(dy: float) -> void:
	move_end_to(end + Vector3(0, dy, 0))

func move_end_to(target: Vector3) -> void:
	target = target.clamp(BOUNDS_MIN, BOUNDS_MAX)
	if _inside != "":
		var c := _container(_inside)
		if c.is_empty():
			_inside = ""
		else:
			var p := _clamp_into(c, Vector2(target.x, target.z))
			target.x = p.x
			target.z = p.y
			target.y = maxf(target.y, c["floor"])
			if target.y >= c["rim"]:
				_inside = ""
	if _inside == "":
		for c in _containers():
			if not _contains(c, Vector2(target.x, target.z), false) or target.y >= c["rim"]:
				continue
			var in_opening := _contains(c, Vector2(target.x, target.z), true)
			if c["enterable"] and in_opening:
				_inside = c["id"]
				target.y = maxf(target.y, c["floor"])
			elif c["id"] == "box" and not sim.has_tip and in_opening:
				target.y = c["rim"]
			else:
				target.y = c["rim"] + 0.002
			break
	end = target
	_after_move()

func _containers() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if active and is_instance_valid(source):
		list.append({"id": "tube", "shape": "circle", "center": Vector2(HOLDER.x, HOLDER.z), "outer": TUBE_OUTER_R,
			"open": TUBE_OPEN_R, "rim": HOLDER.y + TUBE_RIM_H, "floor": HOLDER.y + TUBE_FLOOR_H, "enterable": sim.has_tip})
	if active and _cup.visible:
		list.append({"id": "cup", "shape": "circle", "center": Vector2(CUP.x, CUP.z), "outer": CUP_OUTER_R,
			"open": CUP_OPEN_R, "rim": CUP.y + CUP_RIM_H, "floor": CUP.y + CUP_FLOOR_H, "enterable": sim.has_tip})
	var box_rim := TIP_BOX.y + TIP_BOX_SIZE.y
	list.append({"id": "box", "shape": "rect", "center": Vector2(TIP_BOX.x, TIP_BOX.z), "outer": Vector2(0.06, 0.045),
		"open": Vector2(0.05, 0.035), "rim": box_rim, "floor": box_rim - TIP_LENGTH, "enterable": false})
	list.append({"id": "waste", "shape": "rect", "center": Vector2(WASTE.x, WASTE.z), "outer": Vector2(0.05, 0.05),
		"open": Vector2(0.042, 0.042), "rim": WASTE.y + WASTE_SIZE.y, "floor": WASTE.y + 0.02, "enterable": true})
	return list

func _container(id: String) -> Dictionary:
	for c in _containers():
		if c["id"] == id:
			return c
	return {}

static func _contains(c: Dictionary, p: Vector2, opening: bool) -> bool:
	var extent = c["open"] if opening else c["outer"]
	if c["shape"] == "circle":
		return p.distance_to(c["center"]) <= extent
	return absf(p.x - c["center"].x) <= extent.x and absf(p.y - c["center"].y) <= extent.y

static func _clamp_into(c: Dictionary, p: Vector2) -> Vector2:
	var extent = c["open"]
	if c["shape"] == "circle":
		var offset: Vector2 = p - c["center"]
		if offset.length() > extent:
			return c["center"] + offset.normalized() * extent
		return p
	return Vector2(clampf(p.x, c["center"].x - extent.x, c["center"].x + extent.x),
		clampf(p.y, c["center"].y - extent.y, c["center"].y + extent.y))

func _after_move() -> void:
	if not sim.has_tip:
		var box := _container("box")
		if _contains(box, Vector2(end.x, end.z), true) and absf(end.y - box["rim"]) < 0.0005:
			sim.mount_tip()
			end.y = box["rim"] - TIP_LENGTH
			_inside = "box"
			Game.sfx("click")
	sim.update_env(env())
	_sync()

# --- plunger and eject -------------------------------------------------------

func step_plunger(target: float, dt: float, blowout := false, snapped := false) -> void:
	if target > sim.plunger and not sim.has_tip:
		Game.ui.banner(NO_TIP, "warn")
		return
	var cap := PipetteSim.SECOND_STOP if blowout else PipetteSim.FIRST_STOP
	sim.move_plunger(minf(target, cap), dt, env(), snapped)
	if sim.dispense_complete():
		dispensed.emit(sim.take_result())
	_sync()

func eject() -> bool:
	var waste := _container("waste")
	var over := _contains(waste, Vector2(end.x, end.z), true) and end.y <= WASTE.y + WASTE_SIZE.y + WASTE_EJECT_H
	if sim.dispensing():
		dispensed.emit(sim.take_result())
	var msg := sim.eject_tip(over)
	if msg != "":
		Game.ui.banner(msg, "warn")
		return false
	end.y += TIP_LENGTH
	move_end_to(end)
	Game.sfx("click")
	ejected.emit()
	return true

# --- readouts ----------------------------------------------------------------

func env() -> Dictionary:
	var zone := _inside if _inside == "tube" or _inside == "cup" else "air"
	var wall := _inside == "cup" \
		and Vector2(end.x, end.z).distance_to(Vector2(CUP.x, CUP.z)) >= CUP_OPEN_R - WALL_BAND \
		and absf(tilt_deg) >= DISPENSE_TILT_MIN
	return {"zone": zone, "height": end.y - (HOLDER.y + PipetteSim.COLUMN_BOTTOM_H),
		"tilt_deg": tilt_deg, "against_wall": wall}

func global_end() -> Vector3:
	return to_global(end)

func current_step() -> int:
	if done or (sim.has_tip and (sim.tip_used or sim.contaminated) and sim.liquid_ul == 0.0):
		return 6
	if sim.liquid_ul > 0.0:
		return 5
	if sim.setting != PipetteSim.TARGET_UL:
		return 1
	if not sim.has_tip:
		return 2
	if sim.plunger < PipetteSim.FIRST_STOP - 0.02:
		return 3
	return 4

func depth_text() -> String:
	var e := env()
	if _inside == "tube":
		if e["height"] <= PipetteSim.GEL_MARGIN:
			return "Touching the gel!"
		if e["height"] < sim.level_height():
			return "%d mm under the %s" % [roundi((sim.level_height() - e["height"]) * 1000), sim.fluid]
		return "In the tube, above the %s" % sim.fluid
	if _inside == "cup":
		return "Against the cup wall" if e["against_wall"] else "In the cup"
	var p := Vector2(end.x, end.z)
	if _contains(_container("waste"), p, true):
		return "Over the tip waste"
	if _contains(_container("box"), p, true):
		return "Over the tip box"
	return "In the air"

# --- visuals -----------------------------------------------------------------

func _sync() -> void:
	if _pipette == null:
		return
	if active:
		_pipette.position = end
		_pipette.basis = Basis(Vector3.BACK, deg_to_rad(tilt_deg))
	else:
		_pipette.position = REST_END - Vector3(0, TIP_LENGTH if sim.has_tip else 0.0, 0)
		_pipette.basis = Basis.IDENTITY
	_body.position.y = TIP_LENGTH if sim.has_tip else 0.0
	_tip.visible = sim.has_tip
	var color := Color("e8e3b0") if sim.fluid == "plasma" else Color("f2d16b")
	(_tip_liquid.material_override as StandardMaterial3D).albedo_color = color
	var f := clampf(sim.liquid_ul / 1000.0, 0.0, 1.25) / 1.25
	_tip_liquid.visible = sim.liquid_ul > 0.0 and sim.has_tip
	_tip_liquid.scale.y = maxf(f, 0.001)
	_tip_liquid.position.y = TIP_LENGTH * 0.8 * f * 0.5
	_plunger_button.position.y = 0.235 - sim.plunger * 0.012
	_dial_label.text = "%04d" % sim.setting
	var cf := clampf(sim.delivered_ul() / 500.0, 0.0, 1.25)
	_cup_liquid.visible = cf > 0.0
	_cup_liquid.scale.y = maxf(cf, 0.001)
	_cup_liquid.position.y = 0.002 + 0.0325 * cf * 0.5
	(_cup_liquid.material_override as StandardMaterial3D).albedo_color = color
	if is_instance_valid(source):
		source.set_serum_fraction(1.0 - sim.taken_ul / PipetteSim.SERUM_UL)
