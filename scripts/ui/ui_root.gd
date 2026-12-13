class_name UIRoot extends CanvasLayer

class PanelHandle extends RefCounted:
	var root: Control
	var body: Control
	var footer: Control
	var on_close := Callable()
	var title := ""
	var dismissible := true
	var pc: LabPc
	var proxy: Control

var screen: String = "title"
var hud: LabHUD
var toast_log: Array = []
var ui_pause_count := 0
var root: Control
var screen_host: Control
var modal_host: Control
var toast_host: VBoxContainer
var panels: Array[PanelHandle] = []
var _quiz_state := {}
var _quiz_summary: Label
var _journal_handle: PanelHandle
var _banner_pill: PanelContainer
var _banner_label: Label
var _banner_version := 0

func _ready() -> void:
	Game.ui = self
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = ThemeBuilder.install(get_window())
	add_child(root)
	screen_host = Control.new()
	screen_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(screen_host)
	hud = LabHUD.new()
	root.add_child(hud)
	modal_host = Control.new()
	modal_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(modal_host)
	toast_host = UiBits.column()
	toast_host.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	toast_host.position = Vector2(-260, 85)
	toast_host.custom_minimum_size.x = 520
	toast_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_host)
	_banner_pill = PanelContainer.new()
	_banner_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_pill.position.y = 10
	_banner_label = UiBits.text("", "", 22)
	_banner_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_banner_label.add_theme_font_override("font", Fonts.bold())
	_banner_pill.add_child(_banner_label)
	_banner_pill.visible = false
	root.add_child(_banner_pill)
	Game.engine_changed.connect(_on_snapshot)
	show_title()

func set_screen(value: String) -> void:
	screen = value
	UiBits.clear(screen_host)
	hud.visible = value == "lab"
	Game.pointer.release()
	_banner_pill.visible = false
	if Game.world != null:
		var cam = Game.world.get("title_camera")
		if cam != null:
			cam.current = value != "lab"
	if Game.player != null and value == "lab":
		Game.player.camera.make_current()
		# Clock in / restart is a click: capture within that gesture, no extra click to look around.
		Game.player.resume_look()

func _screen_card(compact := false) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 130)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 45)
	screen_host.add_child(margin)
	var panel := PanelContainer.new()
	if compact:
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style: StyleBoxFlat = root.theme.get_stylebox("panel", "PanelContainer").duplicate()
		style.bg_color.a = 0.88
		panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if compact:
		scroll.custom_minimum_size.y = 300
	panel.add_child(scroll)
	var c := UiBits.column()
	scroll.add_child(c)
	return c

func show_title() -> void:
	close_all()
	set_screen("title")
	var c := _screen_card(true)
	c.add_child(UiBits.text("LabRush FP", "Heading", 72))
	c.add_child(UiBits.text("Bay 7 Clinical Laboratory · Sacramento, CA"))
	var actions := UiBits.row()
	actions.add_child(UiBits.button("Start Shift", show_intro, "BtnPrimary"))
	actions.add_child(UiBits.button("Journal", open_journal))
	actions.add_child(UiBits.button("Settings", open_settings))
	c.add_child(actions)
	var best = Game.save.get_data()["best"]
	if best != null:
		c.add_child(UiBits.text("Best shift: %s · %d/100" % [best["grade"], roundi(best["overall"])]))
	c.add_child(UiBits.text("Educational simulation. Reference intervals and critical limits are teaching values; laboratory-validated intervals always prevail.", "Muted"))
	for child in c.get_children():
		if child is Label:
			child.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif child is HBoxContainer:
			child.alignment = BoxContainer.ALIGNMENT_CENTER

func show_intro() -> void:
	set_screen("intro")
	var c := _screen_card()
	c.add_child(UiBits.card("You are Riley Chen, MLT", "First solo shift at Bay 7. Competency is verified, so you report your own results. Maya Nguyen, CLS, is at the desk for consults and scope calls."))
	c.add_child(UiBits.card("Move and interact", Copy.INTRO_CONTROLS))
	c.add_child(UiBits.card("Every sample", "Receive → accession → process → analyze → review → release. Morning QC comes first."))
	c.add_child(UiBits.button("Clock in", enter_lab, "BtnPrimary"))

func enter_lab() -> void:
	if Game.engine.get_snapshot()["status"] == "idle":
		Game.engine.start_shift()
	set_screen("lab")
	if Game.player != null:
		Game.player.teleport_to(LabLayout.SPAWN, LabLayout.SPAWN_YAW)
		Game.player.camera.make_current()
	Game.sfx("door")
	hud.refresh(Game.engine.get_snapshot())

func restart_shift() -> void:
	close_all()
	Game.new_shift()
	ui_pause_count = 0
	if Game.world != null and Game.world.get("specimens") != null:
		Game.world.specimens.reset()
	enter_lab()

func quit_to_title() -> void:
	close_all()
	Game.new_shift()
	ui_pause_count = 0
	if Game.world != null and Game.world.get("specimens") != null:
		Game.world.specimens.reset()
	show_title()

func open_panel(title: String, body: Control, footer: Array = [], opts: Dictionary = {}) -> PanelHandle:
	Game.pointer.release()
	var handle := PanelHandle.new()
	handle.title = title
	handle.body = body
	handle.dismissible = opts.get("dismissible", true)
	handle.on_close = opts.get("on_close", Callable())
	var pc: LabPc = opts.get("pc")
	var see_through: bool = opts.get("see_through", false)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.04, 0.08, 0.55) if pc != null else Color(0.02, 0.04, 0.08, 0.82 if opts.get("full", false) else 0.4)
	if see_through:
		backdrop.color = Color(0, 0, 0, 0)
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	handle.root = backdrop
	(pc.panel_host if pc != null else modal_host).add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var side := 350 if opts.get("narrow", false) else 100
	var edge := 35
	if pc != null:
		side = 300 if opts.get("narrow", false) else 16
		edge = 16
	margin.add_theme_constant_override("margin_left", side)
	margin.add_theme_constant_override("margin_right", side)
	margin.add_theme_constant_override("margin_top", edge)
	margin.add_theme_constant_override("margin_bottom", edge)
	if opts.get("dock_bottom", body.get_meta("dock_bottom", false)):
		margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		margin.offset_top = -int(opts.get("dock_height", body.get_meta("dock_height", 260)))
		margin.offset_bottom = -35
		margin.add_theme_constant_override("margin_left", 300)
		margin.add_theme_constant_override("margin_right", 300)
		margin.add_theme_constant_override("margin_top", 0)
		margin.add_theme_constant_override("margin_bottom", 0)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(margin)
	var panel := PanelContainer.new()
	margin.add_child(panel)
	var column := UiBits.column()
	panel.add_child(column)
	var head := UiBits.row()
	head.add_child(UiBits.text(title, "Heading"))
	if handle.dismissible:
		head.add_child(UiBits.button("✕", func(): close_panel(handle)))
	column.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	handle.footer = UiBits.row()
	for b in footer:
		handle.footer.add_child(b)
	column.add_child(handle.footer)
	panels.append(handle)
	if pc != null:
		handle.pc = pc
		pc.begin_use()
		handle.proxy = PcScreenInput.new(pc, handle)
		modal_host.add_child(handle.proxy)
		# The HUD's top bar and order card would cover the monitor; toasts and the banner stay.
		hud.visible = false
	elif not see_through:
		backdrop.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and handle.dismissible:
				close_panel(handle))
	_focus_first(panel)
	return handle

func _focus_first(node: Node) -> bool:
	for child in node.get_children():
		if child is BaseButton and not child.disabled:
			child.grab_focus.call_deferred()
			return true
		if _focus_first(child):
			return true
	return false

func close_panel(handle: PanelHandle) -> void:
	if not panels.has(handle):
		return
	panels.erase(handle)
	if handle.pc != null:
		handle.pc.end_use()
		handle.proxy.hide()
		handle.proxy.queue_free()
		if not panels.any(func(p: PanelHandle) -> bool: return p.pc != null):
			hud.visible = screen == "lab"
	handle.root.hide()
	handle.root.queue_free()
	if handle.on_close.is_valid():
		handle.on_close.call()
	if panels.is_empty():
		_banner_pill.visible = false
		if Game.player != null and Game.player.focused:
			Game.player.release_focus()
		# Every way a panel can close (button, Esc, a timer) ends here: mouse look comes back.
		if screen == "lab" and Game.player != null:
			Game.player.resume_look()
	else:
		_focus_first(top_panel().root)

func close_all() -> void:
	while not panels.is_empty():
		close_panel(panels.back())

func top_panel() -> PanelHandle:
	return panels.back() if not panels.is_empty() else null

func top_pc() -> LabPc:
	var top := top_panel()
	return top.pc if top != null else null

func is_blocking() -> bool:
	return screen != "lab" or not panels.is_empty()

func pause_for_ui() -> void:
	ui_pause_count += 1
	Game.engine.pause_timer()

func resume_from_ui() -> void:
	ui_pause_count = maxi(0, ui_pause_count - 1)
	if ui_pause_count == 0 and not Game.env_paused:
		Game.engine.resume_timer()
		toast("Shift timer resumed.", "info")

func journal_tab_for_objective() -> String:
	match Game.engine.get_objective()["kind"]:
		"qc": return "qc"
		"accession", "reject", "centrifuge": return "order"
		"aliquot": return "qc"
		"review", "release", "close": return "crit"
	return "tests"

func open_journal(start_tab := "tests") -> void:
	if _journal_handle != null and panels.has(_journal_handle):
		return
	pause_for_ui()
	var handle := open_panel("Journal", JournalPanel.new(start_tab), [], {"on_close": resume_from_ui})
	_journal_handle = handle
	handle.footer.add_child(UiBits.button("Close", func(): close_panel(handle), "BtnPrimary"))

func open_pause() -> void:
	if screen != "lab":
		return
	pause_for_ui()
	var handle := open_panel("Paused", PausePanel.new(self), [], {"on_close": resume_from_ui, "narrow": true})
	handle.footer.add_child(UiBits.button("Resume", func(): close_panel(handle), "BtnPrimary"))
	handle.footer.add_child(UiBits.button("Close", func(): close_panel(handle)))

func open_settings() -> void:
	var body := SettingsPanel.new()
	var handle := open_panel("Settings", body, [], {"narrow": true})
	body.handle = handle
	handle.footer.add_child(UiBits.button("Close", func(): close_panel(handle)))

func confirm(title: String, message: String, action: Callable) -> void:
	var body := UiBits.column()
	body.add_child(UiBits.text(message))
	var handle := open_panel(title, body, [], {"narrow": true})
	handle.footer.add_child(UiBits.button("Cancel", func(): close_panel(handle)))
	handle.footer.add_child(UiBits.button("Confirm", func():
		close_panel(handle)
		action.call(), "BtnDanger"))

func toast(msg: String, tone := "info", ms := 2500) -> void:
	toast_log.append(msg)
	if toast_log.size() > 10:
		toast_log.pop_front()
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiBits.text(msg)
	l.add_theme_color_override("font_color", _tone(tone))
	p.add_child(l)
	toast_host.add_child(p)
	while toast_host.get_child_count() > 2:
		var old := toast_host.get_child(0)
		toast_host.remove_child(old)
		old.queue_free()
	var toast: Array = [p, toast_host]
	get_tree().create_timer(ms / 1000.0).timeout.connect(func():
		if is_instance_valid(toast[0]) and toast[0].get_parent() == toast[1]:
			toast[1].remove_child(toast[0])
			toast[0].queue_free())

func banner(msg: String, tone := "good") -> void:
	if top_panel() == null:
		toast(msg, tone, 2600)
		return
	# Drawn on the root above every panel, so full-screen panels cannot cover it.
	var color := _tone(tone)
	_banner_pill.add_theme_stylebox_override("panel", ThemeBuilder._box(Color(ThemeBuilder.BG, 0.94), color, 2, 10, 14))
	_banner_label.text = msg
	_banner_label.add_theme_color_override("font_color", color)
	_banner_pill.visible = true
	_banner_version += 1
	var version := _banner_version
	get_tree().create_timer(2.6).timeout.connect(func():
		if _banner_version == version:
			_banner_pill.visible = false)

func _tone(tone: String) -> Color:
	match tone:
		"error", "oops": return ThemeBuilder.RED
		"warn": return ThemeBuilder.AMBER
		"perfect": return ThemeBuilder.TEAL_SOFT
		"success", "good": return ThemeBuilder.GREEN
	return ThemeBuilder.TEAL_SOFT

func _on_snapshot(snapshot: Dictionary) -> void:
	if snapshot["status"] == "complete" and screen == "lab":
		show_scorecard(snapshot)
	elif screen == "lab":
		hud.refresh(snapshot)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		var top := top_panel()
		if top != null:
			if top.dismissible:
				close_panel(top)
		elif screen == "lab":
			open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal") and screen == "lab":
		open_journal(journal_tab_for_objective())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("help") and screen == "lab":
		show_help()

func show_help() -> void:
	var id := ""
	if top_panel() != null:
		id = str(top_panel().body.get_meta("help_key", ""))
	if id == "" and Game.player != null:
		var target = Game.player.aim_target()
		while target != null:
			if target.get("station_id") != null:
				id = str(target.get("station_id"))
				break
			target = target.get_parent()
	if id == "aliquot":
		id = "pipette"
	if Copy.HELP.has(id):
		toast(Copy.HELP[id], "info", 5000)

func show_scorecard(snapshot: Dictionary) -> void:
	# Closing a pausing panel emits a snapshot; leave lab before resuming it.
	set_screen("scorecard")
	close_all()
	var m: Dictionary = snapshot["metrics"]
	var grade := Scoring.grade_for(m["overall"])
	var improved := Game.save.set_best({"overall": m["overall"], "grade": grade, "accuracy": m["accuracy"], "tat": m["tat"], "integrity": m["integrity"], "at": Time.get_datetime_string_from_system(true) + "Z"})
	var c := _screen_card()
	c.add_child(UiBits.text("Shift report · Bay 7", "Heading", 36))
	c.add_child(UiBits.text(grade + " · " + ("New best shift" if improved else "Shift complete"), "Heading", 48))
	c.add_child(UiBits.text("Overall %.1f / 100 · 50%% accuracy, 30%% TAT, 20%% integrity" % m["overall"]))
	for key in ["accuracy", "tat", "integrity"]:
		var row := UiBits.row()
		row.add_child(UiBits.text("TAT" if key == "tat" else key.capitalize()))
		var bar := ProgressBar.new()
		bar.value = clampf(m[key], 0, 100)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(300, 24)
		row.add_child(bar)
		var stars := Scoring.stars_for(m[key])
		row.add_child(UiBits.text("%d %s%s" % [roundi(m[key]), "★".repeat(stars), "☆".repeat(3 - stars)]))
		c.add_child(row)
	c.add_child(UiBits.text("Orders", "Heading"))
	var table := GridContainer.new()
	table.columns = 5
	for h in ["Order", "Patient", "Released", "Recollect", "TAT"]:
		table.add_child(UiBits.text(h, "Muted"))
	for order in snapshot["orderSummaries"]:
		for v in [order["id"], order["patient"], _test_names(order["released"]), _test_names(order["recollect"]), "—" if order["tatSec"] == null else Rules.fmt_num(order["tatSec"]) + "s"]:
			table.add_child(UiBits.text(str(v)))
	c.add_child(table)
	if not snapshot["penalties"].is_empty():
		c.add_child(UiBits.text("Score notes", "Heading"))
		var seen := {}
		for penalty in snapshot["penalties"]:
			var key: String = penalty["code"] + ":" + penalty["message"]
			if not seen.has(key):
				seen[key] = true
				c.add_child(UiBits.text("• " + penalty["message"]))
	if not snapshot["aliquots"].is_empty():
		c.add_child(UiBits.text("Pipetting", "Heading"))
		for a in snapshot["aliquots"]:
			var words: Array = a["flags"].map(func(f): return Copy.PIPETTE_FLAGS.get(f, f))
			var technique := "clean technique" if words.is_empty() else ", ".join(words)
			var outcome := "" if a["accepted"] else ("cup discarded: " if a["flags"].has("gel") or a["flags"].has("reused") else "cup rejected: ")
			c.add_child(UiBits.text("• %s · %s, attempt %d: %d µL, %s%s" % [Copy.TEST_LABEL[a["test"]], a["orderId"], a["attempt"], a["volumeUl"], outcome, technique]))
	c.add_child(UiBits.text("What you learned", "Heading"))
	for line in Copy.LEARNED:
		c.add_child(UiBits.text("• " + line))
	c.add_child(UiBits.text("Knowledge check", "Heading"))
	_quiz_state = {"answered": 0, "correct": 0, "done": {}}
	var quiz: Array = Game.engine.get_def()["quiz"]
	for index in quiz.size():
		var question: Dictionary = quiz[index]
		var box := UiBits.column()
		box.add_child(UiBits.text("%d. %s" % [index + 1, question["prompt"]]))
		var explanation := UiBits.text("")
		for option in question["options"]:
			var b := UiBits.button(option["text"], func(): _answer_quiz(index, option, explanation, box, quiz.size()))
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(b)
		box.add_child(explanation)
		c.add_child(box)
	_quiz_summary = UiBits.text("")
	c.add_child(_quiz_summary)
	var actions := UiBits.row()
	actions.add_child(UiBits.button("Replay shift", restart_shift, "BtnPrimary"))
	actions.add_child(UiBits.button("Journal", open_journal))
	actions.add_child(UiBits.button("Title", quit_to_title))
	c.add_child(actions)

func _answer_quiz(index: int, option: Dictionary, explanation: Label, box: Control, count: int) -> void:
	if _quiz_state["done"].has(index):
		return
	_quiz_state["done"][index] = true
	_quiz_state["answered"] += 1
	if option["correct"]:
		_quiz_state["correct"] += 1
	explanation.text = option["explanation"]
	explanation.add_theme_color_override("font_color", ThemeBuilder.GREEN if option["correct"] else ThemeBuilder.RED)
	for child in box.get_children():
		if child is Button:
			child.disabled = true
	if _quiz_state["answered"] == count:
		Game.save.set_quiz_best(_quiz_state["correct"])
		_quiz_summary.text = "Knowledge check: %d of %d correct. Best saved." % [_quiz_state["correct"], count]

func _test_names(tests: Array) -> String:
	var names := PackedStringArray()
	for test in tests:
		names.append(Copy.TEST_LABEL[test])
	return ", ".join(names) if not names.is_empty() else "—"