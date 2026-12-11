class_name QcPanel
extends VBoxContainer

signal completed(result: Dictionary)

const ANALYZERS := ["CHEM", "HEMA", "COAG"]
var state: Dictionary = {}
var _finished := false
var _closed := false
var _engine: ShiftEngine

static func fresh_state() -> Dictionary:
	var tabs := {}
	for id in ANALYZERS:
		var definition: Dictionary = {"analyzer": id, "levels": []}
		for entry: Dictionary in Shift01.SHIFT.qc:
			if entry.analyzer == id:
				definition = entry.duplicate(true)
				break
		tabs[id] = {"def": definition, "cleared": false, "failFlagged": false, "repeatShown": false}
	return {"active": "CHEM", "tabs": tabs, "sheet": null}

func configure(saved_state: Dictionary) -> void:
	state = saved_state
	if state.is_empty():
		state.merge(fresh_state())
	_engine = Game.engine
	_closed = false
	set_meta("help_key", "qc")
	if is_inside_tree():
		_render()

## Station calls this from the panel's on_close callback; later input is ignored.
func mark_closed() -> void:
	_closed = true

func _usable() -> bool:
	return not _closed and _engine != null and is_instance_valid(_engine) and Game.engine == _engine

func _ready() -> void:
	if state.is_empty():
		configure(fresh_state())
	tree_exiting.connect(mark_closed)
	_render()

func _label(text_: String, variant := "") -> Label:
	var label := Label.new()
	label.text = text_
	if not variant.is_empty():
		label.theme_type_variation = StringName(variant)
	add_child(label)
	return label

func _button(parent: Node, text_: String, callback: Callable, variant := "BtnGhost") -> Button:
	var button := Button.new()
	button.text = text_
	button.theme_type_variation = StringName(variant)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	add_theme_constant_override("separation", 10)
	_label("Morning QC", "Heading")
	_label("Levey–Jennings · mean 100, SD 5 · accept only within limits", "Muted")
	var tabs := HBoxContainer.new()
	add_child(tabs)
	for id: String in ANALYZERS:
		var tab: Dictionary = state.tabs[id]
		_button(tabs, id + (" ✓" if tab.cleared else ""), select_tab.bind(id), "BtnPrimary" if not tab.cleared and state.active == id else "BtnGhost")
	var chart := LjChart.new()
	chart.configure(state.active, state.tabs[state.active])
	chart.point_chosen.connect(choose_point)
	chart.repeat_requested.connect(repeat_control)
	add_child(chart)
	if state.sheet == null:
		_label("Tap a control point to review it.", "Muted")
	else:
		var sheet: Dictionary = state.sheet
		var sd_text := "%+.1f" % sheet.sd if sheet.sd > 0 else "%.1f" % sheet.sd
		var text_: String
		if sheet.kind == "fail":
			text_ = "Level %s · %s SD — beyond 3 SD" % [Rules.fmt_num(sheet.level), sd_text]
		elif sheet.kind == "repeat":
			text_ = "Repeat control · %s SD" % sd_text
		else:
			text_ = "Level %s · %s SD — within limits" % [Rules.fmt_num(sheet.level), sd_text]
		_label(text_)
		var actions := HBoxContainer.new()
		add_child(actions)
		_button(actions, "Accept", choose_action.bind("accept"), "BtnPrimary")
		_button(actions, "1_3s", choose_action.bind("1_3s"), "BtnDanger")
		_button(actions, "2_2s", choose_action.bind("2_2s"), "BtnDanger")
		_button(actions, "Cancel", _cancel)
	var cleared := 0
	for id: String in ANALYZERS:
		if state.tabs[id].cleared:
			cleared += 1
	var count := _label("%s/3 analyzers cleared" % cleared, "Muted")
	if cleared == 3:
		count.add_theme_color_override("font_color", ThemeBuilder.GREEN)
	var button := _button(self, "QC complete", complete, "BtnPrimary" if cleared == 3 else "BtnGhost")
	button.disabled = cleared != 3 or _finished

func select_tab(id: String) -> void:
	if not _usable() or not state.tabs.has(id):
		return
	state.active = id
	state.sheet = null
	_render()

# Point is the zero-based chart run index; 99 selects the revealed repeat.
func choose_point(point: int) -> void:
	if not _usable():
		return
	var tab: Dictionary = state.tabs[state.active]
	if point == 99:
		if not tab.repeatShown or not tab.def.has("repeat"):
			return
		state.sheet = {"point": 99, "level": tab.def.repeat.level, "sd": tab.def.repeat.sd, "kind": "repeat"}
	else:
		if point < 0 or point >= tab.def.levels.size():
			return
		var level: Dictionary = tab.def.levels[point]
		state.sheet = {"point": point, "level": level.level, "sd": level.sd, "kind": "fail" if tab.def.get("fail", {}).get("level", -1) == level.level else "normal"}
	_render()

func _cancel() -> void:
	if not _usable():
		return
	state.sheet = null
	_render()

func repeat_control() -> void:
	if not _usable():
		return
	var tab: Dictionary = state.tabs[state.active]
	if not tab.failFlagged or tab.repeatShown:
		return
	tab.repeatShown = true
	state.sheet = null
	Game.ui.banner("Run rejected at 1_3s. Repeat the control.", "oops")
	_render()

func choose_action(rule: String) -> void:
	if not _usable() or state.sheet == null or rule not in ["accept", "1_3s", "2_2s"]:
		return
	var sheet: Dictionary = state.sheet
	var tab: Dictionary = state.tabs[state.active]
	var message: String
	var tone := "oops"
	var vibration_ms := 24
	if sheet.kind == "fail":
		if rule == "1_3s":
			tab.failFlagged = true
			vibration_ms = 12
			message = "1_3s violation. Run rejected — repeat the control."
		elif rule == "2_2s":
			Game.engine.apply_penalty("false_qc_flag", "This is a single point beyond 3 SD: 1_3s, not 2_2s.")
			message = "One point beyond 3 SD is 1_3s, not 2_2s."
		else:
			tab.cleared = false
			Game.engine.apply_penalty("accept_failed_qc", "Accepted level %s at %.1f SD: 1_3s violation." % [Rules.fmt_num(sheet.level), sheet.sd])
			message = "1_3s violation — patient results would be invalid."
	elif rule != "accept":
		Game.engine.apply_penalty("false_qc_flag", "Flagged a control point that is within limits.")
		message = "That point is within limits. Flagging it costs accuracy."
	else:
		tab.cleared = true
		vibration_ms = 12
		message = "%s accepted." % state.active
		tone = "good"
	state.sheet = null
	Input.vibrate_handheld(vibration_ms)
	Game.ui.banner(message, tone)
	_render()

func complete() -> void:
	if not _usable() or _finished:
		return
	for id: String in ANALYZERS:
		if not state.tabs[id].cleared:
			return
	_finished = true
	var flagged: Array = []
	if state.tabs.COAG.failFlagged:
		flagged.append({"analyzer": "COAG", "level": 1, "rule": "1_3s"})
	completed.emit({"cleared": {"CHEM": true, "HEMA": true, "COAG": true}, "flagged": flagged})
