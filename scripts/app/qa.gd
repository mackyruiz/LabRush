extends Node

var scenario := "title"
var shot_path := "/tmp/lrfp_title.png"
var timing_path := ""
var view_station := ""
var view_setup := ""
var view_stand: Variant = null
var view_look: Variant = null
var view_mouse_captured := false
var view_expect_pulse := ""
## Keeps the scenario alive (telemetry running) so an external driver can play it.
var hold_seconds := 0.0
var view_aim := ""
## Yaw and pitch error (degrees) added to the --qa-aim direction, to show the aim assist.
var view_aim_error := Vector2.ZERO
var view_approach := 0.0
var view_pos: Variant = null
var view_yaw := 0.0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-scenario="):
			scenario = arg.trim_prefix("--qa-scenario=")
		elif arg.begins_with("--qa-shot="):
			shot_path = arg.trim_prefix("--qa-shot=")
		elif arg.begins_with("--qa-timing="):
			timing_path = arg.trim_prefix("--qa-timing=")
		elif arg.begins_with("--qa-setup="):
			view_setup = arg.trim_prefix("--qa-setup=")
		elif arg.begins_with("--qa-stand="):
			view_stand = _vec(arg.trim_prefix("--qa-stand="))
		elif arg.begins_with("--qa-look="):
			view_look = _vec(arg.trim_prefix("--qa-look="))
		elif arg == "--qa-mouse=captured":
			view_mouse_captured = true
		elif arg.begins_with("--qa-hold="):
			hold_seconds = float(arg.trim_prefix("--qa-hold="))
		elif arg.begins_with("--qa-expect-pulse="):
			view_expect_pulse = arg.trim_prefix("--qa-expect-pulse=")
		elif arg.begins_with("--qa-aim="):
			view_aim = arg.trim_prefix("--qa-aim=")
		elif arg.begins_with("--qa-aim-error="):
			var parts := arg.trim_prefix("--qa-aim-error=").split(",")
			view_aim_error = Vector2(float(parts[0]), float(parts[1]))
		elif arg.begins_with("--qa-approach="):
			view_approach = float(arg.trim_prefix("--qa-approach="))
		elif arg.begins_with("--qa-pos="):
			view_pos = _vec(arg.trim_prefix("--qa-pos="))
		elif arg.begins_with("--qa-yaw="):
			view_yaw = float(arg.trim_prefix("--qa-yaw="))
	_run.call_deferred()

var _finished: Array = [false]

func _timeout_exit() -> void:
	push_error("QA scenario did not finish in 40s")
	get_tree().quit(1)

func _run() -> void:
	var timer := get_tree().create_timer(40.0 + hold_seconds + (150.0 if scenario in ["ui_tour", "look_paths"] else 0.0))
	timer.timeout.connect(_timeout_exit)
	var done := func(code: int = 0) -> void:
		if not _finished[0]:
			_finished[0] = true
			get_tree().quit(code)
	var game := get_tree().root.get_node("Game")
	var driver := Driver.new(game)
	var prepared := true
	if scenario.begins_with("view_"):
		view_station = scenario.trim_prefix("view_")
		scenario = "view"
	match scenario:
		"title":
			game.ui.show_title()
		"lab":
			await _open_title_by_input()
			game.ui.enter_lab()
		"qc":
			game.ui.enter_lab()
			await driver.use_station("qc")
			game.world.stations.qc.panel.select_tab("COAG")
		"accession", "centrifuge", "centrifuge_focus", "pipette":
			game.ui.enter_lab()
			await driver.complete_qc()
			await driver.receive()
			if scenario == "accession":
				prepared = await driver.place_rack()
				await driver.scan("SPC-1001A")
			else:
				prepared = await driver.accession_order([
					{"specimenId": "SPC-1001A", "accepted": true},
					{"specimenId": "SPC-1001B", "accepted": true},
				], ["GOLD_SST", "LAVENDER_EDTA"])
				if scenario == "pipette":
					prepared = prepared and await driver.spin("SPC-1001A", 10)
					if prepared:
						await driver.aliquot("SPC-1001A")
						await driver.pipette({"stop_at": "immersed"})
				else:
					prepared = prepared and driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "0")
					prepared = prepared and driver.carry(game.world.specimens.balance, "rotor", "6")
					var station: StationBase = game.world.stations.centrifuge
					if scenario == "centrifuge_focus":
						game.player.teleport_to(station.to_global(station.data.stand), station.global_rotation.y)
						game.player.focus_on(station.focus_transform(), Callable())
						await get_tree().create_timer(0.6).timeout
						await get_tree().process_frame
						print("QA focused: waypoint visible=%s" % game.ui.hud.waypoint.visible)
						prepared = prepared and game.player.focused and not game.ui.hud.look_hint.visible and not game.ui.hud.waypoint.visible
					else:
						game.player.teleport_to(station.to_global(station.data.stand), station.global_rotation.y)
						game.player.camera.look_at(station.to_global(Vector3(0, 1.05, -0.05)), Vector3.UP)
		"audio_quit":
			game.sfx("door")
			game.quit_game()
			return
		"close_request", "audio_close_request":
			if scenario == "audio_close_request":
				game.sfx("door")
			game.notification(NOTIFICATION_WM_CLOSE_REQUEST)
			return
		"view":
			prepared = await _view(game, driver)
		"recapture":
			prepared = await _check_recapture(game)
		"look_paths":
			prepared = await _look_paths(game, driver)
		"web_probe":
			prepared = await _web_probe(game, driver)
			done.call(0)
			return
		"drift_probe":
			prepared = await _drift_probe(game)
		"sprint_probe":
			game.ui.enter_lab()
			prepared = await _sprint_probe(game)
		"report":
			game.ui.enter_lab()
			await driver.complete_qc()
			prepared = await driver.process_first_order()
			if prepared:
				await driver.open_report()
		"scorecard":
			game.ui.enter_lab()
			prepared = await driver.full_shift()
		"input_probe":
			game.ui.enter_lab()
			await _probe_input()
		"glyph_sheet":
			prepared = await _glyph_sheet(game)
			done.call(0 if prepared else 1)
			return
		"ui_tour":
			prepared = await _ui_tour(game, driver)
			done.call(0 if prepared else 1)
			return
		_:
			push_error("Unknown QA scenario: " + scenario)
			done.call(1)
			return
	if not prepared:
		push_error("QA physical setup failed: " + scenario)
		done.call(1)
		return
	if hold_seconds > 0.0:
		await get_tree().create_timer(hold_seconds).timeout
	for frame in range(45):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(shot_path)
	if error != OK:
		push_error("Unable to save QA screenshot: " + shot_path)
		done.call(1)
		return
	print("QA %s screenshot: %s" % [scenario, shot_path])
	done.call(0)

## Every non-ASCII character the game's scripts print, plus a few look-alikes, drawn in each UI
## font style and as in-world Label3D text: `<prefix>glyphs_2d.png`, `<prefix>glyphs_3d.png`.
func _glyph_sheet(game: Node) -> bool:
	var chars := {}
	var pending: Array[String] = ["res://scripts"]
	while not pending.is_empty():
		var dir: String = pending.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			pending.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".gd"):
				for ch in FileAccess.get_file_as_string(dir.path_join(file)):
					if ch.unicode_at(0) > 126:
						chars[ch] = true
	for ch in "µμ₂₀₉²³¹⁰⁹‘’“”‰≈≠−":
		chars[ch] = true
	var ordered: Array = chars.keys()
	ordered.sort()
	var line := " ".join(ordered)
	var codes := ", ".join(ordered.map(func(c: String) -> String: return "%s U+%04X" % [c, c.unicode_at(0)]))
	game.ui.enter_lab()
	var backdrop := ColorRect.new()
	backdrop.color = ThemeBuilder.BG
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.ui.modal_host.add_child(backdrop)
	var column := UiBits.column()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	backdrop.add_child(column)
	column.add_child(UiBits.text("Regular: " + line))
	var bold_line := UiBits.text("Bold: " + line, "Heading", 22)
	column.add_child(bold_line)
	column.add_child(UiBits.text("Muted: " + line, "Muted"))
	var row := UiBits.row()
	for sample in ["Start", "✓ Accepted", "✕", "⟳ Recollect", "★★☆ 87", "A → B"]:
		row.add_child(UiBits.button(sample, func(): pass))
	column.add_child(row)
	column.add_child(UiBits.text("WBC 4.5–11.0 ×10⁹/L (critical ≤2.0 or ≥40) · RBC ×10¹²/L · 500 µL ±25 · 3,000 rpm × 10 min · 37 °C · §1206 — “quoted” isn’t", ""))
	column.add_child(UiBits.text("Sodium 136–146 mmol/L   Potassium 3.5–5.0   Creatinine 0.6–1.2   Glucose 70–140   O0 Il1 07:00 10:30", ""))
	column.add_child(UiBits.text(codes, "Muted"))
	var field := LineEdit.new()
	field.text = "LineEdit: Rosa Delgado µ ± 1967-03-14"
	field.placeholder_text = "placeholder text"
	column.add_child(field)
	var option := OptionButton.new()
	option.add_item("OptionButton item one")
	option.add_item("Item two µL")
	column.add_child(option)
	var tip := Button.new()
	tip.text = "Hover tooltip (default font?)"
	tip.tooltip_text = "Tooltip µ ± ✓"
	column.add_child(tip)
	for frame in range(25):
		await get_tree().process_frame
	var hover := InputEventMouseMotion.new()
	hover.position = tip.get_global_rect().get_center()
	hover.global_position = hover.position
	get_viewport().push_input(hover)
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path + "glyphs_2d.png")
	print("QA glyphs: %d characters, window %s" % [ordered.size(), get_window().size])
	if hold_seconds > 0.0:
		await get_tree().create_timer(hold_seconds).timeout
	backdrop.queue_free()
	var qc: StationBase = game.world.stations.qc
	game.player.teleport_to(qc.to_global(qc.data.stand), qc.global_rotation.y)
	game.player.camera.look_at(qc.to_global(Vector3(0, 1.5, 0.2)), Vector3.UP)
	qc.add_label(line, Vector3(0, 1.58, 0.2), 36, 0.0016)
	qc.add_label("WBC ×10⁹/L · 500 µL ±25 · ≤2.0 ≥40 · 37 °C · ✓ ✕ ⟳ ★ ☆ → · Rosa Delgado 07:00", Vector3(0, 1.48, 0.2), 36, 0.0016)
	qc.add_label("Sample: Gold SST (serum)  3,000 × 15", Vector3(0, 1.4, 0.2), 28, 0.0016)
	qc.add_label("CHEM\nQC: cleared\nNeeds centrifuge", Vector3(0, 1.28, 0.2), 26, 0.0018)
	for frame in range(25):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path + "glyphs_3d.png")
	if hold_seconds > 0.0:
		await get_tree().create_timer(hold_seconds).timeout
	return true

## Every 2D screen and a few 3D close-ups, one PNG each: `--qa-shot=<prefix>` gives
## `<prefix><name>.png`. Used to compare fonts and layout before and after a UI change.
func _ui_tour(game: Node, driver) -> bool:
	var snap := func(name: String) -> void:
		if not name.begins_with("hud_toasts"):
			for toast in game.ui.toast_host.get_children():
				toast.queue_free()
		for frame in range(25):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_path + name + ".png")
		print("QA tour: ", shot_path + name + ".png")
	game.ui.show_title()
	await snap.call("title")
	game.ui.show_intro()
	await snap.call("intro")
	game.ui.open_settings()
	await snap.call("settings")
	game.ui.close_all()
	game.ui.show_title()
	game.ui.open_journal("tests")
	await snap.call("journal_tests")
	game.ui.close_all()
	game.ui.enter_lab()
	game.ui.open_journal("law")
	await snap.call("journal_law")
	game.ui.close_all()
	game.ui.open_journal("order")
	await snap.call("journal_order")
	game.ui.close_all()
	game.ui.open_pause()
	await snap.call("pause")
	game.ui.close_all()
	game.ui.toast("Rotor unbalanced. Place the tubes opposite each other.", "error", 20000)
	game.ui.toast(Copy.HELP["centrifuge"], "info", 20000)
	await snap.call("hud_toasts")
	for child in game.ui.toast_host.get_children():
		child.queue_free()
	game.ui.banner("QC accepted. You can start processing patient samples.", "good")
	await snap.call("banner")
	await driver.use_station("qc")
	game.world.stations.qc.panel.select_tab("COAG")
	await snap.call("qc_panel")
	game.ui.close_all()
	await driver.complete_qc()
	await driver.receive()
	await driver.place_rack()
	await driver.scan("SPC-1001A")
	await snap.call("accession_verify")
	var verify = game.ui.top_panel().body
	verify.check_button.pressed.emit()
	await snap.call("accession_checked")
	verify.accept_button.pressed.emit()
	await driver.settle()
	await driver.scan("SPC-1001B")
	game.ui.top_panel().body.check_button.pressed.emit()
	game.ui.top_panel().body.accept_button.pressed.emit()
	await driver.settle()
	await snap.call("order_of_draw")
	var draw = game.ui.top_panel().body
	for tube in ["GOLD_SST", "LAVENDER_EDTA"]:
		draw.tube_buttons[tube].pressed.emit()
		await get_tree().process_frame
	await draw.confirm()
	await driver.settle()
	var station: StationBase = game.world.stations.centrifuge
	game.player.teleport_to(station.to_global(station.data.stand), station.global_rotation.y)
	await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "0")
	await driver.carry(game.world.specimens.balance, "rotor", "6")
	game.player.camera.look_at(station.to_global(Vector3(0.2, 1.1, -0.05)), Vector3.UP)
	await snap.call("world_centrifuge")
	var accession: StationBase = game.world.stations.accession
	game.player.teleport_to(accession.to_global(accession.data.stand + Vector3(0, 0, 1.2)), accession.global_rotation.y)
	game.player.camera.look_at(accession.to_global(Vector3(0, 1.5, -0.4)), Vector3.UP)
	await snap.call("world_signs_far")
	var tube: LabItem = game.world.specimens.items["SPC-1001B"]
	game.player.try_interact(tube)
	game.player.camera.look_at(game.player.hand_anchor.global_position, Vector3.UP)
	await snap.call("world_tube_label")
	game.player.return_held()
	await driver.spin("SPC-1001A", 10)
	await driver.aliquot("SPC-1001A")
	await driver.pipette({"stop_at": "immersed"})
	await snap.call("pipette")
	game.ui.close_all()
	var cup: LabItem = await driver.dispense_cup("SPC-1001A")
	game.ui.close_all()
	await driver.run_analyzer(cup, "CHEM")
	await driver.run_analyzer(game.world.specimens.items["SPC-1001B"], "HEMA")
	var chem: StationBase = game.world.stations.chem
	game.player.teleport_to(chem.to_global(chem.data.stand), chem.global_rotation.y)
	game.player.camera.look_at(chem.to_global(chem.data.look), Vector3.UP)
	await snap.call("world_analyzer")
	await driver.open_report()
	await snap.call("report")
	game.world.stations.report.panel.open_callback("BMP")
	await snap.call("callback")
	game.ui.close_all()
	return true

var _log_motion := false
var _motion_log: Array[String] = []

func _input(event: InputEvent) -> void:
	if _log_motion and event is InputEventMouseMotion:
		_motion_log.append("device=%d relative=%s" % [event.device, event.relative])

## Presses the centrifuge START (toasts, shake, camera work) with the pointer really
## captured on a real display and reports every yaw/pitch change plus every mouse motion
## event the game saw, so a turn that did not come from the player can be traced.
func _drift_probe(game: Node) -> bool:
	game.ui.enter_lab()
	var driver := Driver.new(game)
	await driver.complete_qc()
	await driver.receive()
	if not await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]):
		return false
	if not await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "0"):
		return false
	if not await driver.carry(game.world.specimens.balance, "rotor", "3"):
		return false
	var station: StationBase = game.world.stations.centrifuge
	game.player.teleport_to(station.to_global(station.data.stand), deg_to_rad(329.0))
	game.player.head.rotation.x = deg_to_rad(-17.0)
	game.player._pitch = deg_to_rad(-17.0)
	game.pointer.capture()
	await get_tree().create_timer(1.5).timeout
	var start: Interactable = null
	for child in station.get_children():
		if child is Interactable and child.label == "Start spin":
			start = child
	_motion_log.clear()
	_log_motion = true
	var yaw_before: float = game.player.rotation.y
	var pitch_before: float = game.player.head.rotation.x
	var ok := true
	for press in range(3):
		game.player.try_interact(start)
		for frame in range(90):
			await get_tree().process_frame
		var turned := rad_to_deg(wrapf(game.player.rotation.y - yaw_before, -PI, PI))
		var tilted := rad_to_deg(game.player.head.rotation.x - pitch_before)
		print("QA drift press %d: yaw changed %.4f deg, pitch changed %.4f deg, mouse mode %d, motion events so far %d" % [press + 1, turned, tilted, Input.mouse_mode, _motion_log.size()])
		ok = ok and absf(turned) < 0.001 and absf(tilted) < 0.001
	for line in _motion_log.slice(0, 12):
		print("QA drift motion event: ", line)
	_log_motion = false
	return ok

func _sprint_probe(game: Node) -> bool:
	var cases := [
		["qc front", Vector3(11.6, 0, 3.0), 0.0],
		["qc east end", Vector3(13.4, 0, 0.45), PI / 2.0],
		["qc west end", Vector3(10.2, 0, 0.45), -PI / 2.0],
		["aliquot front", Vector3(8.6, 0, 3.0), 0.0],
		["aliquot east end", Vector3(10.2, 0, 0.45), PI / 2.0],
		["aliquot west end", Vector3(7.0, 0, 0.45), -PI / 2.0],
		["counter gap", Vector3(7.5, 0, 3.0), 0.0],
	]
	var ok := true
	Input.action_press("sprint")
	for entry in cases:
		game.player.teleport_to(entry[1], entry[2])
		await get_tree().physics_frame
		Input.action_press("move_forward")
		var highest := 0.0
		for frame in range(150):
			await get_tree().physics_frame
			highest = maxf(highest, game.player.global_position.y)
		Input.action_release("move_forward")
		print("QA sprint %s: highest y=%.4f end=%s" % [entry[0], highest, game.player.global_position])
		ok = ok and highest < 0.05
	Input.action_release("sprint")
	return ok

func _vec(text: String) -> Variant:
	var parts := text.split_floats(",")
	return Vector3(parts[0], parts[1], parts[2]) if parts.size() == 3 else null

## Generic scene preparation for the real-display fix proofs: `view_<station>` with
## --qa-setup, --qa-stand/--qa-look (station-local), --qa-mouse=captured, --qa-expect-pulse.
func _view(game: Node, driver) -> bool:
	game.ui.enter_lab()
	var ok := true
	var keep_camera := false
	match view_setup:
		"qc":
			await driver.complete_qc()
		"receive":
			await driver.complete_qc()
			await driver.receive()
		"holding_balance":
			game.player.try_interact(game.world.specimens.balance)
			ok = game.player.held != null
		"holding":
			await driver.complete_qc()
			await driver.receive()
			game.player.try_interact(game.world.specimens.rack)
			ok = game.player.held != null
		"accession_panel":
			await driver.complete_qc()
			await driver.receive()
			ok = await driver.place_rack()
			await driver.scan("SPC-1001A")
			var verify = game.ui.top_panel().body
			var before: float = verify.accept_button.global_position.y
			verify.check_button.pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
			var after: float = verify.accept_button.global_position.y
			print("QA accession accept_button y before=%.1f after=%.1f" % [before, after])
			ok = ok and is_equal_approx(before, after)
		"cup":
			await driver.complete_qc()
			await driver.receive()
			ok = await driver.accession_order([
				{"specimenId": "SPC-1001A", "accepted": true},
				{"specimenId": "SPC-1001B", "accepted": true},
			], ["GOLD_SST", "LAVENDER_EDTA"])
			ok = ok and await driver.spin("SPC-1001A", 10)
			ok = ok and await driver.dispense_cup("SPC-1001A") != null
		"accessioned":
			await driver.complete_qc()
			await driver.receive()
			ok = await driver.accession_order([
				{"specimenId": "SPC-1001A", "accepted": true},
				{"specimenId": "SPC-1001B", "accepted": true},
			], ["GOLD_SST", "LAVENDER_EDTA"])
		"loaded_rotor":
			await driver.complete_qc()
			await driver.receive()
			ok = await driver.accession_order([
				{"specimenId": "SPC-1001A", "accepted": true},
				{"specimenId": "SPC-1001B", "accepted": true},
			], ["GOLD_SST", "LAVENDER_EDTA"])
			ok = ok and await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "0")
			ok = ok and await driver.carry(game.world.specimens.balance, "rotor", "6")
		"spinning":
			await driver.complete_qc()
			await driver.receive()
			ok = await driver.accession_order([
				{"specimenId": "SPC-1001A", "accepted": true},
				{"specimenId": "SPC-1001B", "accepted": true},
			], ["GOLD_SST", "LAVENDER_EDTA"])
			ok = ok and await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "0")
			ok = ok and await driver.carry(game.world.specimens.balance, "rotor", "6")
			game.world.stations.centrifuge.select_preset(3000, 10)
			game.world.stations.centrifuge.start_spin.call_deferred()
			await get_tree().create_timer(1.2).timeout
		"rotor_slot7":
			await driver.complete_qc()
			await driver.receive()
			ok = await driver.accession_order([
				{"specimenId": "SPC-1001A", "accepted": true},
				{"specimenId": "SPC-1001B", "accepted": true},
			], ["GOLD_SST", "LAVENDER_EDTA"])
			ok = ok and await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "6")
		"processed":
			await driver.complete_qc()
			ok = await driver.process_first_order()
		"critical_reported":
			await driver.complete_qc()
			ok = await driver.process_first_order()
			if ok:
				await driver.open_report()
				await driver.callback("BMP")
				await driver.close_report()
		"qc_terminal":
			await driver.use_station("qc")
			game.world.stations.qc.panel.select_tab("COAG")
			keep_camera = true
		"qc_walked_away":
			await driver.use_station("qc")
			game.world.stations.qc.panel.select_tab("COAG")
			await get_tree().create_timer(0.3).timeout
			game.ui.close_all()
			await get_tree().create_timer(0.5).timeout
		"callback_terminal":
			await driver.complete_qc()
			ok = await driver.process_first_order()
			await driver.open_report()
			game.world.stations.report.panel.open_callback("BMP")
			keep_camera = true
		"banner":
			await driver.use_station("qc")
			var panel = game.world.stations.qc.panel
			panel.select_tab("CHEM")
			panel.choose_point(0)
			panel.choose_action("accept")
	if ok and view_station != "" and not keep_camera:
		var station: StationBase = game.world.stations[view_station]
		var stand: Vector3 = station.data.stand if view_stand == null else view_stand
		var look: Vector3 = station.data.look if view_look == null else view_look
		game.player.teleport_to(station.to_global(stand), station.global_rotation.y)
		game.player.camera.look_at(station.to_global(look), Vector3.UP)
	if view_aim != "":
		var parts := view_aim.split(":")
		var slot: Slot = game.world.specimens.get_slot(parts[0], parts[1] if parts.size() > 1 else "")
		var target := slot.global_position
		var station: StationBase = game.world.stations[view_station]
		var stand: Vector3 = station.to_global(station.data.stand)
		var pivot := Vector3(target.x, 0, target.z)
		var offset := Vector3(stand.x, 0, stand.z) - pivot
		game.player.teleport_to(pivot + offset.rotated(Vector3.UP, deg_to_rad(view_approach)), 0.0)
		var direction: Vector3 = target - game.player.camera.global_position
		game.player.rotation.y = atan2(-direction.x, -direction.z) + deg_to_rad(view_aim_error.x)
		game.player.head.rotation.x = atan2(direction.y, Vector2(direction.x, direction.z).length()) + deg_to_rad(view_aim_error.y)
	if view_pos != null:
		game.player.teleport_to(view_pos, deg_to_rad(view_yaw))
	if view_mouse_captured:
		game.pointer.capture()
	for frame in range(10):
		await get_tree().process_frame
	if view_expect_pulse != "":
		var shown: bool = game.ui.hud.critical_pulse.visible
		print("QA critical pulse visible=%s expected=%s" % [shown, view_expect_pulse])
		ok = ok and shown == (view_expect_pulse == "true")
	if view_setup == "banner":
		print("QA banner visible=%s text=%s" % [game.ui._banner_pill.visible, game.ui._banner_label.text])
		ok = ok and game.ui._banner_pill.visible
	if view_aim != "":
		var hit = game.player.aim_target()
		var described := "nothing"
		if hit is Slot:
			described = "slot %s:%s" % [hit.slot_kind, hit.slot_arg]
		elif hit is Interactable:
			described = "interactable " + hit.label
		print("QA aim %s from approach %.0f: ray -> %s, prompt '%s'" % [view_aim, view_approach, described, game.ui.hud.prompt.text])
		ok = ok and hit is Slot and ("%s:%s" % [hit.slot_kind, hit.slot_arg]) == view_aim
	var cue: WaypointCue = game.ui.hud.waypoint
	print("QA waypoint visible=%s station=%s text='%s' arrow=%.0f deg" % [cue.visible, cue.station_id, cue.label.text, rad_to_deg(cue.arrow.angle)])
	return ok

## Browser verification. Enters the lab (no user gesture: a browser refuses the pointer lock),
## publishes the game's state to `window.__lr` every 0.1 s and runs commands a driver leaves in
## `window.__cmd` (open_journal, open_qc, open_pause, close_all, press_close, restart), so every
## real click and key press can come from the browser's own input pipeline.
func _web_probe(game: Node, driver) -> bool:
	if not OS.has_feature("web"):
		push_error("web_probe runs in the browser")
		return false
	game.ui.enter_lab()
	var deadline := Time.get_ticks_msec() + int(hold_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.1).timeout
		var command := str(JavaScriptBridge.eval("(function(){var c=window.__cmd||'';window.__cmd='';return c;})()", true))
		match command:
			"open_journal":
				game.ui.open_journal()
			"open_pause":
				game.ui.open_pause()
			"open_qc":
				await driver.use_station("qc")
			"close_all":
				game.ui.close_all()
			"restart":
				game.ui.restart_shift()
		var buttons := []
		for button in game.ui.find_children("*", "Button", true, false):
			if button.is_visible_in_tree():
				var rect: Rect2 = button.get_global_rect()
				buttons.append({"text": button.text, "tip": button.tooltip_text, "x": rect.get_center().x, "y": rect.get_center().y})
		var top = game.ui.top_panel()
		if top != null and top.pc != null:
			for button in top.root.find_children("*", "Button", true, false):
				if button.is_visible_in_tree():
					var at: Vector2 = top.pc.project_to_view(button.get_global_rect().get_center(), game.player.camera)
					buttons.append({"text": button.text, "tip": button.tooltip_text, "x": at.x, "y": at.y})
		var player: Player = game.player
		var state := {
			"mode": Input.mouse_mode, "captured": game.pointer.captured(), "requesting": game.pointer.requesting(),
			"x": player.global_position.x, "z": player.global_position.z, "yaw": player.rotation.y,
			"screen": game.ui.screen, "panels": game.ui.panels.size(), "paused_title": game.ui.top_panel().title if game.ui.top_panel() != null else "",
			"hint": game.ui.hud.look_hint.visible, "missing": player.look_missing(), "focused": player.focused, "prompt": game.ui.hud.prompt.text, "pitch": player.head.rotation.x, "buttons": buttons,
		}
		JavaScriptBridge.eval("window.__lr=" + JSON.stringify(state))
	return true

## Real events through the viewport, no click anywhere: entering the lab captures the pointer, J
## opens the journal, Esc closes it; the pointer must be captured again and the pause panel must
## not open.
func _check_recapture(game: Node) -> bool:
	game.ui.enter_lab()
	await get_tree().create_timer(0.2).timeout
	var captured_first: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var journal := InputEventKey.new()
	journal.keycode = KEY_J
	journal.physical_keycode = KEY_J
	journal.pressed = true
	get_viewport().push_input(journal)
	await get_tree().create_timer(0.3).timeout
	var panel_open: bool = game.ui.top_panel() != null
	var visible_while_open: bool = Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	var close := InputEventKey.new()
	close.keycode = KEY_ESCAPE
	close.physical_keycode = KEY_ESCAPE
	close.pressed = true
	get_viewport().push_input(close)
	await get_tree().create_timer(0.5).timeout
	var recaptured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var no_pause: bool = game.ui.top_panel() == null
	print("QA recapture: entered_captured=%s panel_open=%s visible_while_open=%s recaptured=%s no_pause_panel=%s" % [captured_first, panel_open, visible_while_open, recaptured, no_pause])
	return captured_first and panel_open and visible_while_open and recaptured and no_pause

## Every way a panel can close, on a real display with no click in between: afterwards the pointer
## must be captured and a mouse motion pushed through the viewport must turn the player.
func _look_paths(game: Node, driver) -> bool:
	var state := {"ok": true}
	var report := func(name: String) -> void:
		await get_tree().create_timer(0.6).timeout
		var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		var yaw: float = game.player.rotation.y
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(60, 0)
		get_viewport().push_input(motion)
		await get_tree().process_frame
		var turned: bool = not is_equal_approx(yaw, game.player.rotation.y)
		var hint: bool = game.ui.hud.look_hint.visible
		var ok: bool = captured and turned and not hint and game.ui.top_panel() == null
		print("QA look %s: mode=%d captured=%s look_turns=%s hint_visible=%s panels_empty=%s -> %s" % [name, Input.mouse_mode, captured, turned, hint, game.ui.top_panel() == null, "OK" if ok else "FAIL"])
		state["ok"] = state["ok"] and ok
	var press_button := func(text: String) -> void:
		for button in (game.ui.top_panel().root if game.ui.top_panel() != null else game.ui).find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and button.text == text:
				button.pressed.emit()
				return
		push_error("No visible button: " + text)
		state["ok"] = false
	var key := func(code: Key) -> void:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = true
		get_viewport().push_input(event)
	await _open_title_by_input()
	await report.call("clock in (button)")
	await driver.use_station("qc")
	press_button.call("Close")
	await report.call("QC panel closed by its Close button")
	await driver.use_station("qc")
	key.call(KEY_ESCAPE)
	await report.call("QC panel closed by Esc")
	await driver.use_station("qc")
	await get_tree().create_timer(0.3).timeout
	game.ui.close_all()
	await report.call("QC panel closed automatically")
	key.call(KEY_J)
	await get_tree().create_timer(0.3).timeout
	press_button.call("Close")
	await report.call("journal closed by its Close button")
	key.call(KEY_ESCAPE)
	await get_tree().create_timer(0.3).timeout
	press_button.call("Resume")
	await report.call("pause -> Resume")
	key.call(KEY_ESCAPE)
	await get_tree().create_timer(0.3).timeout
	key.call(KEY_ESCAPE)
	await report.call("pause closed by Esc")
	await driver.complete_qc()
	await report.call("QC completed (automatic close)")
	await driver.receive()
	await report.call("receiving panel closed")
	await driver.place_rack()
	await driver.scan("SPC-1001A")
	press_button.call("Exit")
	await report.call("accession panel closed by Exit")
	await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"])
	await report.call("accession decided + order of draw confirmed (automatic closes)")
	game.ui.close_all()
	await get_tree().create_timer(0.3).timeout
	await driver.process_first_order()
	await driver.open_report()
	press_button.call("Close")
	await report.call("report panel closed by its Close button")
	return state["ok"]

## Shared by rendered QA and integration tests: every task action calls the
## same public callback that the corresponding in-game button uses.
func _open_title_by_input() -> void:
	var game: Node = get_tree().root.get_node("Game")
	var ui: Node = game.ui
	for text in ["Start Shift", "Clock in"]:
		var snapshot: Array = ui.find_children("*", "Button", true, false)
		for button in snapshot:
			if button.visible and button.text == text:
				button.pressed.emit()
				await get_tree().create_timer(0.05).timeout
				break

func _probe_input() -> void:
	var game: Node = get_tree().root.get_node("Game")
	var player: Player = game.player
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var move_event := InputEventKey.new()
	move_event.keycode = KEY_W
	move_event.pressed = true
	get_viewport().push_input(move_event)
	await get_tree().create_timer(0.45).timeout
	get_viewport().push_input(move_event)
	move_event.pressed = false
	var mouse_event := InputEventMouseMotion.new()
	mouse_event.relative = Vector2(40, -30)
	get_viewport().push_input(mouse_event)
	await get_tree().process_frame
	var pause_key := InputEventKey.new()
	pause_key.keycode = KEY_ESCAPE
	pause_key.pressed = true
	get_viewport().push_input(pause_key)
	await get_tree().create_timer(0.25).timeout
	var pause_open: bool = game.ui.screen == "lab" and game.ui.top_panel() != null
	get_viewport().push_input(pause_key)
	pause_key.pressed = false
	var journal_key := InputEventKey.new()
	journal_key.keycode = KEY_J
	journal_key.pressed = true
	get_viewport().push_input(journal_key)
	await get_tree().create_timer(0.25).timeout
	var elapsed_with_journal: float = game.engine.get_snapshot().elapsedSec
	await get_tree().create_timer(1.05).timeout
	var elapsed_after_pause: float = game.engine.get_snapshot().elapsedSec
	get_viewport().push_input(journal_key)
	journal_key.pressed = false
	await get_tree().process_frame
	var journal_open: bool = game.ui.top_panel() != null
	var timer_frozen: bool = elapsed_after_pause <= elapsed_with_journal + 0.2
	if timing_path != "":
		var timing := FileAccess.open(timing_path, FileAccess.WRITE)
		timing.store_string(JSON.stringify({"start": "probe", "end": str(player.global_position), "yaw": player.rotation.y, "pause": pause_open, "journal": journal_open, "frozen": timer_frozen, "ok": pause_open and journal_open and timer_frozen}))
		timing.close()

class Driver extends RefCounted:
	var game: Node

	func _init(value: Node) -> void:
		game = value

	func settle() -> void:
		await game.get_tree().create_timer(0.4).timeout

	func use_station(id: String) -> void:
		var station: Node3D = game.world.stations[id]
		for child in station.get_children():
			if child is Interactable and not child is Slot:
				game.player.try_interact(child)
				await settle()
				return
		push_error("Station has no interaction target: " + id)

	func complete_qc() -> void:
		await use_station("qc")
		var panel = game.world.stations.qc.panel
		panel.select_tab("COAG")
		panel.choose_point(0)
		panel.choose_action("1_3s")
		panel.repeat_control()
		panel.choose_point(99)
		panel.choose_action("accept")
		for id in ["CHEM", "HEMA"]:
			panel.select_tab(id)
			panel.choose_point(0)
			panel.choose_action("accept")
		panel.complete()
		await settle()

	func open_report() -> void:
		await use_station("report")

	func callback(test: String) -> void:
		var panel = game.world.stations.report.panel
		panel.open_callback(test)
		for step in range(3):
			panel.callback_panel.choose(0)

	func close_report() -> void:
		game.ui.close_all()
		await settle()

	func ray_use(station_id: String, target: Interactable) -> Object:
		var station: StationBase = game.world.stations[station_id]
		game.player.teleport_to(station.to_global(station.data.stand), station.global_rotation.y)
		var aim := target.to_global(Vector3(0, 0.08, 0))
		game.player.camera.look_at(aim, Vector3.UP)
		await game.get_tree().physics_frame
		game.player.ray.force_raycast_update()
		var hit = game.player.aim_target()
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = true
		game.player._unhandled_input(event)
		return hit

	func receive() -> void:
		await use_station("receiving")
		game.world.stations.receiving.receive_samples()
		await settle()

	func carry(item: LabItem, kind: String, arg: String = "") -> bool:
		game.player.try_interact(item)
		if game.player.held != item:
			return false
		var anchor: Slot = game.world.specimens.get_slot(kind, arg)
		game.player.try_interact(anchor)
		return anchor.item == item and game.player.held == null

	func place_rack() -> bool:
		return await carry(game.world.specimens.rack, "accession_rack")

	func scan(specimen_id: String) -> void:
		await carry(game.world.specimens.items[specimen_id], "scanner")
		await game.get_tree().create_timer(1.1).timeout

	func spin(specimen_id: String, minutes: int) -> bool:
		if not await carry(game.world.specimens.items[specimen_id], "rotor", "0"):
			return false
		if not await carry(game.world.specimens.balance, "rotor", "6"):
			return false
		var centrifuge = game.world.stations.centrifuge
		centrifuge.select_preset(3000, minutes)
		await centrifuge.start_spin()
		return game.world.specimens.items[specimen_id].spun

	func aliquot(specimen_id: String) -> void:
		await carry(game.world.specimens.items[specimen_id], "aliquot_holder")
		game.world.stations.aliquot.open_pipette()
		await settle()

	func run_analyzer(item: LabItem, analyzer: String) -> bool:
		if not await carry(item, "analyzer_port", analyzer):
			return false
		await game.world.stations[analyzer.to_lower()].run_sample()
		return game.world.specimens.get_slot("analyzer_port", analyzer).item == null

	func accession_order(decisions: Array, draw_order: Array) -> bool:
		if not await place_rack():
			return false
		for decision in decisions:
			await scan(decision.specimenId)
			var verify = game.ui.top_panel().body
			verify.check_button.pressed.emit()
			await game.get_tree().process_frame
			if decision.accepted:
				verify.accept_button.pressed.emit()
			else:
				verify.reject_button.pressed.emit()
				await game.get_tree().process_frame
				verify.reason_buttons[decision.reason].pressed.emit()
			await settle()
		if draw_order.size() > 1:
			var draw = game.ui.top_panel().body
			for tube in draw_order:
				draw.tube_buttons[tube].pressed.emit()
				await game.get_tree().process_frame
			await draw.confirm()
			await settle()
		for specimen in game.engine.get_snapshot().activeOrder.specimens:
			if specimen.status == "collected":
				return false
		return true

	## Performs one aliquot attempt through the rig's public API. `technique` overrides: dial, press,
	## depth (m under the surface), release_sec, tilt_draw, tilt_dispense, wall_offset, blowout, eject,
	## keep_tip, stop_at ("immersed" or "drawn").
	func pipette(technique := {}) -> void:
		var station = game.world.stations.aliquot
		_pipette_run(station.rig, technique)
		if technique.get("stop_at", "") != "" and is_instance_valid(station.panel):
			station.panel.hold_plunger()
		await settle()

	## Every target is approached from above: up to the travel height, across, then down.
	func _pipette_move(rig: PipetteRig, target: Vector3) -> void:
		rig.move_end_to(Vector3(rig.end.x, 1.12, rig.end.z))
		rig.move_end_to(Vector3(target.x, 1.12, target.z))
		rig.move_end_to(target)

	func _pipette_run(rig: PipetteRig, technique: Dictionary) -> void:
		var over_waste := PipetteRig.WASTE + Vector3(0, PipetteRig.WASTE_SIZE.y + 0.03, 0)
		if rig.sim.has_tip and rig.sim.tip_used and not technique.get("keep_tip", false):
			_pipette_move(rig, over_waste)
			rig.eject()
		rig.set_dial(technique.get("dial", 500))
		if not rig.sim.has_tip:
			var over_box := PipetteRig.TIP_BOX + Vector3(0, PipetteRig.TIP_BOX_SIZE.y + 0.05, 0)
			_pipette_move(rig, over_box)
			rig.move_end_to(over_box - Vector3(0, 0.06, 0))
			rig.move_end_to(rig.end + Vector3(0, 0.15, 0))
		var tube_top := PipetteRig.HOLDER + Vector3(0, PipetteRig.TUBE_RIM_H + 0.03, 0)
		_pipette_move(rig, tube_top)
		var press: float = technique.get("press", 1.0)
		rig.step_plunger(press, 0.2, press > 1.0)
		var dip_y: float = PipetteRig.HOLDER.y + PipetteSim.COLUMN_BOTTOM_H + rig.sim.level_height() - technique.get("depth", 0.015)
		_pipette_move(rig, Vector3(PipetteRig.HOLDER.x, dip_y, PipetteRig.HOLDER.z))
		if technique.get("stop_at", "") == "immersed":
			return
		rig.set_tilt(technique.get("tilt_draw", 0.0))
		rig.step_plunger(0.0, technique.get("release_sec", 0.8))
		rig.set_tilt(0.0)
		if technique.get("stop_at", "") == "drawn":
			return
		_pipette_move(rig, tube_top)
		_pipette_move(rig, PipetteRig.CUP + Vector3(technique.get("wall_offset", PipetteRig.CUP_OPEN_R - 0.002), 0.02, 0))
		rig.set_tilt(technique.get("tilt_dispense", 20.0))
		rig.step_plunger(1.0, 0.2)
		if technique.get("blowout", true):
			rig.step_plunger(1.25, 0.1, true)
		rig.step_plunger(0.0, 0.2)
		rig.set_tilt(0.0)
		rig.move_end_to(Vector3(rig.end.x, 1.12, rig.end.z))
		if technique.get("eject", true):
			_pipette_move(rig, over_waste)
			rig.eject()

	func dispense_cup(specimen_id: String) -> LabItem:
		await aliquot(specimen_id)
		await pipette()
		await settle()
		return game.world.specimens.cups.get(specimen_id)

	func process_first_order() -> bool:
		await receive()
		if not await accession_order([
			{"specimenId": "SPC-1001A", "accepted": true},
			{"specimenId": "SPC-1001B", "accepted": true},
		], ["GOLD_SST", "LAVENDER_EDTA"]):
			return false
		if not await spin("SPC-1001A", 10):
			return false
		var cup: LabItem = await dispense_cup("SPC-1001A")
		if cup == null or not await run_analyzer(cup, "CHEM"):
			return false
		return await run_analyzer(game.world.specimens.items["SPC-1001B"], "HEMA")

	func finish_first_order() -> void:
		await open_report()
		await callback("BMP")
		var panel = game.world.stations.report.panel
		panel.release("BMP")
		panel.release("CBC")
		panel.close_order()
		await settle()

	func process_second_order() -> bool:
		await receive()
		if not await accession_order([{"specimenId": "SPC-1002A", "accepted": true}], []):
			return false
		if not await spin("SPC-1002A", 15):
			return false
		var cup: LabItem = await dispense_cup("SPC-1002A")
		return cup != null and await run_analyzer(cup, "COAG")

	func finish_second_order() -> void:
		await open_report()
		await callback("PT_INR")
		var panel = game.world.stations.report.panel
		panel.release("PT_INR")
		panel.close_order()
		await settle()

	func process_third_order() -> bool:
		await receive()
		if not await accession_order([
			{"specimenId": "SPC-1003A", "accepted": true},
			{"specimenId": "SPC-1003B", "accepted": false, "reason": "label_mismatch"},
		], ["GOLD_SST", "LAVENDER_EDTA"]):
			return false
		return await run_analyzer(game.world.specimens.items["SPC-1003A"], "HEMA")

	func finish_third_order() -> void:
		await open_report()
		var panel = game.world.stations.report.panel
		panel.release("CBC")
		panel.recollect("BMP")
		panel.close_order()
		await settle()

	func full_shift() -> bool:
		await complete_qc()
		if not await process_first_order():
			return false
		await finish_first_order()
		if not await process_second_order():
			return false
		await finish_second_order()
		if not await process_third_order():
			return false
		await finish_third_order()
		return game.engine.get_snapshot().status == "complete"
