class_name CentrifugeStation
extends StationBase

const SLOT_COUNT := 12
## Radius of the ring of rotor slots; 12 slots on it are about 0.14 m apart.
const SLOT_RING := 0.27
## The drum, rotor and lid are tipped toward the player (far side up), like an angled
## bench-top rotor. Seen at about 45 degrees instead of 20, a tube in a front slot no longer
## hides the slots behind it and a vertical aim error moves the aim point far less.
const TILT := deg_to_rad(30.0)
const TILT_PIVOT := Vector3(0, 1.08, -0.05)
## Lid hinge angle in the tilted frame: open is upright behind the rotor, shut lies flat on it.
const LID_OPEN := deg_to_rad(-125.0)
## Centre of the preset buttons and START: just clear of the drum, inside the counter's end.
const PANEL_X := 0.6
const PRESETS := [
	{"rpm": 3000, "minutes": 10, "label": "3,000 × 10"},
	{"rpm": 3000, "minutes": 15, "label": "3,000 × 15"},
	{"rpm": 1000, "minutes": 5, "label": "1,000 × 5"},
	{"rpm": 5000, "minutes": 5, "label": "5,000 × 5"},
]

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
var _preset_materials: Array[StandardMaterial3D] = []
var _spin_tween: Tween
var _had_sample := false


func build_station() -> void:
	# Tilted assembly: a low dark drum with a teal rim so the recessed rotor, slots and numbers
	# stay visible. Its near edge sinks into the counter, its far edge stands proud.
	_tilt = Node3D.new()
	_tilt.position = TILT_PIVOT
	_tilt.rotation.x = TILT
	add_child(_tilt)
	_cylinder(_tilt, 0.36, 0.26, Vector3(0, -0.16, 0), Color("27425f"))
	_cylinder(_tilt, 0.37, 0.02, Vector3(0, -0.02, 0), Color("2ec4b6"))
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.27, -0.36)
	_tilt.add_child(_lid)
	_cylinder(_lid, 0.38, 0.04, Vector3(0, 0.02, 0.32), Color("1f8f86"))
	_lid.rotation.x = LID_OPEN
	_rotor = Node3D.new()
	_tilt.add_child(_rotor)
	_cylinder(_rotor, SLOT_RING + 0.06, 0.03, Vector3.ZERO, Color("3a6a9a"))
	for i in SLOT_COUNT:
		var angle := i / float(SLOT_COUNT) * TAU - PI / 2.0
		var slot := add_slot("rotor", str(i), Vector3(cos(angle) * SLOT_RING, 0.02, sin(angle) * SLOT_RING), "rotor slot %d" % (i + 1))
		slot.reparent(_rotor, false)
		slot.ctx_fn = _rotor_context
		slot.on_placed = _on_placed
		slot.on_removed = _on_removed
		_slots.append(slot)
		_cylinder(_rotor, 0.04, 0.006, Vector3(cos(angle) * SLOT_RING, 0.017, sin(angle) * SLOT_RING), Color("0b1220"))
		var label_node := add_label(str(i + 1), Vector3(cos(angle) * (SLOT_RING + 0.09), 0.05, sin(angle) * (SLOT_RING + 0.09)), 28, 0.0014)
		label_node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		Fonts.set_label3d_outline(label_node, 7)
		label_node.outline_modulate = Color("0b1220")
		label_node.reparent(_rotor, false)
	_balance_home = add_slot("balance_home", "", Vector3(-0.45, 0.9, 0.15), "balance home")
	_tray = add_slot("centrifuge_tray", "", Vector3(-0.65, 0.9, 0.15), "centrifuge tray")
	add_box(Vector3(0.6, 0.02, 0.2), Vector3(PANEL_X, 0.91, 0.1), Color("132238"))
	for i in PRESETS.size():
		var preset: Dictionary = PRESETS[i]
		var pos := Vector3(PANEL_X + (i - 1.5) * 0.14, 0.935, 0.1)
		var visual := add_box(Vector3(0.12, 0.03, 0.07), pos, Color("2b4a6f"))
		_preset_materials.append(visual.material_override)
		add_label(preset["label"], pos + Vector3(0, 0.04, 0), 28, 0.0006)
		# The collider hugs the button but is a little larger, so a slightly-off aim still presses it.
		add_interactable(preset["label"], pos - Vector3(0, 0.025, 0), Vector3(0.14, 0.045, 0.11), func(_player: Node) -> void: select_preset(preset["rpm"], preset["minutes"]))
	var start_pos := Vector3(PANEL_X, 0.94, 0.23)
	add_box(Vector3(0.16, 0.04, 0.08), start_pos, Color("06d6a0"))
	add_label("START", start_pos + Vector3(0, 0.045, 0), 28, 0.0007)
	add_interactable("Start spin", start_pos - Vector3(0, 0.025, 0), Vector3(0.18, 0.05, 0.12), func(_player: Node) -> void: await start_spin())
	_display = add_label("Nothing to spin.", Vector3(PANEL_X, 1.15, 0.1), 16, 0.0016)
	_game().engine_changed.connect(_on_snapshot)
	_refresh()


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


func _refresh() -> void:
	if _display == null:
		return
	var sample := _sample()
	var preset_label := "—"
	for i in PRESETS.size():
		var selected: bool = PRESETS[i]["rpm"] == rpm and PRESETS[i]["minutes"] == minutes
		_preset_materials[i].emission_enabled = selected
		_preset_materials[i].emission = Color("2ec4b6")
		if selected:
			preset_label = PRESETS[i]["label"]
	if sample == null:
		_display.text = "Nothing to spin."
	else:
		_display.text = "Sample: %s\nRequired: 3,000 rpm × %d min\nPreset: %s" % [sample.label, int(TestDefs.TESTS[sample.test]["centrifugeMinutes"]), preset_label]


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


func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	node.mesh = mesh
	node.material_override = material(color)
	node.position = pos
	parent.add_child(node)


func _game() -> Node:
	return get_tree().root.get_node("Game")