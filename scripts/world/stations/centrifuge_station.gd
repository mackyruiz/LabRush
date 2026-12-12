class_name CentrifugeStation
extends StationBase

const SLOT_COUNT := 12
## Radius of the ring of rotor slots; 12 slots on it are about 0.14 m apart.
const SLOT_RING := 0.27
## The rotor and lid are tipped toward the player (far side up), like an angled bench-top rotor,
## and sit in a sloped-deck housing. Seen at about 45 degrees instead of 20, a tube in a front
## slot no longer hides the slots behind it and a vertical aim error moves the aim point far less.
const TILT := deg_to_rad(30.0)
const TILT_PIVOT := Vector3(0, 1.08, -0.05)
## Lid hinge angle in the tilted frame: open is propped up behind the rotor, shut lies flat on it.
const LID_OPEN := deg_to_rad(-92.0)
## Centre x of the control deck, the right part of the sloped deck.
const PANEL_X := 0.6
const PRESETS := [
	{"rpm": 3000, "minutes": 10, "label": "3,000 × 10", "key": "P1"},
	{"rpm": 3000, "minutes": 15, "label": "3,000 × 15", "key": "P2"},
	{"rpm": 1000, "minutes": 5, "label": "1,000 × 5", "key": "P3"},
	{"rpm": 5000, "minutes": 5, "label": "5,000 × 5", "key": "P4"},
]
const PROGRAM_CAP_SIZE := Vector3(0.12, 0.014, 0.065)
const PROGRAM_COLLIDER := Vector3(0.13, 0.03, 0.072)
const ACTION_CAP_SIZE := Vector3(0.12, 0.016, 0.075)
const ACTION_COLLIDER := Vector3(0.13, 0.03, 0.082)

var rpm := 3000
var minutes := 10
var spinning := false
var _epoch := 0
var _tilt: Node3D
var _lid: Node3D
var _rotor: Node3D
var _slots: Array[Slot] = []
var _balance_home: Slot
var _tray: Slot
var _display: Label3D
var _caps: Dictionary = {}
var _led_materials: Array[StandardMaterial3D] = []
var _start_material: StandardMaterial3D
var _spin_tween: Tween
var _had_sample := false


func build_station() -> void:
	var housing := _mat(Color("d7dee6"), 0.55)
	var trim := _mat(Color("2a3440"), 0.5)
	var aluminium := _mat(Color("b9c3cd"), 0.35, 0.7)
	var steel := _mat(Color("aeb8c2"), 0.3, 0.6)
	var chamber := _mat(Color("0d1218"), 0.9)
	var glass := _mat(Color("1d3b4f", 0.32), 0.08)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Wedge base: a vertical back face at the wall and a 30 degree slope down to the counter,
	# 5 mm under the deck slab.
	var wedge_mesh := PrismMesh.new()
	wedge_mesh.size = Vector3(0.563, 0.325, 1.14)
	wedge_mesh.left_to_right = 0.0
	var wedge := _part(self, wedge_mesh, Vector3(0.19, 1.0625, -0.1585), housing)
	wedge.rotation.y = -PI / 2

	# Tilted assembly: deck slab, chamber, rotor, lid and controls share one frame.
	_tilt = Node3D.new()
	_tilt.position = TILT_PIVOT
	_tilt.rotation.x = TILT
	add_child(_tilt)
	_part(_tilt, MeshKit.rounded_box(Vector3(1.18, 0.06, 0.80), 0.025), Vector3(0.19, -0.035, -0.02), housing)
	_part(_tilt, _cyl(0.345, 0.004), Vector3(0, -0.003, 0), chamber)
	var opening := TorusMesh.new()
	opening.inner_radius = 0.345
	opening.outer_radius = 0.37
	opening.rings = 48
	opening.ring_segments = 8
	_part(_tilt, opening, Vector3(0, -0.002, 0), steel).scale.y = 0.3

	_rotor = Node3D.new()
	_tilt.add_child(_rotor)
	_part(_rotor, _cyl(SLOT_RING + 0.06, 0.03), Vector3.ZERO, aluminium)
	_part(_rotor, _cyl(0.055, 0.035), Vector3(0, 0.03, 0), steel)
	_part(_rotor, _cyl(0.03, 0.02), Vector3(0, 0.055, 0), trim)
	var hole := _mat(Color("0b1220"), 0.9)
	for i in SLOT_COUNT:
		var angle := i / float(SLOT_COUNT) * TAU - PI / 2.0
		var slot := add_slot("rotor", str(i), Vector3(cos(angle) * SLOT_RING, 0.02, sin(angle) * SLOT_RING), "rotor slot %d" % (i + 1))
		slot.reparent(_rotor, false)
		slot.ctx_fn = _rotor_context
		slot.on_placed = _on_placed
		slot.on_removed = _on_removed
		_slots.append(slot)
		_part(_rotor, _cyl(0.04, 0.006), Vector3(cos(angle) * SLOT_RING, 0.017, sin(angle) * SLOT_RING), hole)
		var label_node := add_label(str(i + 1), Vector3(cos(angle) * (SLOT_RING + 0.09), 0.05, sin(angle) * (SLOT_RING + 0.09)), 28, 0.0014)
		label_node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		Fonts.set_label3d_outline(label_node, 7)
		label_node.outline_modulate = Color("0b1220")
		label_node.reparent(_rotor, false)

	# Lid: a smoked-glass dome hinged at the back of the chamber. `c` is its centre relative to the hinge.
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.0, -0.395)
	_tilt.add_child(_lid)
	var c := Vector3(0, 0, 0.395)
	var lid_rim := TorusMesh.new()
	lid_rim.inner_radius = 0.36
	lid_rim.outer_radius = 0.395
	lid_rim.rings = 48
	lid_rim.ring_segments = 12
	_part(_lid, lid_rim, c + Vector3(0, 0.012, 0), trim).scale.y = 0.6
	var skirt := _cyl(0.372, 0.08)
	skirt.cap_top = false
	skirt.cap_bottom = false
	_part(_lid, skirt, c + Vector3(0, 0.05, 0), glass)
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 0.372
	dome_mesh.height = 0.372
	dome_mesh.is_hemisphere = true
	dome_mesh.rings = 12
	dome_mesh.radial_segments = 48
	var dome := _part(_lid, dome_mesh, c + Vector3(0, 0.09 - dome_mesh.get_aabb().position.y * 0.5, 0), glass)
	dome.scale.y = 0.5
	_part(_lid, MeshKit.rounded_box(Vector3(0.12, 0.025, 0.03), 0.01), c + Vector3(0, 0.03, 0.40), trim)
	_lid.rotation.x = LID_OPEN

	_balance_home = add_slot("balance_home", "", Vector3(-0.58, 0.9, 0.15), "balance home")
	_tray = add_slot("centrifuge_tray", "", Vector3(-0.78, 0.9, 0.22), "centrifuge tray")
	_build_controls()
	sign_label.position.y = 2.2
	_game().engine_changed.connect(_on_snapshot)
	_refresh()


## The keypad on the control deck: maker plate, LCD, program keys with lamps, STOP and START.
func _build_controls() -> void:
	_part(_tilt, MeshKit.rounded_box(Vector3(0.34, 0.006, 0.53), 0.006), Vector3(PANEL_X, -0.002, -0.105), _mat(Color("1a222c"), 0.7))
	var plate := _panel_label("LabSpin CL-12", Vector3(PANEL_X, 0.0025, -0.335), 18, 0.0008, Color("9fb3c8"))
	plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var lcd_glass := _mat(Color("0c2622"), 0.3)
	lcd_glass.emission_enabled = true
	lcd_glass.emission = Color("0c2622")
	lcd_glass.emission_energy_multiplier = 0.3
	_part(_tilt, MeshKit.rounded_box(Vector3(0.30, 0.004, 0.12), 0.004), Vector3(PANEL_X, 0.003, -0.235), lcd_glass)
	_display = _panel_label("", Vector3(PANEL_X, 0.0055, -0.235), 18, 0.0008, Color("8ef5d0"))
	_display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in PRESETS.size():
		var preset: Dictionary = PRESETS[i]
		var cap_pos := Vector3(PANEL_X + (i % 2 - 0.5) * 0.136, 0.008, -0.105 + (i / 2) * 0.08)
		var cap := _key(preset["label"], cap_pos, PROGRAM_CAP_SIZE, Color("e8edf2"), "%s\n%s" % [preset["key"], preset["label"]], Color("1b2430"), PROGRAM_COLLIDER, func() -> void: select_preset(preset["rpm"], preset["minutes"]))
		var lamp := _mat(Color("1d2733"), 0.4)
		lamp.emission = Color("2ec4b6")
		_part(_tilt, _cyl(0.005, 0.002), cap_pos + Vector3(-0.045, 0.0075, -0.02), lamp)
		_led_materials.append(lamp)
	_key("Stop spin", Vector3(PANEL_X - 0.068, 0.009, 0.085), ACTION_CAP_SIZE, Color("c8324f"), "STOP", Color("ffffff"), ACTION_COLLIDER, stop_spin)
	var start_cap := _key("Start spin", Vector3(PANEL_X + 0.068, 0.009, 0.085), ACTION_CAP_SIZE, Color("1fae6a"), "START", Color("ffffff"), ACTION_COLLIDER, func() -> void: await start_spin())
	_start_material = start_cap.material_override
	_start_material.emission = Color("1fae6a")


## One key: a rounded cap with a legend on the deck, and an interactable posed with the tilt
## transform. The interactable stays a direct child of the station (stations are searched for
## their buttons that way); its collider is centred on the cap.
func _key(label: String, cap_pos: Vector3, cap_size: Vector3, cap_color: Color, legend: String, legend_color: Color, collider_size: Vector3, action: Callable) -> MeshInstance3D:
	var cap := _part(_tilt, MeshKit.rounded_box(cap_size, 0.008), cap_pos, _mat(cap_color, 0.45))
	cap.set_meta("rest_y", cap_pos.y)
	_caps[label] = cap
	_panel_label(legend, cap_pos + Vector3(0, cap_size.y * 0.5 + 0.0005, 0), 20, 0.0007, legend_color)
	var target := add_interactable(label, Vector3.ZERO, collider_size, func(_player: Node) -> void:
		_press_key(cap)
		await action.call())
	target.transform = _tilt.transform * Transform3D(Basis.IDENTITY, cap_pos - Vector3(0, 0.015, 0))
	return cap


## A label lying on the deck, facing the deck normal so it reads from the player's side.
func _panel_label(text: String, pos: Vector3, font_size: int, pixel_size: float, color: Color) -> Label3D:
	var label_node := add_label(text, pos, font_size, pixel_size)
	label_node.rotation.x = -PI / 2
	label_node.modulate = color
	Fonts.set_label3d_outline(label_node, 0)
	label_node.reparent(_tilt, false)
	return label_node


func _press_key(cap: MeshInstance3D) -> void:
	var base: float = cap.get_meta("rest_y")
	var tween := create_tween()
	tween.tween_property(cap, "position:y", base - 0.004, 0.06)
	tween.tween_property(cap, "position:y", base, 0.06)


func select_preset(preset_rpm: int, preset_minutes: int) -> void:
	if spinning:
		return
	rpm = preset_rpm
	minutes = preset_minutes
	_game().sfx("switch")
	_refresh()


func start_spin() -> void:
	if spinning:
		return
	var game := _game()
	var sample := _sample()
	var balance_index := _index_of_kind("balance")
	if sample == null or balance_index == -1:
		game.ui.toast("Place the sample and the balance tube.", "error")
		return
	var sample_index := _index_of_kind("tube")
	var balance := _slots[balance_index].item
	if (sample_index + 6) % SLOT_COUNT != balance_index:
		game.engine.centrifuge(sample.test, {"balanced": false, "rpm": rpm, "minutes": minutes, "success": false})
		game.sfx("error")
		game.ui.toast("Rotor unbalanced. Place the tubes opposite each other.", "error")
		game.player.shake(0.02, 0.22)
		game.world.specimens.move_to(sample, "centrifuge_tray:" if _tray.item == null else "rack_slot:" + sample.specimen_id)
		game.world.specimens.move_to(balance, "balance_home:")
		return
	var required := int(TestDefs.TESTS[sample.test]["centrifugeMinutes"])
	if rpm != 3000 or minutes != required:
		game.engine.centrifuge(sample.test, {"balanced": true, "rpm": rpm, "minutes": minutes, "success": false})
		game.sfx("error")
		game.ui.toast("Wrong preset. Use 3,000 rpm × %d min." % required, "error")
		return
	spinning = true
	var epoch := _epoch
	var engine = game.engine
	var order_id: String = sample.order_id
	_refresh()
	_spin_tween = create_tween()
	_spin_tween.tween_property(_lid, "rotation:x", 0.0, 0.3)
	_spin_tween.tween_callback(func() -> void: game.sfx("run"))
	_spin_tween.tween_property(_rotor, "rotation:y", _rotor.rotation.y + 4.0 * TAU, 2.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_spin_tween.tween_property(_lid, "rotation:x", LID_OPEN, 0.3)
	_spin_tween.tween_callback(func() -> void: game.ui.toast("Spin complete. Balanced and on preset.", "success"))
	# A timer, unlike a killed Tween.finished signal, always releases this await.
	await get_tree().create_timer(3.8).timeout
	if epoch != _epoch or not is_inside_tree() or game.engine != engine:
		return
	var order = engine.get_snapshot()["activeOrder"]
	if order == null or order["id"] != order_id or not is_instance_valid(sample):
		return
	engine.centrifuge(sample.test, {"balanced": true, "rpm": 3000, "minutes": required, "success": true})
	sample.set_spun("plasma" if sample.test == "PT_INR" else "serum")
	if is_instance_valid(balance):
		game.world.specimens.move_to(balance, "balance_home:")
	spinning = false
	_refresh()


func _on_placed(item: LabItem) -> void:
	if item.kind == "tube" and not _had_sample:
		var required := int(TestDefs.TESTS[item.test]["centrifugeMinutes"])
		rpm = 3000
		minutes = 10 if required == 15 else 15
	_had_sample = _sample() != null
	_refresh()


func _on_removed(_item: LabItem) -> void:
	_had_sample = _sample() != null
	_refresh()


func _rotor_context() -> Dictionary:
	return {"rotorHasSample": _sample() != null, "spinning": spinning}


func _index_of_kind(kind: String) -> int:
	for i in _slots.size():
		if _slots[i].item != null and _slots[i].item.kind == kind:
			return i
	return -1


func _sample() -> LabItem:
	var index := _index_of_kind("tube")
	return _slots[index].item if index != -1 else null


## Aborts a running spin: the sample stays unspun and the balance stays in the rotor.
func stop_spin() -> void:
	var game := _game()
	if not spinning:
		game.ui.toast("The rotor is not spinning.", "info")
		return
	# start_spin() sees the changed epoch after its timer and returns without calling the engine.
	_epoch += 1
	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	spinning = false
	create_tween().tween_property(_lid, "rotation:x", LID_OPEN, 0.3)
	game.sfx("switch")
	game.ui.toast("Spin stopped. The sample was not spun — press START to run it again.", "warn")
	_refresh()


func _refresh() -> void:
	if _display == null:
		return
	var sample := _sample()
	var selected := -1
	for i in PRESETS.size():
		if PRESETS[i]["rpm"] == rpm and PRESETS[i]["minutes"] == minutes:
			selected = i
	for i in _led_materials.size():
		_led_materials[i].emission_enabled = i == selected
	_start_material.emission_enabled = spinning
	var key := "—"
	var rpm_text := "%d" % rpm
	if selected != -1:
		key = PRESETS[selected]["key"]
		rpm_text = String(PRESETS[selected]["label"]).split(" ×")[0]
	var lines: Array[String] = ["%s · %s rpm · %d min" % [key, rpm_text, minutes]]
	lines.append("Sample: %s" % sample.label if sample != null else "No sample loaded")
	if spinning:
		lines.append("Spinning…")
	elif sample != null:
		lines.append("Required: 3,000 rpm · %d min" % int(TestDefs.TESTS[sample.test]["centrifugeMinutes"]))
	else:
		lines.append("Load a tube and the balance")
	_display.text = "\n".join(lines)


func _on_snapshot(_snapshot: Dictionary) -> void:
	_refresh()


func reset_order() -> void:
	_epoch += 1
	if _spin_tween != null and _spin_tween.is_valid():
		_spin_tween.kill()
	spinning = false
	rpm = 3000
	minutes = 10
	_had_sample = false
	if _lid != null:
		_lid.rotation.x = LID_OPEN
	if _rotor != null:
		_rotor.rotation.y = 0.0
	var bridge = _game().world.specimens
	if is_instance_valid(bridge.balance) and _balance_home != null:
		bridge.move_to(bridge.balance, "balance_home:")
	_refresh()


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


func _cyl(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return mesh


func _mat(color: Color, roughness := 0.6, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _game() -> Node:
	return get_tree().root.get_node("Game")
