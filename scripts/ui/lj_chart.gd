class_name LjChart
extends Control

signal point_chosen(point: int)
signal repeat_requested

const CHART := Rect2(30, 38, 600, 190)
const MAX_SD := 3.6
var tab: Dictionary = {}
var analyzer := "CHEM"

func configure(id: String, state: Dictionary) -> void:
	analyzer = id
	tab = state
	custom_minimum_size = Vector2(660, 242)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var levels: Array = tab.get("def", {}).get("levels", [])
	for index in range(levels.size()):
		var level: Dictionary = levels[index]
		_add_point(index, _point(index + 1, clampf(float(level.sd), -MAX_SD, MAX_SD)), "Level %s · %+.1f SD" % [Rules.fmt_num(level.level), level.sd])
	if tab.get("repeatShown", false) and tab.get("def", {}).has("repeat"):
		var repeat: Dictionary = tab.def.repeat
		_add_point(99, _point(2, repeat.sd), "Repeat control · %+.1f SD" % repeat.sd)
	if tab.get("failFlagged", false) and not tab.get("repeatShown", false):
		var button := Button.new()
		button.text = "Repeat control"
		button.theme_type_variation = &"BtnAmber"
		button.position = Vector2(CHART.end.x - 190, CHART.end.y - 57)
		button.size = Vector2(180, 44)
		button.pressed.connect(func(): repeat_requested.emit())
		add_child(button)
	queue_redraw()

func _point(run: int, sd: float) -> Vector2:
	return Vector2(CHART.position.x + 110 + (run - 1) * 130, CHART.position.y + CHART.size.y / 2 - sd / MAX_SD * CHART.size.y / 2)

func _add_point(index: int, position_: Vector2, description: String) -> void:
	var button := Button.new()
	button.name = "point-repeat" if index == 99 else "point-%s" % tab.def.levels[index].level
	button.position = position_ - Vector2(13, 13)
	button.size = Vector2(26, 26)
	button.custom_minimum_size = Vector2(26, 26)
	button.tooltip_text = description
	button.flat = true
	for style in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	button.pressed.connect(func(): point_chosen.emit(index))
	add_child(button)

func _text(position_: Vector2, text: String, color: Color, centered := false, font_size := 14) -> void:
	var font: Font = Fonts.bold()
	var x := position_.x - (font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2 if centered else 0.0)
	draw_string(font, Vector2(x, position_.y + font.get_ascent(font_size)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _draw() -> void:
	draw_rect(CHART, Color("#0e1a2b"))
	draw_rect(CHART, ThemeBuilder.BORDER, false, 1)
	for sd in [1, 2, 3, -1, -2, -3, 0]:
		var y := _point(1, sd).y
		var color := ThemeBuilder.TEAL if sd == 0 else (ThemeBuilder.RED if absi(sd) == 3 else ThemeBuilder.BORDER)
		color.a = 0.9 if sd == 0 else 0.8
		draw_line(Vector2(CHART.position.x, y), Vector2(CHART.end.x, y), color, 2.0 if sd == 0 else (1.5 if absi(sd) == 3 else 1.0))
		_text(Vector2(CHART.position.x - 14, y - 8), "+%s" % sd if sd > 0 else str(sd), ThemeBuilder.MUTED, true)
	_text(CHART.position + Vector2(10, 6), analyzer, ThemeBuilder.TEAL_SOFT, false, 16)
	for run in range(1, 4):
		_text(Vector2(_point(run, 0).x, CHART.end.y - 14), str(run), ThemeBuilder.MUTED, true)
	var definition: Dictionary = tab.get("def", {})
	var levels: Array = definition.get("levels", [])
	if levels.is_empty():
		_text(CHART.get_center() - Vector2(0, 10), "No control data", ThemeBuilder.MUTED, true, 16)
	for index in range(levels.size()):
		var level: Dictionary = levels[index]
		var fail: bool = definition.get("fail", {}).get("level", -1) == level.level
		var point := _point(index + 1, clampf(float(level.sd), -MAX_SD, MAX_SD))
		_dot(point, ThemeBuilder.RED if fail and not tab.get("failFlagged", false) else ThemeBuilder.TEAL)
		_text(point - Vector2(0, 26), "%+.1f SD" % level.sd if level.sd > 0 else "%.1f SD" % level.sd, ThemeBuilder.RED if fail else ThemeBuilder.FG, true)
		if level.sd > MAX_SD:
			draw_colored_polygon(PackedVector2Array([point + Vector2(-4, -8), point + Vector2(4, -8), point + Vector2(0, -16)]), ThemeBuilder.RED)
	if definition.has("repeat") and tab.get("repeatShown", false):
		var point := _point(2, definition.repeat.sd)
		_dot(point, ThemeBuilder.GREEN)
		_text(point - Vector2(0, 26), "+%.1f SD · repeat" % definition.repeat.sd, ThemeBuilder.GREEN, true)

func _dot(point: Vector2, color: Color) -> void:
	draw_circle(point, 9, color, true, -1.0, true)
	draw_arc(point, 9, 0, TAU, 32, Color(1, 1, 1, 0.85), 2, true)
