class_name LabHUD extends Control

var objective: Button
var chips := {}
var order_card: VBoxContainer
var tray: VBoxContainer
var prompt: Label
var held_label: Label
var look_hint: Label
var critical_pulse: Panel
var _refresh_left := 0.0
var _top_backing: Panel
var _card_backing: Panel
var _hint_backing: Panel
var _prompt_backing: Panel
var _held_backing: Panel
var waypoint: WaypointCue
var _snapshot: Dictionary = {}

## The cue shows only in the lab with no panel open and the camera not focused on a station.
func _update_waypoint() -> void:
	var player = Game.player
	if _snapshot.is_empty() or player == null or player.focused or Game.ui.top_panel() != null:
		waypoint.visible = false
		return
	waypoint.update_for(_snapshot, player.global_position, player.rotation.y)

func _backing() -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", ThemeBuilder._box(Color(ThemeBuilder.BG, 0.82), ThemeBuilder.BORDER, 1, 6, 0))
	add_child(panel)
	return panel

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	critical_pulse = Panel.new()
	critical_pulse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	critical_pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := StyleBoxFlat.new()
	border.bg_color = Color.TRANSPARENT
	border.border_color = ThemeBuilder.RED
	border.set_border_width_all(26)
	critical_pulse.add_theme_stylebox_override("panel", border)
	add_child(critical_pulse)
	_top_backing = _backing()
	_top_backing.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top_backing.offset_left = 8
	_top_backing.offset_right = -8
	_top_backing.offset_top = 6
	_top_backing.offset_bottom = 84
	_card_backing = _backing()
	var top := UiBits.row()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 12
	add_child(top)
	var tag := UiBits.text("Shift 01 · 07:00", "Muted")
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tag.custom_minimum_size.x = 165
	top.add_child(tag)
	objective = UiBits.button("BAY 7\nLoading shift…", func(): Game.ui.open_journal(Game.ui.journal_tab_for_objective()))
	objective.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objective.custom_minimum_size = Vector2(420, 64)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(objective)
	for key in ["accuracy", "tat", "integrity"]:
		var l := UiBits.text(_chip_name(key) + "\n100", "Numeric", 17)
		l.custom_minimum_size.x = 95
		l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		chips[key] = l
		top.add_child(l)
	top.add_child(UiBits.button("J", func(): Game.ui.open_journal()))
	top.add_child(UiBits.button("II", func(): Game.ui.open_pause()))
	order_card = UiBits.column()
	order_card.position = Vector2(18, 115)
	order_card.custom_minimum_size.x = 260
	add_child(order_card)
	tray = UiBits.column()
	tray.position = Vector2(18, 300)
	tray.custom_minimum_size.x = 240
	add_child(tray)
	var dot := ColorRect.new()
	dot.color = ThemeBuilder.FG
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.size = Vector2(4, 4)
	dot.position -= Vector2(2, 2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	_prompt_backing = _backing()
	_prompt_backing.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt_backing.offset_top = 21
	_prompt_backing.offset_bottom = 55
	_prompt_backing.visible = false
	prompt = UiBits.text("")
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt.position = Vector2(-250, 25)
	prompt.size.x = 500
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(prompt)
	_hint_backing = _backing()
	_hint_backing.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint_backing.offset_left = -120
	_hint_backing.offset_right = 120
	_hint_backing.offset_top = 58
	_hint_backing.offset_bottom = 96
	look_hint = UiBits.text("Click to look around")
	look_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	look_hint.position = Vector2(-200, 65)
	look_hint.size.x = 400
	look_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(look_hint)
	var hint_text := "WASD move · Mouse look · E/Click use · Q put back · J journal · H help · Esc pause"
	var hint_backing := _backing()
	hint_backing.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint_backing.offset_left = 8
	hint_backing.offset_right = 8 + 12 + Fonts.regular().get_string_size(hint_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 12
	hint_backing.offset_top = -46
	hint_backing.offset_bottom = -10
	var hint := UiBits.text(hint_text, "Muted")
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(20, -41)
	hint.size.x = 900
	add_child(hint)
	waypoint = WaypointCue.new()
	waypoint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	waypoint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	waypoint.grow_vertical = Control.GROW_DIRECTION_BOTH
	waypoint.offset_top = -120
	waypoint.offset_bottom = -120
	add_child(waypoint)
	_held_backing = _backing()
	_held_backing.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	held_label = UiBits.text("")
	held_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	held_label.position = Vector2(-450, -85)
	held_label.size.x = 430
	held_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(held_label)

func set_prompt(value) -> void:
	prompt.text = "" if value == null else str(value)
	_prompt_backing.visible = prompt.text != ""
	if _prompt_backing.visible:
		var half := (_text_width(prompt) + 28.0) / 2.0
		_prompt_backing.offset_left = -half
		_prompt_backing.offset_right = half

func _text_width(label: Label) -> float:
	var font := label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x

func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_left -= delta
	if _refresh_left <= 0:
		_refresh_left = 0.5
		refresh(Game.engine.get_snapshot(), false)
	look_hint.visible = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.ui.is_blocking() and not (Game.player != null and Game.player.focused)
	_hint_backing.visible = look_hint.visible
	_card_backing.visible = order_card.get_child_count() > 0
	if _card_backing.visible:
		var bottom: float = order_card.position.y + order_card.get_combined_minimum_size().y
		if tray.get_child_count() > 0:
			bottom = maxf(bottom, tray.position.y + tray.get_combined_minimum_size().y)
		_card_backing.position = Vector2(8, order_card.position.y - 8)
		_card_backing.size = Vector2(280, bottom - order_card.position.y + 16)
	_update_waypoint()
	critical_pulse.modulate.a = 0.65 + 0.30 * sin(TAU * Time.get_ticks_msec() / 1400.0)
	held_label.text = ""
	if Game.player != null and Game.player.held != null:
		var item = Game.player.held
		var name := ""
		match item.kind:
			"rack": name = "Specimen rack"
			"balance": name = "Balance tube"
			"cup": name = Copy.TEST_LABEL.get(item.test, item.test) + " cup"
			_: name = Rules.tube_label(item.tube)
		var parts: Array[String] = [name]
		if item.kind == "tube" and item.test != "":
			parts.append(Copy.TEST_LABEL.get(item.test, item.test))
		held_label.text = "Holding: %s — Q to put back" % " · ".join(parts)
	_held_backing.visible = held_label.text != ""
	if _held_backing.visible:
		var held_width := _text_width(held_label) + 28.0
		_held_backing.offset_right = -12
		_held_backing.offset_left = -12 - held_width
		_held_backing.offset_top = -92
		_held_backing.offset_bottom = -56

func refresh(snapshot: Dictionary, rebuild_order := true) -> void:
	_snapshot = snapshot
	if objective == null:
		return
	var obj: Dictionary = snapshot["objective"]
	objective.text = "%s\n%s" % [Copy.STATION_LABELS.get(obj["station"], "BAY 7"), obj["text"]]
	var metrics: Dictionary = snapshot["metrics"]
	for key in chips:
		var value: float = metrics[key]
		var l: Label = chips[key]
		var display := str(roundi(value))
		if key == "tat":
			var sec := int(snapshot["elapsedSec"])
			display = "%02d:%02d" % [sec / 60, sec % 60]
		l.text = _chip_name(key) + "\n" + display
		l.add_theme_color_override("font_color", ThemeBuilder.RED if value < 75 else (ThemeBuilder.AMBER if value < 90 else ThemeBuilder.FG))
	if not rebuild_order:
		return
	UiBits.clear(order_card)
	UiBits.clear(tray)
	critical_pulse.visible = false
	var order = snapshot["activeOrder"]
	if order == null:
		return
	var patient: Dictionary = order["patient"]
	order_card.add_child(UiBits.text(patient["name"], "Heading"))
	var priority := UiBits.text(order["priority"])
	priority.add_theme_color_override("font_color", ThemeBuilder.RED if order["priority"] == "STAT" else ThemeBuilder.TEAL)
	order_card.add_child(priority)
	order_card.add_child(UiBits.text("%d%s · MRN %s\n%s" % [patient["age"], patient["sex"], patient["mrn"], patient["location"]]))
	var tests := PackedStringArray()
	for test in order["tests"]:
		tests.append(Copy.TEST_LABEL[test])
	order_card.add_child(UiBits.text(" · ".join(tests)))
	for specimen in order["specimens"]:
		var row := UiBits.row()
		var swatch := ColorRect.new()
		swatch.color = Rules.tube_color(specimen["tube"])
		swatch.custom_minimum_size = Vector2(10, 28)
		row.add_child(swatch)
		row.add_child(UiBits.text(Copy.TEST_LABEL[specimen["test"]] + " · " + tray_status(specimen, order), "Muted"))
		tray.add_child(row)
	for state in order["testStates"]:
		for key in state["criticals"]:
			if not state["criticalReported"].has(key):
				critical_pulse.visible = true

static func _chip_name(key: String) -> String:
	return "TAT" if key == "tat" else key.capitalize()

func tray_status(specimen: Dictionary, order: Dictionary) -> String:
	var state: Dictionary = {}
	for test in order["testStates"]:
		if test["test"] == specimen["test"]:
			state = test
	if specimen["rejected"]:
		return "Recollect" if state.get("recollect", false) else "Rejected"
	if state.get("released", false):
		return "Released"
	if specimen.get("analyzed", false):
		return "Analyzed"
	if specimen.get("loaded", false):
		return "Loaded"
	if specimen.get("aliquoted", false):
		return "Aliquoted"
	if specimen.get("centrifuged", false):
		return "Centrifuged"
	if specimen.get("accessioned", false):
		return "Accessioned"
	return "Collected"