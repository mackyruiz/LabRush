extends RefCounted
class_name ShiftEngine
## Progression authority ported directly from src/game/state/ShiftEngine.ts.
## Public methods are snake_case; all snapshot fields retain the TS spelling.

signal changed(snapshot: Dictionary)

const TEST_LABEL := {"BMP": "BMP", "CBC": "CBC", "PT_INR": "PT/INR"}
const ANALYZER_ITEM := {"BMP": "serum cup", "CBC": "lavender tube", "PT_INR": "plasma cup"}
const TEST_FLUID := {"BMP": "serum", "CBC": "whole blood", "PT_INR": "plasma"}
const JOURNAL_FOR_TEST := {"BMP": "bmp", "CBC": "cbc", "PT_INR": "pt-inr"}
const ANALYZER_IDS := ["CHEM", "HEMA", "COAG"]

var _def: Dictionary
var _tests: Dictionary
var _clock: Callable
var _save
var _status := "idle"
var _qc := {"CHEM": {"cleared": false}, "HEMA": {"cleared": false}, "COAG": {"cleared": false}}
var _orders: Array = []
var _active_order_id = null
var _order_index := 0
var _penalties: Array = []
var _aliquots: Array = []
var _penalty_count := {}
var _journal: Array = []
var _paused := false
var _paused_at := 0


func _init(shift: Dictionary, tests: Dictionary, options: Dictionary = {}) -> void:
	_def = shift
	_tests = tests
	_clock = options.get("clock", func() -> int: return int(Time.get_unix_time_from_system() * 1000.0))
	_save = options.get("save", null)
	for definition in shift["orders"]:
		var specimens: Array = []
		for specimen in definition["specimens"]:
			specimens.append({
				"def": specimen, "decided": false, "accepted": false, "rejected": false,
				"reason": null, "centrifuged": false, "aliquoted": false,
				"loaded": false, "analyzed": false,
			})
		var runtimes: Array = []
		for test in definition["tests"]:
			var specimen_id := ""
			for specimen in definition["specimens"]:
				if specimen["test"] == test:
					specimen_id = specimen["id"]
					break
			runtimes.append({
				"test": test, "specimenId": specimen_id, "results": null,
				"criticalReported": [], "released": false, "recollect": false, "comment": null,
			})
		_orders.append({
			"def": definition, "specimens": specimens, "tests": runtimes,
			"accessioned": false, "reviewed": false, "closed": false,
			"startedAt": null, "endedAt": null, "pausedMs": 0, "tatSec": null,
		})


func _now() -> int:
	return int(_clock.call())


func pause_timer() -> void:
	if _paused:
		return
	_paused = true
	_paused_at = _now()
	_emit()


func resume_timer() -> void:
	if not _paused:
		return
	var delta := maxi(0, _now() - _paused_at)
	var order = _active()
	if order != null and not order["closed"]:
		order["pausedMs"] += delta
	_paused = false
	_emit()


func is_paused() -> bool:
	return _paused


func start_shift() -> void:
	_status = "qc"
	_unlock(["order-of-draw", "ca-law", "preanalytical", "pipetting"])
	_emit()


func complete_qc(result: Dictionary) -> void:
	for analyzer in ANALYZER_IDS:
		_qc[analyzer]["cleared"] = result["cleared"].get(analyzer, false) == true
	if _qc_complete():
		_status = "active"
		_unlock(["qc"])
	_emit()


func receive_next_order() -> void:
	if _status != "active" or _active_order_id != null or _order_index >= _orders.size():
		return
	var order: Dictionary = _orders[_order_index]
	order["startedAt"] = _now()
	_active_order_id = order["def"]["id"]
	_order_index += 1
	_emit()


func accession(result: Dictionary) -> void:
	var order = _active()
	if order == null or order["closed"]:
		return
	for decision in result["decisions"]:
		var specimen = _specimen_by_id(order, decision["specimenId"])
		if specimen == null or specimen["decided"]:
			continue
		specimen["decided"] = true
		if decision["accepted"]:
			specimen["accepted"] = true
			if specimen["def"].get("labelMismatch", false):
				_penalize("accept_label_mismatch", null, order["def"]["id"])
		else:
			specimen["rejected"] = true
			var reason = decision.get("reason")
			specimen["reason"] = reason if reason != null else (
				"label_mismatch" if specimen["def"].get("labelMismatch", false) else "wrong_tube")
			if not specimen["def"].get("labelMismatch", false):
				_penalize("reject_valid_specimen", null, order["def"]["id"])
	if order["def"]["specimens"].size() >= 2 and result.get("orderOfDraw") != null:
		var tubes: Array = []
		for specimen in order["def"]["specimens"]:
			tubes.append(specimen["tube"])
		if result["orderOfDraw"] != Rules.correct_order_of_draw(tubes):
			_penalize("wrong_order_of_draw", null, order["def"]["id"])
			_unlock(["order-of-draw"])
	order["accessioned"] = true
	for specimen in order["specimens"]:
		if not specimen["decided"]:
			order["accessioned"] = false
			break
	_emit()


func centrifuge(test: String, result: Dictionary) -> void:
	var order = _active()
	var runtime = _test_runtime(order, test)
	var definition = _tests.get(test)
	if order == null or runtime == null or definition == null:
		return
	var specimen = _specimen_for(order, runtime)
	if specimen == null or not specimen["accepted"] or specimen["rejected"] or not definition["centrifuge"]:
		return
	if not result["balanced"]:
		_penalize("unbalanced_rotor", null, order["def"]["id"])
		return
	if result["rpm"] != 3000 or result["minutes"] != definition["centrifugeMinutes"]:
		_penalize("wrong_spin_preset", null, order["def"]["id"])
		return
	if not result["success"]:
		return
	specimen["centrifuged"] = true
	_emit()


func aliquot(test: String, result: Dictionary) -> void:
	var order = _active()
	var runtime = _test_runtime(order, test)
	var definition = _tests.get(test)
	if order == null or runtime == null or definition == null:
		return
	var specimen = _specimen_for(order, runtime)
	if specimen == null or not specimen["accepted"] or specimen["rejected"] or not definition["aliquot"]:
		return
	if definition["centrifuge"] and not specimen["centrifuged"]:
		return
	var difference := absf(float(result["volumeUl"]) - 500.0)
	var contaminated: bool = result.get("contaminated", false)
	var order_id: String = order["def"]["id"]
	var attempt := 1
	for entry in _aliquots:
		if entry["orderId"] == order_id and entry["test"] == test:
			attempt += 1
	_aliquots.append({"orderId": order_id, "test": test, "volumeUl": roundi(float(result["volumeUl"])),
		"attempt": attempt, "flags": Array(result.get("flags", [])).duplicate(), "accepted": not contaminated and difference <= 50})
	if contaminated:
		_penalize("aliquot_contaminated", null, order_id)
		_emit()
		return
	if difference <= 25:
		specimen["aliquoted"] = true
	elif difference <= 50:
		specimen["aliquoted"] = true
		_penalize("pipette_miss_small", null, order["def"]["id"])
	else:
		_penalize("pipette_miss_large", null, order["def"]["id"])
	_emit()


func load_analyzer(analyzer: String) -> Dictionary:
	return _analyzer_action(analyzer, false)


func run_analyzer(analyzer: String) -> Dictionary:
	return _analyzer_action(analyzer, true)


func _analyzer_action(analyzer: String, run: bool) -> Dictionary:
	if not _qc[analyzer]["cleared"]:
		return _fail("Run morning QC first.")
	var order = _active()
	if order == null:
		return _fail("No active order. Receive a sample first.")
	var runtime = null
	for candidate in order["tests"]:
		if Rules.analyzer_for(candidate["test"]) == analyzer:
			runtime = candidate
			break
	if runtime == null:
		return _fail("The %s analyzer does not run a test in this order." % analyzer)
	var specimen = _specimen_for(order, runtime)
	if specimen == null:
		return _fail("No specimen is linked to this test.")
	if runtime["released"] or runtime["recollect"]:
		return _fail("This test is already complete.")
	if runtime["results"] != null:
		return _fail("This test has already been analyzed.")
	if specimen["rejected"]:
		return _fail("The specimen was rejected. Request a recollect.")
	if specimen["def"].get("labelMismatch", false) and specimen["accepted"]:
		return _fail("Label mismatch unresolved: reject the specimen and request a recollect.")
	if run:
		if not specimen["loaded"]:
			return _fail("Load the sample on %s first." % analyzer)
		var results = order["def"]["results"].get(runtime["test"])
		if results == null:
			return _fail("No validated result is configured for this sample.")
		runtime["results"] = results.duplicate()
		specimen["analyzed"] = true
		_unlock([JOURNAL_FOR_TEST[runtime["test"]]])
	else:
		var definition: Dictionary = _tests[runtime["test"]]
		if definition["centrifuge"] and not specimen["centrifuged"]:
			return _fail("Centrifuge the %s before loading it." % Rules.tube_short(specimen["def"]["tube"]))
		if definition["aliquot"] and not specimen["aliquoted"]:
			return _fail("Aliquot 500 µL of %s into a sample cup first." % TEST_FLUID[runtime["test"]])
		specimen["loaded"] = true
	_emit()
	return {"ok": true}


func review_order() -> void:
	var order = _active()
	if order == null:
		return
	order["reviewed"] = true
	_emit()


func set_test_comment(test: String, comment: String) -> void:
	var runtime = _test_runtime(_active(), test)
	if runtime == null:
		return
	runtime["comment"] = comment
	_emit()


func report_critical(test: String, analyte: String) -> void:
	var order = _active()
	var runtime = _test_runtime(order, test)
	if runtime == null or runtime["results"] == null:
		return
	var definition = _analyte_def(_tests[test], analyte)
	if definition == null or not runtime["results"].has(analyte):
		return
	if Rules.flag_for(definition, runtime["results"][analyte], order["def"]["patient"]["sex"]) != "C":
		return
	if not runtime["criticalReported"].has(analyte):
		runtime["criticalReported"].append(analyte)
		_unlock(["critical-values"])
		_emit()


func release_test(test: String) -> Dictionary:
	var order = _active()
	if order == null:
		return _fail("No active order.")
	var runtime = _test_runtime(order, test)
	if runtime == null:
		return _fail("That test is not part of this order.")
	var specimen = _specimen_for(order, runtime)
	if specimen == null:
		return _fail("No specimen is linked to this test.")
	if runtime["released"]:
		return _fail("This result is already released.")
	if runtime["recollect"]:
		return _fail("A recollect was requested for this test.")
	if specimen["rejected"]:
		return _fail("Specimen rejected. Request a recollect.")
	if runtime["results"] == null:
		return _fail("There is no result to release yet.")
	if specimen["def"].get("labelMismatch", false) and specimen["accepted"]:
		return _fail("Resolve the label mismatch before releasing.")
	if not _qc[_tests[test]["analyzer"]]["cleared"]:
		return _fail("QC is not cleared for this analyzer.")
	var unreported := _unreported_for(order, runtime)
	if not unreported.is_empty():
		return _fail("Report the critical %s before releasing." % " and ".join(unreported))
	runtime["released"] = true
	_emit()
	return {"ok": true}


func request_recollect(test: String, reason = null) -> Dictionary:
	var order = _active()
	if order == null:
		return _fail("No active order.")
	var runtime = _test_runtime(order, test)
	if runtime == null:
		return _fail("That test is not part of this order.")
	var specimen = _specimen_for(order, runtime)
	if specimen == null:
		return _fail("No specimen is linked to this test.")
	if runtime["recollect"]:
		return _fail("A recollect was already requested.")
	if specimen["rejected"]:
		runtime["recollect"] = true
		if reason:
			specimen["reason"] = reason
	elif specimen["def"].get("labelMismatch", false) and specimen["accepted"]:
		specimen["rejected"] = true
		specimen["accepted"] = false
		specimen["reason"] = reason if reason != null else "label_mismatch"
		runtime["recollect"] = true
	else:
		return _fail("The specimen is valid. Release the result instead.")
	_emit()
	return {"ok": true}


func close_order() -> Dictionary:
	var order = _active()
	if order == null:
		return _fail("No active order.")
	var unfinished: Array = []
	for runtime in order["tests"]:
		if not runtime["released"] and not runtime["recollect"]:
			unfinished.append(TEST_LABEL[runtime["test"]])
	if not unfinished.is_empty():
		return _fail("Release or request a recollect for %s first." % ", ".join(unfinished))
	for runtime in order["tests"]:
		var unreported := _unreported_for(order, runtime)
		if not unreported.is_empty():
			return _fail("Report the critical %s before closing." % " and ".join(unreported))
	order["closed"] = true
	order["endedAt"] = _now()
	order["tatSec"] = _tat_seconds(order)
	_active_order_id = null
	if _order_index >= _orders.size():
		_status = "complete"
	_emit()
	return {"ok": true}


func apply_penalty(code: String, message = null) -> void:
	_penalize(code, message, _active_order_id if _active_order_id != null else "shift")


func get_objective() -> Dictionary:
	if _status == "idle" or _status == "qc":
		var done := 0
		for analyzer in ANALYZER_IDS:
			if _qc[analyzer]["cleared"]:
				done += 1
		return {"kind": "qc", "station": "qc", "text":
			"Run morning QC and accept all three analyzers" if done == 0
			else "Finish morning QC (%d/3 analyzers cleared)" % done}
	var order = _active()
	if order == null:
		if _status == "complete":
			return {"kind": "complete", "station": "report", "text": "Shift complete — review your scorecard"}
		var text := "Receive the next sample at the receiving window"
		if _order_index < _orders.size():
			text = "Receive %s's samples at the receiving window" % _orders[_order_index]["def"]["patient"]["name"]
		return {"kind": "receive", "station": "receiving", "text": text}
	if not order["accessioned"]:
		var tubes: Array = []
		for specimen in order["def"]["specimens"]:
			var short := Rules.tube_short(specimen["tube"])
			if not tubes.has(short):
				tubes.append(short)
		var tube_list: String = tubes[0]
		if tubes.size() > 1:
			tube_list = "%s and %s" % [", ".join(tubes.slice(0, -1)), tubes[-1]]
		return _objective(order, "accession", "accession",
			"Accession %s's %s" % [order["def"]["patient"]["name"], tube_list])
	for specimen in order["specimens"]:
		if specimen["def"].get("labelMismatch", false) and specimen["accepted"] and not specimen["rejected"]:
			return _objective(order, "reject", "report",
				"Resolve the label mismatch: reject the specimen and request a recollect")
	for runtime in order["tests"]:
		var specimen = _specimen_for(order, runtime)
		if specimen == null or not specimen["accepted"] or specimen["rejected"]:
			continue
		var definition: Dictionary = _tests[runtime["test"]]
		if definition["centrifuge"] and not specimen["centrifuged"]:
			return _objective(order, "centrifuge", "centrifuge",
				"Balance and spin the %s (3,000 rpm × %s min)" %
				[Rules.tube_short(specimen["def"]["tube"]), Rules.fmt_num(definition["centrifugeMinutes"])])
		if definition["aliquot"] and not specimen["aliquoted"]:
			return _objective(order, "aliquot", "aliquot",
				"Pipette 500 µL %s into a sample cup" % TEST_FLUID[runtime["test"]])
	for runtime in order["tests"]:
		var specimen = _specimen_for(order, runtime)
		if specimen == null or not specimen["accepted"] or specimen["rejected"]:
			continue
		var test: String = runtime["test"]
		var analyzer := Rules.analyzer_for(test)
		if not specimen["loaded"]:
			return _objective(order, "load", analyzer.to_lower(),
				"Load the %s on %s" % [ANALYZER_ITEM[test], analyzer])
		if runtime["results"] == null:
			return _objective(order, "run", analyzer.to_lower(),
				"Run %s on %s" % [TEST_LABEL[test], analyzer])
	var labels: Array = []
	for runtime in order["tests"]:
		if runtime["results"] != null:
			labels.append(TEST_LABEL[runtime["test"]])
	if not labels.is_empty() and not order["reviewed"]:
		return _objective(order, "review", "report", "Review the %s results" % " and ".join(labels))
	var names: Array = []
	for runtime in order["tests"]:
		for key in _unreported_for(order, runtime):
			var analyte = _analyte_def(_tests[runtime["test"]], key)
			names.append(analyte["name"] if analyte != null else key)
	if not names.is_empty():
		return _objective(order, "review", "report",
			"Review results and call the critical %s" % " and ".join(names))
	var release: Array = []
	var recollect: Array = []
	for runtime in order["tests"]:
		if runtime["released"] or runtime["recollect"]:
			continue
		var specimen = _specimen_for(order, runtime)
		if specimen != null and not specimen["rejected"]:
			release.append(TEST_LABEL[runtime["test"]])
		else:
			recollect.append(TEST_LABEL[runtime["test"]])
	if not release.is_empty() or not recollect.is_empty():
		var parts: Array = []
		if not release.is_empty():
			parts.append("Release %s" % " and ".join(release))
		if not recollect.is_empty():
			parts.append("request a recollect for %s" % " and ".join(recollect))
		return _objective(order, "release", "report", ", then ".join(parts))
	return _objective(order, "close", "report", "Close the order at the report station")


func get_snapshot() -> Dictionary:
	var active = _active()
	var closed_tats: Array = []
	var summaries: Array = []
	for order in _orders:
		if order["closed"]:
			closed_tats.append(Scoring.tat_score(_tat_seconds(order)))
		if order["startedAt"] != null:
			summaries.append(_summary_for(order))
	var impacts: Array = []
	var penalties: Array = []
	for penalty in _penalties:
		var definition: Dictionary = Scoring.PENALTIES[penalty["code"]]
		impacts.append({"accuracy": definition["accuracy"], "integrity": definition["integrity"]})
		penalties.append(penalty.duplicate())
	return {
		"status": _status, "qc": _qc.duplicate(true), "qcComplete": _qc_complete(),
		"activeOrder": _order_view(active) if active != null else null,
		"objective": get_objective(), "metrics": Scoring.metrics_from(impacts, closed_tats),
		"orderSummaries": summaries, "journalUnlocked": _journal.duplicate(),
		"ordersRemaining": _orders.size() - _order_index, "orderIndex": _order_index,
		"elapsedSec": _tat_seconds(active) if active != null else 0,
		"paused": _paused, "penalties": penalties, "aliquots": _aliquots.duplicate(true),
	}


func get_def() -> Dictionary:
	return _def


func active_order_def() -> Variant:
	var order = _active()
	return order["def"] if order != null else null


func metrics() -> Dictionary:
	return get_snapshot()["metrics"]


func _active() -> Variant:
	if _active_order_id != null:
		for order in _orders:
			if order["def"]["id"] == _active_order_id:
				return order
	return null


func _test_runtime(order, test: String) -> Variant:
	if order != null:
		for runtime in order["tests"]:
			if runtime["test"] == test:
				return runtime
	return null


func _specimen_by_id(order: Dictionary, id: String) -> Variant:
	for specimen in order["specimens"]:
		if specimen["def"]["id"] == id:
			return specimen
	return null


func _specimen_for(order: Dictionary, runtime: Dictionary) -> Variant:
	return _specimen_by_id(order, runtime["specimenId"])


func _analyte_def(definition: Dictionary, key: String) -> Variant:
	for analyte in definition["analytes"]:
		if analyte["key"] == key:
			return analyte
	return null


func _qc_complete() -> bool:
	return _qc["CHEM"]["cleared"] and _qc["HEMA"]["cleared"] and _qc["COAG"]["cleared"]


func _objective(order: Dictionary, kind: String, station: String, text: String) -> Dictionary:
	return {"kind": kind, "station": station, "orderId": order["def"]["id"], "text": text}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _critical_keys(order: Dictionary, runtime: Dictionary) -> Array:
	var keys: Array = []
	if runtime["results"] != null:
		for key in runtime["results"]:
			var analyte = _analyte_def(_tests[runtime["test"]], key)
			if analyte != null and Rules.flag_for(
				analyte, runtime["results"][key], order["def"]["patient"]["sex"]) == "C":
				keys.append(key)
	return keys


func _unreported_for(order: Dictionary, runtime: Dictionary) -> Array:
	var keys := _critical_keys(order, runtime)
	for index in range(keys.size() - 1, -1, -1):
		if runtime["criticalReported"].has(keys[index]):
			keys.remove_at(index)
	return keys


func _tat_seconds(order: Dictionary) -> int:
	if order["startedAt"] == null:
		return 0
	var end: int = order["endedAt"] if order["endedAt"] != null else _now()
	var extra_pause := maxi(0, _now() - _paused_at) if _paused and not order["closed"] else 0
	var milliseconds: int = end - order["startedAt"] - order["pausedMs"] - extra_pause
	return maxi(0, int(floor(float(milliseconds) / 1000.0 + 0.5)))


func _order_view(order: Dictionary) -> Dictionary:
	var specimens: Array = []
	var states: Array = []
	for specimen in order["specimens"]:
		specimens.append(_specimen_view(specimen))
	for runtime in order["tests"]:
		states.append(_test_state_view(order, runtime))
	var view := {
		"id": order["def"]["id"], "patient": order["def"]["patient"].duplicate(),
		"priority": order["def"]["priority"], "tests": order["def"]["tests"].duplicate(),
		"closed": order["closed"], "started": order["startedAt"] != null,
		"tatSec": _tat_seconds(order) if order["closed"] else null,
		"specimens": specimens, "testStates": states,
	}
	if order["def"].has("note"):
		view["note"] = order["def"]["note"]
	return view


func _specimen_view(specimen: Dictionary) -> Dictionary:
	var status := "collected"
	if specimen["rejected"]:
		status = "rejected"
	elif specimen["analyzed"]:
		status = "analyzed"
	elif specimen["loaded"]:
		status = "loaded"
	elif specimen["aliquoted"]:
		status = "aliquoted"
	elif specimen["centrifuged"]:
		status = "centrifuged"
	elif specimen["accepted"]:
		status = "accessioned"
	var definition: Dictionary = specimen["def"]
	var view := {
		"id": definition["id"], "test": definition["test"], "tube": definition["tube"],
		"fillMl": definition["fillMl"], "label": definition["label"].duplicate(),
		"labelMismatch": definition.get("labelMismatch", false) == true,
		"status": status, "accessioned": specimen["accepted"], "rejected": specimen["rejected"],
		"centrifuged": specimen["centrifuged"], "aliquoted": specimen["aliquoted"],
		"loaded": specimen["loaded"], "analyzed": specimen["analyzed"],
	}
	if specimen["reason"] != null:
		view["reason"] = specimen["reason"]
	return view


func _test_state_view(order: Dictionary, runtime: Dictionary) -> Dictionary:
	var specimen = _specimen_for(order, runtime)
	return {
		"test": runtime["test"], "specimenId": runtime["specimenId"],
		"results": runtime["results"].duplicate() if runtime["results"] != null else null,
		"criticals": _critical_keys(order, runtime),
		"criticalReported": runtime["criticalReported"].duplicate(),
		"released": runtime["released"], "recollect": runtime["recollect"],
		"rejected": specimen["rejected"] if specimen != null else false, "comment": runtime["comment"],
	}


func _summary_for(order: Dictionary) -> Dictionary:
	var released: Array = []
	var recollect: Array = []
	for runtime in order["tests"]:
		if runtime["released"]:
			released.append(runtime["test"])
		if runtime["recollect"]:
			recollect.append(runtime["test"])
	return {
		"id": order["def"]["id"], "patient": order["def"]["patient"]["name"],
		"tests": order["def"]["tests"].duplicate(), "released": released, "recollect": recollect,
		"tatSec": _tat_seconds(order) if order["closed"] else null, "closed": order["closed"],
	}


func _unlock(ids: Array) -> void:
	var unlocked := false
	for id in ids:
		if not _journal.has(id):
			_journal.append(id)
			unlocked = true
	if unlocked and _save != null:
		_save.unlock_journal(ids)


func _penalize(code: String, message, order_id: String) -> void:
	var definition: Dictionary = Scoring.PENALTIES[code]
	var key := "%s:%s" % [order_id, code]
	var count: int = _penalty_count.get(key, 0)
	if count >= definition.get("maxPerOrder", 1):
		return
	_penalty_count[key] = count + 1
	_penalties.append({
		"code": code, "message": message if message != null else definition["message"],
		"orderId": order_id, "at": _now(),
	})
	_emit()


func _emit() -> void:
	# TS does not construct snapshots (or sample the clock) without subscribers.
	if changed.has_connections():
		changed.emit(get_snapshot())
