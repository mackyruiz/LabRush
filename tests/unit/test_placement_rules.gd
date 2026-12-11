extends GutTest

const ALL_CLEARED := {"cleared": {"CHEM": true, "HEMA": true, "COAG": true}, "flagged": []}
const CTX := {"decided": [], "accessionStarted": false, "rackAtAccession": false,
	"rotorHasSample": false, "spinning": false, "occupied": false}

var engine: ShiftEngine


func before_each():
	engine = ShiftEngine.new(Shift01.SHIFT, TestDefs.TESTS, {})
	engine.start_shift()
	engine.complete_qc(ALL_CLEARED)


func _ctx(over := {}) -> Dictionary:
	var c := CTX.duplicate()
	c.merge(over, true)
	return c


func _snap() -> Dictionary:
	return engine.get_snapshot()


func _tube(id: String, test: String) -> Dictionary:
	return {"kind": "tube", "orderId": "", "specimenId": id, "test": test}


func _rack() -> Dictionary:
	return {"kind": "rack", "orderId": _snap()["activeOrder"]["id"], "specimenId": "", "test": ""}


func _accession1() -> void:
	engine.receive_next_order()
	engine.accession({"decisions": [
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true}],
		"orderOfDraw": ["GOLD_SST", "LAVENDER_EDTA"]})


func _no(r: Dictionary, text: String, msg := "") -> void:
	assert_false(r["ok"], msg)
	assert_eq(r.get("reason", ""), text, msg)


func _yes(r: Dictionary) -> void:
	assert_eq_deep(r, {"ok": true})


func test_occupied():
	engine.receive_next_order()
	_no(PlacementRules.can_place("receiving", "", _rack(), _snap(), _ctx({"occupied": true})), "That spot is taken.")


func test_receiving_and_accession_rack():
	engine.receive_next_order()
	var s := _snap()
	_no(PlacementRules.can_place("receiving", "", _tube("SPC-1001A", "BMP"), s, _ctx()), "Only the specimen rack goes on the receiving counter.")
	_yes(PlacementRules.can_place("receiving", "", _rack(), s, _ctx()))
	_no(PlacementRules.can_place("accession_rack", "", _tube("SPC-1001A", "BMP"), s, _ctx()), "Only the specimen rack goes here.")
	var other := _rack()
	other["orderId"] = "ORD-X"
	_no(PlacementRules.can_place("accession_rack", "", other, s, _ctx()), "That rack is not the active order.")
	_yes(PlacementRules.can_place("accession_rack", "", _rack(), s, _ctx()))


func test_rack_slot():
	engine.receive_next_order()
	var s := _snap()
	_no(PlacementRules.can_place("rack_slot", "SPC-1001A", _tube("SPC-1001B", "CBC"), s, _ctx()), "That rack position belongs to another tube.")
	_no(PlacementRules.can_place("rack_slot", "SPC-1001A", _rack(), s, _ctx()), "That rack position belongs to another tube.")
	_yes(PlacementRules.can_place("rack_slot", "SPC-1001A", _tube("SPC-1001A", "BMP"), s, _ctx()))


func test_scanner():
	engine.receive_next_order()
	var s := _snap()
	_no(PlacementRules.can_place("scanner", "", _rack(), s, _ctx()), "Only specimen tubes go on the scanner.")
	_no(PlacementRules.can_place("scanner", "", _tube("SPC-1001A", "BMP"), s, _ctx({"decided": ["SPC-1001A"]})), "Already scanned. Scan the next tube.")
	_yes(PlacementRules.can_place("scanner", "", _tube("SPC-1001A", "BMP"), s, _ctx()))
	_accession1()
	_no(PlacementRules.can_place("scanner", "", _tube("SPC-1001A", "BMP"), _snap(), _ctx()), "This rack is already accessioned.")


func test_rotor():
	engine.receive_next_order()
	var bal := {"kind": "balance", "orderId": "", "specimenId": "", "test": ""}
	var s := _snap()
	_no(PlacementRules.can_place("rotor", "", _rack(), s, _ctx()), "Only tubes go in the rotor.")
	_no(PlacementRules.can_place("rotor", "", {"kind": "cup", "specimenId": "SPC-1001A", "test": "BMP"}, s, _ctx()), "Only tubes go in the rotor.")
	_no(PlacementRules.can_place("rotor", "", bal, s, _ctx({"spinning": true})), "Wait for the spin to finish.")
	_yes(PlacementRules.can_place("rotor", "", bal, s, _ctx({"rotorHasSample": true})))
	_no(PlacementRules.can_place("rotor", "", _tube("SPC-1001A", "BMP"), s, _ctx()), "Accession this tube first.")
	_accession1()
	s = _snap()
	_no(PlacementRules.can_place("rotor", "", _tube("SPC-1001B", "CBC"), s, _ctx()), "Do not centrifuge the lavender EDTA for CBC. Load it straight on HEMA.")
	_no(PlacementRules.can_place("rotor", "", _tube("SPC-1001A", "BMP"), s, _ctx({"rotorHasSample": true})), "One sample per run. Spin it with the balance tube.")
	_yes(PlacementRules.can_place("rotor", "", _tube("SPC-1001A", "BMP"), s, _ctx()))
	engine.centrifuge("BMP", {"balanced": true, "rpm": 3000, "minutes": 10, "success": true})
	_no(PlacementRules.can_place("rotor", "", _tube("SPC-1001A", "BMP"), _snap(), _ctx()), "Already centrifuged. Take it to the aliquot bench.")


func test_simple_slots():
	var s := _snap()
	var bal := {"kind": "balance"}
	_no(PlacementRules.can_place("balance_home", "", _tube("x", "BMP"), s, _ctx()), "Only the balance tube goes here.")
	_yes(PlacementRules.can_place("balance_home", "", bal, s, _ctx()))
	_no(PlacementRules.can_place("centrifuge_tray", "", bal, s, _ctx()), "Only tubes go in the tray.")
	_yes(PlacementRules.can_place("centrifuge_tray", "", _tube("x", "BMP"), s, _ctx()))
	_no(PlacementRules.can_place("aliquot_cup", "", _tube("x", "BMP"), s, _ctx()), "Only the sample cup goes here.")
	_yes(PlacementRules.can_place("aliquot_cup", "", {"kind": "cup"}, s, _ctx()))
	_no(PlacementRules.can_place("reject_tray", "", _tube("x", "BMP"), s, _ctx()), "Rejected tubes are placed here automatically.")


func test_aliquot_holder():
	engine.receive_next_order()
	_no(PlacementRules.can_place("aliquot_holder", "", {"kind": "cup"}, _snap(), _ctx()), "Place a spun tube in the holder.")
	_no(PlacementRules.can_place("aliquot_holder", "", _tube("SPC-1001A", "BMP"), _snap(), _ctx()), "Accession this tube first.")
	_accession1()
	_no(PlacementRules.can_place("aliquot_holder", "", _tube("SPC-1001B", "CBC"), _snap(), _ctx()), "CBC needs no aliquot. Load the lavender EDTA straight on HEMA.")
	_no(PlacementRules.can_place("aliquot_holder", "", _tube("SPC-1001A", "BMP"), _snap(), _ctx()), "Centrifuge the gold SST before aliquoting.")
	engine.centrifuge("BMP", {"balanced": true, "rpm": 3000, "minutes": 10, "success": true})
	_yes(PlacementRules.can_place("aliquot_holder", "", _tube("SPC-1001A", "BMP"), _snap(), _ctx()))


func test_analyzer_port():
	engine.receive_next_order()
	_no(PlacementRules.can_place("analyzer_port", "CHEM", _rack(), _snap(), _ctx()), "Take the tubes out of the rack first.")
	_no(PlacementRules.can_place("analyzer_port", "CHEM", {"kind": "balance"}, _snap(), _ctx()), "The balance tube stays at the centrifuge.")
	_no(PlacementRules.can_place("analyzer_port", "CHEM", _tube("SPC-1001A", "BMP"), _snap(), _ctx()), "Accession this tube first.")
	_accession1()
	_no(PlacementRules.can_place("analyzer_port", "COAG", _tube("SPC-1001B", "CBC"), _snap(), _ctx()), "COAG does not run CBC. CBC goes on HEMA.")
	_yes(PlacementRules.can_place("analyzer_port", "HEMA", _tube("SPC-1001B", "CBC"), _snap(), _ctx()))


func test_can_pick_rack():
	engine.receive_next_order()
	_yes(PlacementRules.can_pick(_rack(), _snap(), _ctx()))
	_no(PlacementRules.can_pick(_rack(), _snap(), _ctx({"rackAtAccession": true, "accessionStarted": true})), "Finish accessioning this rack first.")
	_accession1()
	_no(PlacementRules.can_pick(_rack(), _snap(), _ctx({"rackAtAccession": true})), "The rack stays at accession. Take tubes out one at a time.")


func test_can_pick_tube_and_others():
	_accession1()
	var t := _tube("SPC-1001A", "BMP")
	_yes(PlacementRules.can_pick(t, _snap(), _ctx()))
	_no(PlacementRules.can_pick(t, _snap(), _ctx({"spinning": true})), "Wait for the spin to finish.")
	_no(PlacementRules.can_pick({"kind": "balance"}, _snap(), _ctx({"spinning": true})), "Wait for the spin to finish.")
	_yes(PlacementRules.can_pick({"kind": "balance"}, _snap(), _ctx()))
	engine.centrifuge("BMP", {"balanced": true, "rpm": 3000, "minutes": 10, "success": true})
	engine.aliquot("BMP", {"volumeUl": 500, "attempts": 1, "success": true})
	_yes(PlacementRules.can_pick({"kind": "cup", "specimenId": "SPC-1001A", "test": "BMP"}, _snap(), _ctx()))
	engine.load_analyzer("CHEM")
	_no(PlacementRules.can_pick(t, _snap(), _ctx()), "Loaded on CHEM. Press RUN.")
	_no(PlacementRules.can_pick({"kind": "cup", "specimenId": "SPC-1001A", "test": "BMP"}, _snap(), _ctx()), "Loaded on CHEM. Press RUN.")


func test_can_pick_rejected():
	engine.receive_next_order()
	engine.accession({"decisions": [
		{"specimenId": "SPC-1001A", "accepted": false, "reason": "wrong_tube"},
		{"specimenId": "SPC-1001B", "accepted": true}]})
	var t := _tube("SPC-1001A", "BMP")
	var s := _snap()
	_no(PlacementRules.can_pick(t, s, _ctx()), "Rejected — request a recollect at the report station.")
	engine.request_recollect("BMP")
	_no(PlacementRules.can_pick(t, _snap(), _ctx()), "Rejected — recollect requested.")
