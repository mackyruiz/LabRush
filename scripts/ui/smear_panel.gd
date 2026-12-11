class_name SmearPanel extends VBoxContainer

const CELLS := [
	[28, 30, 8], [58, 22, 7], [88, 34, 9], [124, 24, 8], [156, 36, 7], [188, 22, 9],
	[222, 32, 8], [254, 24, 7], [288, 34, 8], [42, 56, 7], [74, 50, 9], [108, 60, 8],
	[142, 52, 7], [176, 62, 9], [210, 52, 8], [244, 60, 7], [278, 52, 9], [24, 86, 7],
	[56, 92, 8], [90, 84, 7], [122, 96, 8], [158, 86, 9], [192, 96, 7], [226, 86, 8],
	[260, 96, 9], [294, 86, 7], [38, 122, 8], [72, 116, 7], [104, 126, 9], [138, 118, 8],
	[172, 128, 7], [206, 118, 9], [240, 126, 8], [274, 118, 7], [306, 128, 8], [12, 60, 6],
	[310, 60, 6], [12, 112, 6], [310, 112, 6],
]
const PLATELETS := [[20, 18], [70, 78], [150, 16], [200, 78], [240, 12], [300, 96], [96, 138], [266, 140]]
const QUESTIONS := [
	{"prompt": "What RBC morphology do you see?", "options": [
		{"text": "Microcytic, hypochromic RBCs", "explanation": "Small cells with enlarged pale centers fit the low MCV and low Hgb."},
		{"text": "Normal RBC morphology", "explanation": "The cells are small with wide central pallor — not normal."},
		{"text": "Schistocytes", "explanation": "Schistocytes are fragmented cells; these are small and hypochromic."},
	]},
	{"prompt": "The provider asks for a manual WBC differential. What do you do?", "options": [
		{"text": "Escalate to Nguyen, CLS", "explanation": "17 CCR §1030.6 excludes manual leukocyte differentials from MLT scope."},
		{"text": "Perform it yourself", "explanation": "A manual WBC differential is outside California MLT scope. Escalate it."},
	]},
]

class Eyepiece extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(340, 260)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		tooltip_text = "Peripheral smear: small red cells with wide pale centers"
		resized.connect(queue_redraw)

	func _circle(center: Vector2, radius: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in range(96):
			points.append(center + Vector2.from_angle(TAU * i / 96.0) * radius)
		return points

	func _masked_circle(center: Vector2, radius: float, color: Color, mask: PackedVector2Array) -> void:
		for polygon in Geometry2D.intersect_polygons(_circle(center, radius), mask):
			draw_colored_polygon(polygon, color)

	func _draw() -> void:
		var radius := minf(size.x, size.y) * 0.5 - 4.0
		if radius <= 0.0:
			return
		var center := size * 0.5
		var scale_factor := radius / 160.0
		var mask := _circle(center, radius)
		draw_colored_polygon(mask, Color("582c43"))
		# Intersect every cell layer with the eyepiece, including edge cells.
		for cell in SmearPanel.CELLS:
			var pos := center + (Vector2(cell[0], cell[1]) - Vector2(160, 75)) * scale_factor
			var r: float = cell[2] * scale_factor
			_masked_circle(pos, r + 0.5 * scale_factor, Color("b0193f"), mask)
			_masked_circle(pos, r - 0.5 * scale_factor, Color("f2a0b4"), mask)
			_masked_circle(pos, r * 0.32, Color("fbe3ea"), mask)
		for dot in SmearPanel.PLATELETS:
			_masked_circle(center + (Vector2(dot[0], dot[1]) - Vector2(160, 75)) * scale_factor, 1.6 * scale_factor, Color("ffd9e2"), mask)
		draw_arc(center, radius + 2.0, 0, TAU, 128, Color("2b4a6f"), 4.0, true)

var _engine
var _ui
var _order_id := ""
var _test := "CBC"
var _refresh := Callable()
var _handle
var _answers := [-1, -1]
var _feedback: VBoxContainer
var _buttons: Array = []
var _closed := true

func configure(test := "CBC", refresh := Callable()) -> SmearPanel:
	_test = test
	_refresh = refresh
	return self

func open():
	if not _closed:
		return _handle
	_engine = Game.engine
	_ui = Game.ui
	var order = _engine.get_snapshot().get("activeOrder")
	_order_id = str(order.get("id", "")) if order is Dictionary else ""
	_closed = false
	_answers = [-1, -1]
	_buttons.clear()
	UiBits.clear(self)
	add_theme_constant_override("separation", 12)
	add_child(Eyepiece.new())
	for question in range(QUESTIONS.size()):
		add_child(UiBits.text(QUESTIONS[question]["prompt"]))
		var group: Array = []
		for index in range(QUESTIONS[question]["options"].size()):
			var b := UiBits.button(QUESTIONS[question]["options"][index]["text"], choose.bind(question, index))
			b.toggle_mode = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			add_child(b)
			group.append(b)
		_buttons.append(group)
	_feedback = UiBits.column()
	add_child(_feedback)
	add_child(UiBits.button("Add comment", add_comment, "BtnPrimary"))
	_handle = _ui.open_panel("RBC morphology review", self, [UiBits.button("Skip review", skip_review)], {"full": true, "on_close": func(): _closed = true})
	return _handle

func _current() -> bool:
	if _closed or Game.engine != _engine or Game.ui != _ui:
		return false
	var order = _engine.get_snapshot().get("activeOrder")
	return order is Dictionary and str(order.get("id", "")) == _order_id

func choose(question: int, index: int) -> void:
	if not _current() or question < 0 or question >= QUESTIONS.size() or index < 0 or index >= QUESTIONS[question]["options"].size():
		return
	_answers[question] = index
	for option_index in range(_buttons[question].size()):
		_buttons[question][option_index].set_pressed_no_signal(option_index == index)
	var explanation: String = QUESTIONS[question]["options"][index]["explanation"]
	if question == 0 and index != 0 and _feedback.get_child_count() == 0:
		_feedback.add_child(UiBits.text(explanation, "Muted"))
	elif question == 1 and index != 0:
		_engine.apply_penalty("out_of_scope_diff", explanation)
		var card := UiBits.card("CA scope", explanation)
		card.modulate = ThemeBuilder.RED
		_feedback.add_child(card)

func add_comment() -> void:
	if not _current():
		return
	if _answers.has(-1):
		_ui.toast("Answer both questions first.", "warn")
	elif _answers == [0, 0]:
		_engine.set_test_comment(_test, "Microcytic RBCs; manual WBC differential deferred to CLS")
		_ui.toast("Comment added to the CBC report.", "success")
		_ui.close_panel(_handle)
		if _refresh.is_valid() and Game.engine == _engine:
			_refresh.call()
	else:
		_ui.toast("The comment needs both answers correct.", "error")

func skip_review() -> void:
	if not _closed and Game.ui == _ui:
		_ui.close_panel(_handle)
