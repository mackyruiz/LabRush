extends RefCounted
class_name PlacementRules
## Single authority for "can this item go here / be picked up".
## Item: {kind: "rack"|"tube"|"cup"|"balance", orderId, specimenId, test}
## ctx: {decided, accessionStarted, rackAtAccession, rotorHasSample, spinning, occupied}

const TEST_LABEL := {"BMP": "BMP", "CBC": "CBC", "PT_INR": "PT/INR"}


static func _ok() -> Dictionary:
	return {"ok": true}


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _order(snap: Dictionary) -> Dictionary:
	var order = snap.get("activeOrder")
	return order if order != null else {}


static func spec(snap: Dictionary, specimen_id: String) -> Dictionary:
	for s in _order(snap).get("specimens", []):
		if s["id"] == specimen_id:
			return s
	return {}


static func _test_state(snap: Dictionary, test: String) -> Dictionary:
	for t in _order(snap).get("testStates", []):
		if t["test"] == test:
			return t
	return {}


static func _test_of(item: Dictionary, s: Dictionary) -> String:
	if item.has("test") and String(item["test"]) != "":
		return item["test"]
	return s.get("test", "")


static func can_place(slot_kind: String, slot_arg: String, item: Dictionary, snap: Dictionary, ctx: Dictionary) -> Dictionary:
	if ctx.get("occupied", false):
		return _no("That spot is taken.")
	var kind: String = item.get("kind", "")
	match slot_kind:
		"receiving":
			if kind != "rack":
				return _no("Only the specimen rack goes on the receiving counter.")
		"accession_rack":
			if kind != "rack":
				return _no("Only the specimen rack goes here.")
			if item.get("orderId", "") != _order(snap).get("id", ""):
				return _no("That rack is not the active order.")
		"rack_slot":
			if kind != "tube" or item.get("specimenId", "") != slot_arg:
				return _no("That rack position belongs to another tube.")
		"scanner":
			if kind != "tube":
				return _no("Only specimen tubes go on the scanner.")
			var all_done := true
			for s in _order(snap).get("specimens", []):
				if s["status"] == "collected":
					all_done = false
					break
			if all_done:
				return _no("This rack is already accessioned.")
			if ctx.get("decided", []).has(item.get("specimenId", "")):
				return _no("Already scanned. Scan the next tube.")
		"rotor":
			if kind == "rack" or kind == "cup":
				return _no("Only tubes go in the rotor.")
			if ctx.get("spinning", false):
				return _no("Wait for the spin to finish.")
			if kind != "balance":
				var s := spec(snap, item.get("specimenId", ""))
				if s.get("status", "") == "collected":
					return _no("Accession this tube first.")
				var test := _test_of(item, s)
				if not TestDefs.TESTS[test]["centrifuge"]:
					return _no("Do not centrifuge the %s for %s. Load it straight on %s." % [
						Rules.tube_short(TestDefs.TESTS[test]["tube"]), TEST_LABEL[test], Rules.analyzer_for(test)])
				if s.get("centrifuged", false):
					return _no("Already centrifuged. Take it to the aliquot bench.")
				if ctx.get("rotorHasSample", false):
					return _no("One sample per run. Spin it with the balance tube.")
		"balance_home":
			if kind != "balance":
				return _no("Only the balance tube goes here.")
		"centrifuge_tray":
			if kind != "tube":
				return _no("Only tubes go in the tray.")
		"aliquot_holder":
			if kind != "tube":
				return _no("Place a spun tube in the holder.")
			var s := spec(snap, item.get("specimenId", ""))
			if s.get("status", "") == "collected":
				return _no("Accession this tube first.")
			var test := _test_of(item, s)
			var def: Dictionary = TestDefs.TESTS[test]
			if not def["aliquot"]:
				return _no("%s needs no aliquot. Load the %s straight on %s." % [
					TEST_LABEL[test], Rules.tube_short(def["tube"]), Rules.analyzer_for(test)])
			if def["centrifuge"] and not s.get("centrifuged", false):
				return _no("Centrifuge the %s before aliquoting." % Rules.tube_short(def["tube"]))
		"aliquot_cup":
			if kind != "cup":
				return _no("Only the sample cup goes here.")
		"analyzer_port":
			if kind == "rack":
				return _no("Take the tubes out of the rack first.")
			if kind == "balance":
				return _no("The balance tube stays at the centrifuge.")
			var s := spec(snap, item.get("specimenId", ""))
			if s.get("status", "") == "collected":
				return _no("Accession this tube first.")
			var test := _test_of(item, s)
			var correct := Rules.analyzer_for(test)
			if correct != slot_arg:
				return _no("%s does not run %s. %s goes on %s." % [slot_arg, TEST_LABEL[test], TEST_LABEL[test], correct])
		"reject_tray":
			return _no("Rejected tubes are placed here automatically.")
	return _ok()


static func can_pick(item: Dictionary, snap: Dictionary, ctx: Dictionary) -> Dictionary:
	var kind: String = item.get("kind", "")
	match kind:
		"rack":
			var specimens: Array = _order(snap).get("specimens", [])
			var accessioned := not specimens.is_empty()
			for s in specimens:
				if s["status"] == "collected":
					accessioned = false
					break
			if accessioned:
				return _no("The rack stays at accession. Take tubes out one at a time.")
			if ctx.get("rackAtAccession", false) and ctx.get("accessionStarted", false):
				return _no("Finish accessioning this rack first.")
		"tube", "cup":
			var s := spec(snap, item.get("specimenId", ""))
			if kind == "tube" and s.get("rejected", false):
				var ts := _test_state(snap, _test_of(item, s))
				if ts.get("recollect", false):
					return _no("Rejected — recollect requested.")
				return _no("Rejected — request a recollect at the report station.")
			if s.get("loaded", false):
				return _no("Loaded on %s. Press RUN." % Rules.analyzer_for(_test_of(item, s)))
			if kind == "tube" and ctx.get("spinning", false):
				return _no("Wait for the spin to finish.")
		"balance":
			if ctx.get("spinning", false):
				return _no("Wait for the spin to finish.")
	return _ok()
