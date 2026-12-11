extends GutTest

const SPECIMEN := {
	"id": "SPC-TEST", "test": "BMP", "tube": "GOLD_SST", "fillMl": 5,
	"label": {"name": "Tube Label Name", "dob": "1970-01-02", "mrn": "MRN-123"},
}
const SECOND_SPECIMEN := {
	"id": "SPC-CBC", "test": "CBC", "tube": "LAVENDER_EDTA", "fillMl": 3,
	"label": {"name": "Tube Label Name", "dob": "1970-01-02", "mrn": "MRN-123"},
}
const ORDER := {"id": "ORD-TEST", "patient": {"name": "Different Requisition Name"}, "specimens": [SPECIMEN, SECOND_SPECIMEN]}


func test_tube_identity_and_exact_dictionary_keys() -> void:
	var item := LabItem.make_tube(SPECIMEN, ORDER)
	autofree(item)
	assert_eq(item.label_text.text, "Tube Label Name\n1970-01-02\nMRN-123")
	assert_eq(item.to_dict(), {"kind": "tube", "orderId": "ORD-TEST", "specimenId": "SPC-TEST", "test": "BMP"})
	item.set_spun("serum")
	assert_true(item.spun)
	assert_eq(item.fluid, "serum")

func test_balance_cup_and_rack_construction() -> void:
	var balance := LabItem.make_balance()
	autofree(balance)
	assert_eq(balance.kind, "balance")
	var cup := LabItem.make_cup("SPC-TEST", "PT_INR", "plasma", "ORD-TEST")
	autofree(cup)
	assert_eq(cup.label_text.text, "PT/INR\nplasma")
	assert_eq(cup.to_dict(), {"kind": "cup", "orderId": "ORD-TEST", "specimenId": "SPC-TEST", "test": "PT_INR"})
	var rack := LabItem.make_rack(ORDER)
	autofree(rack)
	var tubes: Array[LabItem] = []
	for child in rack.get_children():
		if child is LabItem:
			tubes.append(child)
	assert_eq(tubes.size(), 2)
	assert_almost_eq(tubes[0].position.x, -0.055, 0.001)
	assert_almost_eq(tubes[1].position.x, 0.055, 0.001)
	assert_almost_eq(tubes[0].position.y, 0.06, 0.001)
	assert_eq(tubes[0].specimen_id, "SPC-TEST")
	assert_eq(tubes[0].tube, "GOLD_SST")
	assert_eq(tubes[1].specimen_id, "SPC-CBC")
	assert_eq(tubes[1].tube, "LAVENDER_EDTA")

func test_teleport_cancels_station_focus() -> void:
	var player := Player.new()
	add_child_autofree(player)
	player.set_physics_process(false)
	player.focus_on(Transform3D(Basis.IDENTITY, Vector3(10, 2, 10)), Callable())
	player.teleport_to(Vector3(3, 0, 4), PI / 2)
	await get_tree().create_timer(0.4).timeout
	assert_false(player.focused, "Restart must restore free look")
	assert_almost_eq(player.camera.global_position, player.head.global_position, Vector3.ONE * 0.001)
	assert_almost_eq(player.global_position, Vector3(3, 0, 4), Vector3.ONE * 0.001)

func test_empty_slots_tell_the_player_what_belongs_there() -> void:
	var player := Player.new()
	autofree(player)
	for entry in [["scanner", "E  Place tube"], ["receiving", "E  Place rack"], ["analyzer_port", "E  Place sample"], ["aliquot_holder", "E  Place spun tube"], ["reject_tray", "Reject tray · filled automatically"]]:
		var slot := Slot.new()
		autofree(slot)
		slot.slot_kind = entry[0]
		assert_eq(slot.get_prompt(player), entry[1], "prompt for an empty %s slot" % entry[0])
