class_name CallbackPanel extends VBoxContainer

var handle
var _closed := false
var step := 0
var _engine
var _order_id := ""
var _test := ""
var _criticals: Array = []
var _steps: Array = []
var _feedback: Array[String] = []
var _on_done: Callable

func configure(order: Dictionary, test: String, state: Dictionary, on_done: Callable) -> void:
	_engine = Game.engine
	_closed = false
	_order_id = order.id
	_test = test
	_on_done = on_done
	step = 0
	_criticals.clear()
	_feedback.clear()
	var details: Array[String] = []
	for key in state.criticals:
		if key in state.criticalReported: continue
		_criticals.append(key)
		for analyte in TestDefs.TESTS[test].analytes:
			if analyte.key != key: continue
			var limit := "above the critical high of %s %s" % [Rules.fmt_num(analyte.criticalHigh), analyte.unit] if analyte.has("criticalHigh") else "below the critical low of %s %s" % [Rules.fmt_num(analyte.criticalLow), analyte.unit]
			details.append("%s %s %s, %s; repeat %s %s" % [analyte.name, Rules.fmt_num(state.results[key]), analyte.unit, limit, Rules.fmt_num(state.results[key]), analyte.unit])
	_steps = [
		{"prompt": "Open the call.", "options": [
			["This is Riley Chen, MLT at Bay 7 Clinical Laboratory. Two identifiers: %s, DOB %s." % [order.patient.name, order.patient.dob], "Identify yourself, the laboratory, and two patient identifiers before giving any result."],
			["Is this the emergency department?", "That does not identify you, the lab, or the patient."],
			["I have a critical on %s." % order.patient.name, "A name alone is not two identifiers, and you have not identified yourself or the lab."]]},
		{"prompt": "State the result.", "options": [
			["Critical %s: %s." % [Copy.TEST_LABEL[test], " and ".join(details)], "Test, value, units, the critical limit, and the repeat value — all stated clearly."],
			["It's a little high.", "A vague value cannot be acted on. State the number, units, and limit."],
			["It's probably hemolyzed, so ignore it.", "Do not editorialize or dismiss a critical. Report it and document the repeat."]]},
		{"prompt": "Close the loop.", "options": [
			["Please read back the value so I can document the notification.", "Read-back confirms the receiver heard the value; then document who was notified and when."],
			["Thanks, bye.", "No read-back means no proof the value was received correctly."],
			["I'll fax it over.", "A fax is not a critical-value notification. Call, read back, document."]]}
	]
	_render()

func open() -> void:
	_closed = false
	handle = Game.ui.open_panel("Call provider · %s" % Copy.TEST_LABEL[_test], self, [UiBits.button("Cancel call", cancel)], {"narrow": true, "full": true, "pc": Game.ui.top_pc(), "on_close": func(): _closed = true})

func cancel() -> void:
	if _closed:
		return
	_closed = true
	Game.ui.close_panel(handle)

func _valid() -> bool:
	if _closed or Game.engine != _engine: return false
	var order = _engine.get_snapshot().get("activeOrder")
	return order != null and not order.is_empty() and order.id == _order_id

func choose(index: int) -> void:
	if not _valid() or step >= _steps.size() or index < 0 or index >= 3:
		return
	if index != 0:
		var explanation: String = _steps[step].options[index][1]
		_engine.apply_penalty("wrong_callback_step", explanation)
		_feedback.append(explanation)
		_render()
		return
	step += 1
	_feedback.clear()
	if step == _steps.size():
		for key in _criticals:
			_engine.report_critical(_test, key)
		Game.ui.toast("Critical reported with read-back. Release is unlocked.", "success")
		_closed = true
		Game.ui.close_panel(handle)
		if _on_done.is_valid(): _on_done.call()
		return
	_render()

func _render() -> void:
	UiBits.clear(self)
	add_theme_constant_override("separation", 12)
	add_child(UiBits.text("Critical callback · step %d of 3" % (step + 1), "Heading"))
	add_child(UiBits.text(_steps[step].prompt))
	for index in range(3):
		var button := UiBits.button(_steps[step].options[index][0], func(): choose(index))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(button)
	for explanation in _feedback:
		add_child(UiBits.text(explanation, "Muted"))
	add_child(UiBits.text("Many analyzers auto-repeat a critical before the call; the repeat here matches the reported value.", "Muted"))
