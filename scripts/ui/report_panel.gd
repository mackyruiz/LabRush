class_name ReportPanel extends VBoxContainer

signal order_closed

var active_test := ""
var _closed := false
var handle
var callback_panel: CallbackPanel
var _engine
var _order_id := ""

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	if _engine == null:
		_engine = Game.engine
	refresh()

func open(pc: LabPc = null) -> void:
	_engine = Game.engine
	_closed = false
	handle = Game.ui.open_panel("Report", self, [UiBits.button("Close", func(): Game.ui.close_panel(handle))], {"full": true, "pc": pc, "on_close": _on_closed})
	if not is_node_ready():
		return
	refresh()

func _on_closed() -> void:
	_closed = true
	if callback_panel != null:
		callback_panel.cancel()
		callback_panel = null

func refresh() -> void:
	if _closed:
		return
	UiBits.clear(self)
	if _engine == null:
		_engine = Game.engine
	if Game.engine != _engine:
		return
	var order = _engine.get_snapshot().get("activeOrder")
	if not order:
		add_child(UiBits.card("", "No active order. Receive a sample first."))
		return
	_order_id = order.id
	_engine.review_order()
	if active_test not in order.tests:
		active_test = str(order.tests[0]) if not order.tests.is_empty() else ""
	var tabs := UiBits.row()
	for test in order.tests:
		var state := _find(order.testStates, test)
		var suffix := " ✓" if state.get("released", false) else (" ⟳" if state.get("recollect", false) else "")
		tabs.add_child(UiBits.button(Copy.TEST_LABEL[test] + suffix, func(): select_test(test), "BtnPrimary" if test == active_test else "BtnGhost"))
	add_child(tabs)
	if not active_test.is_empty():
		_render_test(order, active_test)
	var pending: Array[String] = []
	for test in order.tests:
		var state := _find(order.testStates, test)
		if not state.is_empty() and not state.get("released", false) and not state.get("recollect", false):
			pending.append(Copy.TEST_LABEL[test])
	if not pending.is_empty():
		add_child(UiBits.text("Close unlocks after every test is released or a recollect is requested: %s." % ", ".join(pending)))
	var button := UiBits.button("Close order", close_order, "BtnPrimary")
	button.disabled = not pending.is_empty()
	add_child(button)

func select_test(test: String) -> void:
	active_test = test
	refresh()

func _valid() -> bool:
	if _closed or Game.engine != _engine:
		return false
	var order = _engine.get_snapshot().get("activeOrder")
	return order != null and not order.is_empty() and order.id == _order_id

func _find(items: Array, test: String) -> Dictionary:
	for item in items:
		if item.test == test:
			return item
	return {}

func _render_test(order: Dictionary, test: String) -> void:
	var state := _find(order.testStates, test)
	var specimen := _find(order.specimens, test)
	if state.is_empty() or specimen.is_empty():
		return
	if not state.get("results"):
		var why := "Specimen rejected. A recollect is required before this test can run." if specimen.rejected else ("Label mismatch unresolved. Reject the specimen and request a recollect — the analyzer will refuse it." if specimen.labelMismatch and specimen.accessioned else "No result yet. Accession, process, and run the sample first.")
		add_child(UiBits.card("", why))
		if state.recollect:
			add_child(UiBits.text("Recollect requested — notify the collecting location."))
		elif specimen.rejected or (specimen.labelMismatch and specimen.accessioned):
			add_child(UiBits.button("Reject and request recollect", func(): recollect(test), "BtnAmber"))
		return
	var table := GridContainer.new()
	table.columns = 5
	table.add_theme_constant_override("h_separation", 22)
	table.add_theme_constant_override("v_separation", 10)
	for title in ["ANALYTE", "RESULT", "UNITS", "REFERENCE", "FLAG"]:
		table.add_child(UiBits.text(title, "Muted"))
	for analyte in TestDefs.TESTS[test].analytes:
		if not state.results.has(analyte.key):
			continue
		var value = state.results[analyte.key]
		var flag: String = Rules.flag_for(analyte, value, order.patient.sex)
		var reference: Dictionary = Rules.ref_for(analyte, order.patient.sex)
		for cell in [analyte.name, Rules.fmt_num(value), analyte.unit, "%s–%s" % [Rules.fmt_num(reference.low), Rules.fmt_num(reference.high)], "Critical" if flag == "C" else flag]:
			var label := UiBits.text(cell, "Numeric")
			if flag == "C":
				label.add_theme_color_override("font_color", Color("ef476f"))
			elif cell == flag and not flag.is_empty():
				label.add_theme_color_override("font_color", Color("ffb703"))
			table.add_child(label)
	add_child(table)
	if state.get("comment"):
		add_child(UiBits.text("Comment: %s" % state.comment))
	if not state.criticals.is_empty():
		var names: Array[String] = []
		for key in state.criticals:
			if key in state.criticalReported:
				continue
			var name := str(key)
			for analyte in TestDefs.TESTS[test].analytes:
				if analyte.key == key:
					name = analyte.name
			names.append(name)
		if not names.is_empty():
			add_child(UiBits.card("", "Critical: %s. Call the provider before release." % ", ".join(names)))
			add_child(UiBits.button("Call provider · %s" % Copy.TEST_LABEL[test], func(): open_callback(test), "BtnDanger"))
		else:
			add_child(UiBits.text("Critical reported    YES"))
	if test == "CBC" and order.id == "ORD-1001" and not state.released and not state.get("comment"):
		add_child(UiBits.text("Optional: review the smear at the microscope.", "Muted"))
	if state.released:
		add_child(UiBits.text("%s    Released" % Copy.TEST_LABEL[test]))
		return
	var blockers := release_blockers(state, specimen)
	for blocker in blockers:
		add_child(UiBits.text("• " + blocker))
	var actions := UiBits.row()
	var release_button := UiBits.button("Release %s" % Copy.TEST_LABEL[test], func(): release(test), "BtnPrimary")
	release_button.disabled = not blockers.is_empty()
	actions.add_child(release_button)
	if specimen.rejected and not state.recollect:
		actions.add_child(UiBits.button("Request recollect", func(): recollect(test), "BtnAmber"))
	if specimen.labelMismatch and specimen.accessioned and not specimen.rejected:
		actions.add_child(UiBits.button("Reject and request recollect", func(): recollect(test), "BtnAmber"))
	add_child(actions)

func release_blockers(state: Dictionary, specimen: Dictionary) -> Array[String]:
	var blockers: Array[String] = []
	if state.recollect: blockers.append("A recollect was requested for this test.")
	if specimen.rejected: blockers.append("Specimen rejected — request a recollect.")
	if specimen.labelMismatch and specimen.accessioned and not specimen.rejected: blockers.append("Label mismatch is unresolved.")
	if not state.get("results"): blockers.append("No result to release yet.")
	var unreported: Array[String] = []
	for key in state.criticals:
		if key not in state.criticalReported: unreported.append(key)
	if not unreported.is_empty(): blockers.append("Critical unreported: %s." % ", ".join(unreported))
	if not _engine.get_snapshot().qc[TestDefs.TESTS[state.test].analyzer].cleared:
		blockers.append("QC is not cleared for this analyzer.")
	return blockers

func release(test: String) -> void:
	if not _valid(): return
	var result: Dictionary = _engine.release_test(test)
	Game.ui.toast("%s released." % Copy.TEST_LABEL[test] if result.ok else result.get("reason", "Release blocked."), "success" if result.ok else "error")
	refresh()

func recollect(test: String) -> void:
	if not _valid(): return
	var order: Dictionary = _engine.get_snapshot().activeOrder
	var state := _find(order.testStates, test)
	var specimen := _find(order.specimens, test)
	var message := "Recollect requested. Notify the collecting location." if not state.get("results") else ("Mislabeled specimen rejected. Recollect requested." if specimen.labelMismatch and specimen.accessioned and not specimen.rejected else "Recollect requested.")
	var result: Dictionary = _engine.request_recollect(test)
	Game.ui.toast(message if result.ok else result.get("reason", "Cannot request a recollect."), "warn" if result.ok else "error")
	refresh()

func close_order() -> void:
	if not _valid(): return
	var result: Dictionary = _engine.close_order()
	if not result.ok:
		Game.ui.toast(result.get("reason", "Finish the order first."), "error")
		return
	if Game.world != null and Game.world.stations.has("printer"):
		Game.world.stations["printer"].print()
	order_closed.emit()
	Game.ui.close_all()
	Game.ui.toast("Order closed and results released.", "success")
	if _engine.get_snapshot().status == "complete":
		Game.ui.toast("Shift complete.", "success")
	else:
		Game.ui.toast("Next rack is waiting at receiving.", "info")

func open_callback(test: String) -> void:
	if not _valid(): return
	var order: Dictionary = _engine.get_snapshot().activeOrder
	var state := _find(order.testStates, test)
	var pending := false
	for key in state.get("criticals", []):
		if key not in state.criticalReported: pending = true
	if not pending: return
	callback_panel = CallbackPanel.new()
	callback_panel.configure(order, test, state, refresh)
	callback_panel.open()
