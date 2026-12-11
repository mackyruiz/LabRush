class_name AccessionPanel extends VBoxContainer
## ACCESSION verify panel — port of AccessionScene.renderVerify / decide.
## Requisition vs tube label, identifier check, accept / reject with reason.

signal decided(accepted: bool, reason: String)

const REASONS := [
	{"label": "Label mismatch", "reason": "label_mismatch"},
	{"label": "Short draw", "reason": "short_draw"},
	{"label": "Wrong tube", "reason": "wrong_tube"},
]

var order: Dictionary
var specimen: Dictionary
var checked := false
var phase := "verify"
var requisition_dob: Label
var label_dob: Label
var dob_strike: ColorRect
var note: Label
var check_button: Button
var accept_button: Button
var reject_button: Button
var cancel_button: Button
var reason_buttons := {}

func _init(order_view: Dictionary, specimen_view: Dictionary) -> void:
	order = order_view
	specimen = specimen_view
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_meta("help_key", "accession")
	_rebuild()

func mismatch() -> bool:
	return specimen["label"]["dob"] != order["patient"]["dob"]

func _rebuild() -> void:
	UiBits.clear(self)
	reason_buttons.clear()
	accept_button = null
	reject_button = null
	cancel_button = null
	var patient: Dictionary = order["patient"]
	var definition: Dictionary = TestDefs.TESTS[specimen["test"]]
	add_child(UiBits.text("%s · %s" % [patient["name"], definition["name"]]))
	var cards := UiBits.row()
	add_child(cards)
	cards.add_child(_card("Requisition", [["Name", patient["name"]], ["DOB", patient["dob"]], ["MRN", patient["mrn"]]], false))
	cards.add_child(_card("Tube label", [["Name", specimen["label"]["name"]], ["DOB", specimen["label"]["dob"]], ["MRN", specimen["label"]["mrn"]]], true))
	add_child(UiBits.text("Tube: %s   Fill: %.1f mL   Min: %.1f mL" % [definition["tube"].replace("_", " "), specimen["fillMl"], definition["minFillMl"]]))
	note = null
	if checked:
		note = UiBits.text("DOB does not match the requisition." if mismatch() else "Identifiers and fill volume match.")
		note.add_theme_color_override("font_color", ThemeBuilder.RED if mismatch() else ThemeBuilder.GREEN)
		add_child(note)
	else:
		# Same-height blank line, so Accept/Reject do not jump after "Check identifiers".
		add_child(UiBits.text(" "))
	var buttons := UiBits.row()
	add_child(buttons)
	check_button = UiBits.button("Check identifiers", func() -> void:
		checked = true
		_rebuild())
	buttons.add_child(check_button)
	if phase == "reject":
		for entry in REASONS:
			var reason: String = entry["reason"]
			var b := UiBits.button(entry["label"], func() -> void: decided.emit(false, reason), "BtnDanger")
			reason_buttons[reason] = b
			buttons.add_child(b)
		cancel_button = UiBits.button("Cancel", func() -> void:
			phase = "verify"
			_rebuild())
		buttons.add_child(cancel_button)
	else:
		accept_button = UiBits.button("Accept", func() -> void: decided.emit(true, ""), "BtnPrimary")
		buttons.add_child(accept_button)
		reject_button = UiBits.button("Reject", func() -> void:
			phase = "reject"
			_rebuild(), "BtnDanger")
		buttons.add_child(reject_button)
		add_child(UiBits.text("Rejecting a valid, correctly labeled tube costs integrity.", "Muted"))

func _card(title: String, rows: Array, is_label: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := UiBits.column()
	panel.add_child(column)
	column.add_child(UiBits.text(title, "Heading", 24))
	for entry in rows:
		var line := UiBits.row()
		column.add_child(line)
		var key := UiBits.text(entry[0], "Muted")
		key.custom_minimum_size.x = 80
		key.size_flags_horizontal = Control.SIZE_FILL
		key.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(key)
		var value := UiBits.text(entry[1])
		value.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(value)
		if entry[0] == "DOB":
			if is_label:
				label_dob = value
				if checked and mismatch():
					value.add_theme_color_override("font_color", ThemeBuilder.RED)
					dob_strike = ColorRect.new()
					dob_strike.color = ThemeBuilder.RED
					dob_strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
					value.add_child(dob_strike)
					dob_strike.anchor_left = 0.0
					dob_strike.anchor_right = 1.0
					dob_strike.anchor_top = 0.5
					dob_strike.anchor_bottom = 0.5
					dob_strike.offset_left = 0
					dob_strike.offset_right = 0
					dob_strike.offset_top = -1
					dob_strike.offset_bottom = 1
				else:
					dob_strike = null
			else:
				requisition_dob = value
	return panel