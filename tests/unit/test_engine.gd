extends GutTest
## Direct port of tests/engine.test.ts plus snapshot/save consumer contracts.

const ALL_CLEARED := {"cleared": {"CHEM": true, "HEMA": true, "COAG": true}, "flagged": []}


func _new_engine(options: Dictionary = {}) -> ShiftEngine:
	return ShiftEngine.new(Shift01.SHIFT, TestDefs.TESTS, options)


func _started(options: Dictionary = {}) -> ShiftEngine:
	var engine := _new_engine(options)
	engine.start_shift()
	engine.complete_qc(ALL_CLEARED)
	return engine


func _accession_first(engine: ShiftEngine, draw: Array = ["GOLD_SST", "LAVENDER_EDTA"]) -> void:
	engine.accession({"decisions": [
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], "orderOfDraw": draw})


func _receive_order1(engine: ShiftEngine) -> void:
	engine.receive_next_order()
	_accession_first(engine)


func _spin(engine: ShiftEngine, test: String = "BMP", minutes: int = 10) -> void:
	engine.centrifuge(test, {"balanced": true, "rpm": 3000, "minutes": minutes, "success": true})


func _pipette(engine: ShiftEngine, volume: int = 500) -> void:
	engine.aliquot("BMP", {"volumeUl": volume, "attempts": 1, "success": volume >= 450})


func _process_order1(engine: ShiftEngine) -> void:
	_receive_order1(engine)
	_spin(engine)
	_pipette(engine)
	for analyzer in ["CHEM", "HEMA"]:
		assert_eq_deep(engine.load_analyzer(analyzer), {"ok": true})
		assert_eq_deep(engine.run_analyzer(analyzer), {"ok": true})


func _close_order1(engine: ShiftEngine) -> void:
	_process_order1(engine)
	engine.report_critical("BMP", "K")
	assert_eq_deep(engine.release_test("BMP"), {"ok": true})
	assert_eq_deep(engine.release_test("CBC"), {"ok": true})
	assert_eq_deep(engine.close_order(), {"ok": true})


func _process_order2(engine: ShiftEngine) -> void:
	engine.receive_next_order()
	engine.accession({"decisions": [{"specimenId": "SPC-1002A", "accepted": true}]})
	_spin(engine, "PT_INR", 15)
	engine.aliquot("PT_INR", {"volumeUl": 500, "attempts": 1, "success": true})
	assert_eq_deep(engine.load_analyzer("COAG"), {"ok": true})
	assert_eq_deep(engine.run_analyzer("COAG"), {"ok": true})
	engine.report_critical("PT_INR", "INR")
	engine.report_critical("PT_INR", "PT")
	assert_eq_deep(engine.release_test("PT_INR"), {"ok": true})
	assert_eq_deep(engine.close_order(), {"ok": true})


func _receive_order3(engine: ShiftEngine, accept_mismatch: bool) -> void:
	_close_order1(engine)
	_process_order2(engine)
	engine.receive_next_order()
	engine.accession({"decisions": [
		{"specimenId": "SPC-1003A", "accepted": true},
		{"specimenId": "SPC-1003B", "accepted": accept_mismatch, "reason": "label_mismatch"},
	], "orderOfDraw": ["GOLD_SST", "LAVENDER_EDTA"]})


func _test_state(engine: ShiftEngine, test: String) -> Dictionary:
	for state in engine.get_snapshot()["activeOrder"]["testStates"]:
		if state["test"] == test:
			return state
	return {}


func test_blocks_analyzer_load_and_run_before_qc_is_cleared():
	var engine := _new_engine()
	engine.start_shift()
	assert_eq_deep(engine.load_analyzer("CHEM"), {"ok": false, "reason": "Run morning QC first."})
	assert_eq_deep(engine.run_analyzer("COAG"), {"ok": false, "reason": "Run morning QC first."})


func test_stays_in_qc_until_all_three_analyzers_are_cleared():
	var engine := _new_engine()
	engine.start_shift()
	engine.complete_qc({"cleared": {"CHEM": true, "HEMA": true, "COAG": false}, "flagged": []})
	assert_eq(engine.get_snapshot()["status"], "qc")
	assert_eq_deep(engine.get_objective(), {
		"kind": "qc", "station": "qc", "text": "Finish morning QC (2/3 analyzers cleared)"})
	engine.receive_next_order()
	assert_null(engine.active_order_def())
	engine.complete_qc(ALL_CLEARED)
	assert_eq(engine.get_snapshot()["status"], "active")
	assert_eq(engine.get_objective()["kind"], "receive")


func test_blocks_bmp_release_until_potassium_is_reported():
	var engine := _started()
	_process_order1(engine)
	assert_eq_deep(engine.release_test("BMP"), {
		"ok": false, "reason": "Report the critical K before releasing."})
	assert_true(engine.release_test("CBC")["ok"])
	engine.report_critical("BMP", "Na")
	assert_false(engine.release_test("BMP")["ok"])
	engine.report_critical("BMP", "K")
	assert_eq_deep(engine.release_test("BMP"), {"ok": true})


func test_blocks_closing_until_every_test_is_released_or_recollected():
	var engine := _started()
	_process_order1(engine)
	engine.report_critical("BMP", "K")
	assert_true(engine.release_test("BMP")["ok"])
	assert_eq_deep(engine.close_order(), {
		"ok": false, "reason": "Release or request a recollect for CBC first."})
	engine.release_test("CBC")
	assert_eq_deep(engine.close_order(), {"ok": true})
	assert_null(engine.get_snapshot()["activeOrder"])
	assert_eq(engine.get_objective()["kind"], "receive")


func test_never_tests_an_accepted_label_mismatched_specimen():
	var engine := _started()
	_receive_order3(engine, true)
	var result := engine.load_analyzer("CHEM")
	assert_false(result["ok"])
	assert_true(result["reason"].contains("mismatch"))
	assert_eq(engine.metrics()["integrity"], 70)
	assert_false(engine.run_analyzer("CHEM")["ok"])


func test_wrong_order_of_draw_penalty_does_not_block_progress():
	var engine := _started()
	engine.receive_next_order()
	_accession_first(engine, ["LAVENDER_EDTA", "GOLD_SST"])
	var snapshot := engine.get_snapshot()
	assert_eq(snapshot["metrics"]["accuracy"], 90)
	assert_eq(snapshot["penalties"][0]["code"], "wrong_order_of_draw")
	assert_has(snapshot["journalUnlocked"], "order-of-draw")
	assert_eq(snapshot["objective"]["kind"], "centrifuge")


func test_clsi_sequence_has_no_penalty():
	var engine := _started()
	_receive_order1(engine)
	assert_eq(engine.metrics()["accuracy"], 100)


func test_rejected_mismatch_allows_partial_order_completion():
	var engine := _started()
	_receive_order3(engine, false)
	assert_eq_deep(engine.load_analyzer("HEMA"), {"ok": true})
	assert_eq_deep(engine.run_analyzer("HEMA"), {"ok": true})
	assert_eq_deep(engine.release_test("CBC"), {"ok": true})
	assert_false(engine.release_test("BMP")["ok"])
	assert_eq_deep(engine.request_recollect("BMP", "label_mismatch"), {"ok": true})
	assert_eq_deep(engine.close_order(), {"ok": true})
	var snapshot := engine.get_snapshot()
	assert_eq(snapshot["status"], "complete")
	assert_eq(snapshot["objective"]["kind"], "complete")
	assert_eq_deep(snapshot["orderSummaries"][2]["recollect"], ["BMP"])
	assert_eq_deep(snapshot["orderSummaries"][2]["released"], ["CBC"])
	assert_true(snapshot["orderSummaries"][2]["closed"])


func test_accepted_mismatch_can_be_rejected_at_report():
	var engine := _started()
	_receive_order3(engine, true)
	assert_eq(engine.get_objective()["kind"], "reject")
	assert_eq_deep(engine.load_analyzer("HEMA"), {"ok": true})
	assert_eq_deep(engine.run_analyzer("HEMA"), {"ok": true})
	assert_true(engine.release_test("CBC")["ok"])
	assert_eq_deep(engine.request_recollect("BMP"), {"ok": true})
	assert_true(_test_state(engine, "BMP")["rejected"])
	assert_true(_test_state(engine, "BMP")["recollect"])
	assert_eq_deep(engine.close_order(), {"ok": true})


func test_refuses_recollect_for_valid_specimen():
	var engine := _started()
	_receive_order1(engine)
	assert_eq_deep(engine.request_recollect("CBC"), {
		"ok": false, "reason": "The specimen is valid. Release the result instead."})


func test_aliquot_requires_centrifugation():
	var engine := _started()
	_receive_order1(engine)
	_pipette(engine)
	assert_false(engine.load_analyzer("CHEM")["ok"])
	assert_false(engine.get_snapshot()["activeOrder"]["specimens"][0]["aliquoted"])
	assert_eq(engine.get_objective()["kind"], "centrifuge")


func test_unbalanced_rotor_does_not_spin():
	var engine := _started()
	_receive_order1(engine)
	engine.centrifuge("BMP", {"balanced": false, "rpm": 3000, "minutes": 10, "success": false})
	assert_eq(engine.metrics()["accuracy"], 90)
	assert_false(engine.get_snapshot()["activeOrder"]["specimens"][0]["centrifuged"])


func test_wrong_spin_preset_does_not_spin():
	var engine := _started()
	_receive_order1(engine)
	engine.centrifuge("BMP", {"balanced": true, "rpm": 5000, "minutes": 5, "success": false})
	assert_eq(engine.get_snapshot()["penalties"][0]["code"], "wrong_spin_preset")
	assert_false(engine.get_snapshot()["activeOrder"]["specimens"][0]["centrifuged"])


func test_small_pipette_miss_accepts_cup():
	var engine := _started()
	_receive_order1(engine)
	_spin(engine)
	_pipette(engine, 470)
	assert_eq(engine.metrics()["accuracy"], 95)
	assert_true(engine.get_snapshot()["activeOrder"]["specimens"][0]["aliquoted"])


func test_large_pipette_miss_can_be_retried():
	var engine := _started()
	_receive_order1(engine)
	_spin(engine)
	_pipette(engine, 300)
	assert_false(engine.get_snapshot()["activeOrder"]["specimens"][0]["aliquoted"])
	_pipette(engine)
	assert_true(engine.get_snapshot()["activeOrder"]["specimens"][0]["aliquoted"])
	assert_eq(engine.metrics()["accuracy"], 92)


func test_contaminated_aliquot_is_discarded_with_an_integrity_penalty():
	var engine := _started()
	_receive_order1(engine)
	_spin(engine)
	engine.aliquot("BMP", {"volumeUl": 500, "contaminated": true, "flags": ["gel"]})
	var snapshot := engine.get_snapshot()
	assert_false(snapshot["activeOrder"]["specimens"][0]["aliquoted"])
	assert_eq(snapshot["penalties"].back()["code"], "aliquot_contaminated")
	assert_eq(snapshot["metrics"]["integrity"], 90)
	assert_eq(snapshot["aliquots"][0]["accepted"], false)
	assert_eq(snapshot["aliquots"][0]["attempt"], 1)


func test_excludes_paused_milliseconds_from_order_tat():
	var clock := {"now": 0}
	var engine := _started({"clock": func() -> int: return clock["now"]})
	_process_order1(engine)
	clock["now"] = 100000
	engine.pause_timer()
	clock["now"] = 130000
	assert_eq(engine.get_snapshot()["elapsedSec"], 100)
	clock["now"] = 160000
	engine.resume_timer()
	engine.report_critical("BMP", "K")
	engine.release_test("BMP")
	engine.release_test("CBC")
	assert_eq_deep(engine.close_order(), {"ok": true})
	assert_eq(engine.get_snapshot()["orderSummaries"][0]["tatSec"], 100)


func test_happy_path_objective_sequence():
	var engine := _started()
	var kinds: Array = [engine.get_objective()["kind"]]
	engine.receive_next_order()
	kinds.append(engine.get_objective()["kind"])
	_accession_first(engine)
	kinds.append(engine.get_objective()["kind"])
	_spin(engine)
	kinds.append(engine.get_objective()["kind"])
	_pipette(engine)
	kinds.append(engine.get_objective()["kind"])
	for analyzer in ["CHEM", "HEMA"]:
		engine.load_analyzer(analyzer)
		kinds.append(engine.get_objective()["kind"])
		engine.run_analyzer(analyzer)
		kinds.append(engine.get_objective()["kind"])
	engine.review_order()
	kinds.append(engine.get_objective()["kind"])
	engine.report_critical("BMP", "K")
	kinds.append(engine.get_objective()["kind"])
	engine.release_test("BMP")
	kinds.append(engine.get_objective()["kind"])
	engine.release_test("CBC")
	kinds.append(engine.get_objective()["kind"])
	assert_eq_deep(kinds, ["receive", "accession", "centrifuge", "aliquot", "load", "run",
		"load", "run", "review", "review", "release", "release", "close"])


func test_snapshot_dictionary_fields_and_copies_are_consumer_safe():
	var engine := _started()
	_process_order1(engine)
	engine.set_test_comment("BMP", "Called ward")
	var snapshot := engine.get_snapshot()
	var expected_snapshot_keys := ["status", "qc", "qcComplete", "activeOrder", "objective",
		"metrics", "orderSummaries", "journalUnlocked", "ordersRemaining", "orderIndex",
		"elapsedSec", "paused", "penalties", "aliquots"]
	assert_eq(snapshot.size(), expected_snapshot_keys.size())
	assert_true(snapshot.has_all(expected_snapshot_keys))
	var order: Dictionary = snapshot["activeOrder"]
	var expected_order_keys: Array = ["id", "patient", "priority", "tests", "closed",
		"started", "tatSec", "specimens", "testStates"]
	if Shift01.SHIFT["orders"][0].has("note"):
		expected_order_keys.append("note")
	assert_eq(order.size(), expected_order_keys.size())
	assert_true(order.has_all(expected_order_keys))
	assert_false(order["specimens"][0].has("reason"))
	var state: Dictionary = order["testStates"][0]
	var expected_state_keys := ["test", "specimenId", "results", "criticals",
		"criticalReported", "released", "recollect", "rejected", "comment"]
	assert_eq(state.size(), expected_state_keys.size())
	assert_true(state.has_all(expected_state_keys))
	assert_eq(state["comment"], "Called ward")
	assert_eq_deep(state["criticals"], ["K"])
	snapshot["qc"]["CHEM"]["cleared"] = false
	order["patient"]["name"] = "Changed"
	order["tests"].clear()
	order["specimens"][0]["label"].clear()
	state["results"]["K"] = 0
	state["criticalReported"].append("K")
	snapshot["journalUnlocked"].clear()
	var fresh := engine.get_snapshot()
	assert_true(fresh["qcComplete"])
	assert_ne(fresh["activeOrder"]["patient"]["name"], "Changed")
	assert_eq(fresh["activeOrder"]["tests"].size(), 2)
	assert_false(fresh["activeOrder"]["specimens"][0]["label"].is_empty())
	assert_ne(_test_state(engine, "BMP")["results"]["K"], 0)
	assert_eq_deep(_test_state(engine, "BMP")["criticalReported"], [])
	assert_has(fresh["journalUnlocked"], "bmp")
	assert_eq_deep(engine.metrics(), fresh["metrics"])
	assert_eq_deep(engine.get_def(), Shift01.SHIFT)
	assert_eq_deep(engine.active_order_def(), Shift01.SHIFT["orders"][0])


func test_penalty_deduplication_and_journal_save_integration():
	var path := "user://engine_journal_%s.json" % get_instance_id()
	DirAccess.remove_absolute(path)
	var save := SaveStore.new(path)
	var engine := _started({"save": save, "clock": func() -> int: return 5000})
	engine.start_shift()
	assert_eq_deep(SaveStore.new(path).journal(), ["order-of-draw", "ca-law", "preanalytical", "pipetting", "qc"])
	engine.complete_qc(ALL_CLEARED)
	engine.receive_next_order()
	for attempt in 3:
		engine.apply_penalty("wrong_order_of_draw", "Custom message")
	var penalties: Array = engine.get_snapshot()["penalties"]
	assert_eq(penalties.size(), 1)
	assert_eq_deep(penalties[0], {"code": "wrong_order_of_draw", "message": "Custom message",
		"orderId": Shift01.SHIFT["orders"][0]["id"], "at": 5000})
	_accession_first(engine)
	_spin(engine)
	_pipette(engine)
	engine.load_analyzer("CHEM")
	engine.run_analyzer("CHEM")
	assert_eq_deep(SaveStore.new(path).journal(), ["order-of-draw", "ca-law", "preanalytical", "pipetting", "qc", "bmp"])
	DirAccess.remove_absolute(path)


func test_duplicate_decisions_and_critical_callbacks_are_idempotent():
	var engine := _started()
	_process_order1(engine)
	engine.accession({"decisions": [{"specimenId": "SPC-1001A", "accepted": false}]})
	assert_false(engine.get_snapshot()["activeOrder"]["specimens"][0]["rejected"])
	engine.report_critical("BMP", "K")
	engine.report_critical("BMP", "K")
	engine.report_critical("BMP", "not-an-analyte")
	assert_eq_deep(_test_state(engine, "BMP")["criticalReported"], ["K"])
	assert_false(engine.load_analyzer("CHEM")["ok"])
	assert_false(engine.run_analyzer("CHEM")["ok"])


func test_pipette_tolerance_boundaries_follow_volume_not_success_flag():
	for volume in [475, 525, 450, 550, 449, 551]:
		var engine := _started()
		_receive_order1(engine)
		_spin(engine)
		engine.aliquot("BMP", {"volumeUl": volume, "attempts": 1, "success": false})
		var difference := absi(volume - 500)
		assert_eq(engine.get_snapshot()["activeOrder"]["specimens"][0]["aliquoted"], difference <= 50)
		assert_eq(engine.get_snapshot()["penalties"].size(), 0 if difference <= 25 else 1)


func test_optional_undefined_snapshot_fields_are_omitted():
	var shift: Dictionary = Shift01.SHIFT.duplicate(true)
	shift["orders"][0].erase("note")
	var engine := ShiftEngine.new(shift, TestDefs.TESTS)
	engine.start_shift()
	engine.complete_qc(ALL_CLEARED)
	engine.receive_next_order()
	assert_false(engine.get_snapshot()["activeOrder"].has("note"))
	assert_false(engine.get_snapshot()["activeOrder"]["specimens"][0].has("reason"))
	engine.accession({"decisions": [{"specimenId": "SPC-1001A", "accepted": false}]})
	assert_eq(engine.get_snapshot()["activeOrder"]["specimens"][0]["reason"], "wrong_tube")
