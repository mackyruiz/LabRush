class_name OrderOfDrawPanel extends VBoxContainer
## ORDER OF DRAW panel — port of AccessionScene.renderOrderOfDraw / confirmOrder.
## draw_order is the station's array (by reference) so selections survive close.

signal submitted(draw_order: Array)

const WRONG_ORDER_DELAY := 1.7

var order: Dictionary
var draw_order: Array
var tubes: Array = []
var tube_buttons := {}
var selected_label: Label
var submitting := false
var _delay: Timer

func _init(order_view: Dictionary, draw_order_value: Array) -> void:
	order = order_view
	draw_order = draw_order_value
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_meta("help_key", "accession")
	for specimen in order["specimens"]:
		if not tubes.has(specimen["tube"]):
			tubes.append(specimen["tube"])
	_delay = Timer.new()
	_delay.one_shot = true
	_delay.wait_time = WRONG_ORDER_DELAY
	add_child(_delay)
	_rebuild()

func select(tube: String) -> void:
	if submitting or draw_order.has(tube):
		return
	draw_order.append(tube)
	Game.sfx("click")
	_rebuild()

func undo() -> void:
	if submitting:
		return
	draw_order.pop_back()
	_rebuild()

func confirm() -> void:
	if submitting:
		return
	if draw_order.size() != tubes.size():
		Game.ui.banner("Place every tube in the draw order first.", "oops")
		return
	var expected: Array = Rules.correct_order_of_draw(tubes)
	var correct := true
	for index in tubes.size():
		if draw_order[index] != expected[index]:
			correct = false
	submitting = true
	if correct:
		submitted.emit(draw_order.duplicate())
		return
	Game.ui.banner("Correct order: %s" % _joined(expected), "oops")
	# A child timer dies with this panel, so closing it can never dispatch late.
	_delay.start()
	await _delay.timeout
	submitted.emit(draw_order.duplicate())

func _joined(list: Array) -> String:
	var names: PackedStringArray = []
	for tube in list:
		names.append(Rules.tube_short(tube))
	return " → ".join(names)

func _rebuild() -> void:
	for child in get_children():
		if child != _delay:
			remove_child(child)
			child.queue_free()
	tube_buttons.clear()
	add_child(UiBits.text("Order of draw", "Heading", 24))
	add_child(UiBits.text("Tap the tubes in the order they should be drawn.", "Muted"))
	var row := UiBits.row()
	add_child(row)
	for tube in tubes:
		var b := _tube_button(tube)
		tube_buttons[tube] = b
		row.add_child(b)
	selected_label = UiBits.text("Selected: %s" % _joined(draw_order) if not draw_order.is_empty() else "Nothing selected yet.")
	add_child(selected_label)
	var buttons := UiBits.row()
	add_child(buttons)
	buttons.add_child(UiBits.button("Undo", undo))
	buttons.add_child(UiBits.button("Confirm order", confirm, "BtnPrimary"))

func _tube_button(tube: String) -> Button:
	var button := Button.new()
	button.theme_type_variation = "BtnGhost"
	button.custom_minimum_size = Vector2(190, 120)
	button.pressed.connect(select.bind(tube))
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(column)
	var swatch := ColorRect.new()
	swatch.color = Rules.tube_color(tube)
	swatch.custom_minimum_size = Vector2(34, 56)
	swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(swatch)
	var short := Rules.tube_short(tube)
	var name_label := UiBits.text(short.substr(0, 1).to_upper() + short.substr(1), "", 18)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_label)
	var picked := draw_order.find(tube)
	if picked >= 0:
		var index_label := UiBits.text("#%d" % (picked + 1), "", 16)
		index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		index_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		index_label.add_theme_color_override("font_color", ThemeBuilder.AMBER)
		column.add_child(index_label)
	return button