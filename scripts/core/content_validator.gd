extends RefCounted
class_name ContentValidator
## Direct port of src/game/content/validate.ts.
## Returns the first thrown message, or "" for a valid shift.

const TUBES := ["GOLD_SST", "LAVENDER_EDTA", "LIGHT_BLUE_CITRATE"]

static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)

static func _check_range(where: String, reference: Dictionary) -> String:
	if not _finite(reference.get("low")) or not _finite(reference.get("high")):
		return where + ": reference range is not finite"
	if reference["low"] >= reference["high"]:
		return where + ": reference low must be below high"
	return ""

static func _check_analyte(where: String, analyte: Dictionary) -> String:
	if not analyte.get("key"):
		return where + ": analyte has no key"
	var location := where + "." + str(analyte["key"])
	if not analyte.get("name"):
		return location + ": analyte has no name"
	if not analyte.get("unit"):
		return location + ": analyte has no unit"
	var reference: Dictionary = analyte["ref"]
	var error: String
	if reference.has("female"):
		error = _check_range(location + ".female", reference["female"])
		if not error.is_empty():
			return error
		error = _check_range(location + ".male", reference["male"])
	else:
		error = _check_range(location, reference)
	if not error.is_empty():
		return error
	for threshold in ["criticalLow", "criticalHigh"]:
		if analyte.has(threshold) and not _finite(analyte[threshold]):
			return location + ": " + threshold + " is not finite"
	if analyte.has("criticalLow") and analyte.has("criticalHigh") and analyte["criticalLow"] >= analyte["criticalHigh"]:
		return location + ": critical thresholds are inverted"
	var low_ref: float
	var high_ref: float
	if reference.has("female"):
		low_ref = minf(reference["female"]["low"], reference["male"]["low"])
		high_ref = maxf(reference["female"]["high"], reference["male"]["high"])
	else:
		low_ref = reference["low"]
		high_ref = reference["high"]
	if analyte.has("criticalLow") and analyte["criticalLow"] > low_ref:
		return location + ": criticalLow overlaps the reference range"
	if analyte.has("criticalHigh") and analyte["criticalHigh"] < high_ref:
		return location + ": criticalHigh overlaps the reference range"
	return ""

static func validate_shift(shift: Dictionary, tests: Dictionary = TestDefs.TESTS) -> String:
	var error := _validate_shift(shift, tests)
	return "" if error.is_empty() else "Invalid shift: " + error

static func _validate_shift(shift: Dictionary, tests: Dictionary) -> String:
	if shift["orders"].is_empty():
		return "shift has no orders"
	for test: Dictionary in tests.values():
		var where := "test " + str(test["code"])
		if not TUBES.has(test["tube"]):
			return where + ": unknown tube " + str(test["tube"])
		if not _finite(test.get("minFillMl")) or test["minFillMl"] <= 0:
			return where + ": minFillMl must be positive"
		if test.get("centrifuge", false) and (not _finite(test.get("centrifugeMinutes")) or test["centrifugeMinutes"] <= 0):
			return where + ": centrifugeMinutes must be positive"
		if test["analytes"].is_empty():
			return where + ": has no analytes"
		for analyte: Dictionary in test["analytes"]:
			var error := _check_analyte(where, analyte)
			if not error.is_empty():
				return error
		Rules.ref_for(test["analytes"][0], "F")
		Rules.ref_for(test["analytes"][0], "M")
	var order_ids := {}
	for order: Dictionary in shift["orders"]:
		var order_id: String = order["id"]
		var where := "order " + order_id
		if order_ids.has(order_id):
			return "duplicate order id " + order_id
		order_ids[order_id] = true
		if order["tests"].is_empty():
			return where + ": has no tests"
		var seen_tests := {}
		for test: String in order["tests"]:
			if seen_tests.has(test):
				return where + ": duplicate test " + test
			seen_tests[test] = true
			if not tests.has(test):
				return where + ": test " + test + " has no definition"
			var specimen_count := 0
			for specimen: Dictionary in order["specimens"]:
				if specimen["test"] == test:
					specimen_count += 1
			if specimen_count != 1:
				return where + ": test " + test + " must have exactly one specimen"
		var specimen_ids := {}
		for specimen: Dictionary in order["specimens"]:
			var specimen_id: String = specimen["id"]
			var specimen_where := where + ": specimen " + specimen_id
			if specimen_ids.has(specimen_id):
				return where + ": duplicate specimen " + specimen_id
			specimen_ids[specimen_id] = true
			var test: String = specimen["test"]
			if not order["tests"].has(test):
				return specimen_where + " test " + test + " is not in the order"
			if not tests.has(test):
				return specimen_where + " has no test definition"
			var definition: Dictionary = tests[test]
			if specimen["tube"] != definition["tube"]:
				return specimen_where + " tube does not match " + test
			if not _finite(specimen.get("fillMl")) or specimen["fillMl"] <= 0:
				return specimen_where + " fill must be positive"
			var label: Dictionary = specimen["label"]
			var patient: Dictionary = order["patient"]
			var label_matches: bool = label["name"] == patient["name"] and label["dob"] == patient["dob"] and label["mrn"] == patient["mrn"]
			var mismatch: bool = specimen.get("labelMismatch") == true
			if mismatch and label_matches:
				return specimen_where + " is flagged as a mismatch but the label matches"
			if not mismatch and not label_matches:
				return specimen_where + " label differs from the patient but is not flagged"
			var expected_rejection: bool = mismatch or specimen["fillMl"] < definition["minFillMl"]
			var results: Variant = order["results"].get(test)
			if not expected_rejection and results == null:
				return where + ": test " + test + " has no results"
			if results != null:
				for key: String in results:
					var known := false
					for analyte: Dictionary in definition["analytes"]:
						if analyte["key"] == key:
							known = true
							break
					if not known:
						return where + ": unknown analyte " + key + " for " + test
					if not _finite(results[key]):
						return where + ": analyte " + key + " for " + test + " is not finite"
	if shift["qc"].is_empty():
		return "shift has no QC definitions"
	var analyzers := {}
	for qc: Dictionary in shift["qc"]:
		var analyzer: String = qc["analyzer"]
		var where := "QC " + analyzer
		if analyzers.has(analyzer):
			return "QC analyzer " + analyzer + " is duplicated"
		analyzers[analyzer] = true
		if qc["levels"].is_empty():
			return where + ": has no levels"
		for level: Dictionary in qc["levels"]:
			if not _finite(level.get("sd")):
				return where + ": level " + str(level["level"]) + " SD is not finite"
		if qc.get("fail") != null:
			if qc.get("repeat") == null:
				return where + ": a failing level has no repeat"
			if not _has_level(qc["levels"], qc["fail"]["level"]):
				return where + ": failing level is not defined"
		if qc.get("repeat") != null:
			if not _has_level(qc["levels"], qc["repeat"]["level"]):
				return where + ": repeat level is not defined"
			if not _finite(qc["repeat"].get("sd")):
				return where + ": repeat SD is not finite"
	if shift["quiz"].is_empty():
		return "shift has no quiz questions"
	var quiz_ids := {}
	for question: Dictionary in shift["quiz"]:
		var question_id: String = question["id"]
		var where := "quiz question " + question_id
		if quiz_ids.has(question_id):
			return where + " is duplicated"
		quiz_ids[question_id] = true
		if not question.get("prompt"):
			return where + " has no prompt"
		if question["options"].size() != 3:
			return where + " must have exactly three options"
		var correct := 0
		for option: Dictionary in question["options"]:
			if option.get("correct", false):
				correct += 1
		if correct != 1:
			return where + " must have exactly one correct option"
		for option: Dictionary in question["options"]:
			if not option.get("text") or not option.get("explanation"):
				return where + " has an incomplete option"
	return ""

static func _has_level(levels: Array, expected: Variant) -> bool:
	for level: Dictionary in levels:
		if level["level"] == expected:
			return true
	return false
