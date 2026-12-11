class_name PipetteHud extends VBoxContainer
## Original PipetteScene timing/feedback; AliquotStation owns the physical transfer and Exit.

const TARGET := 500.0
const PERFECT := 25.0
const ACCEPT := 50.0
const MAX_VOLUME := 1000.0
const RATE := 250.0

class Gauge extends Control:
	var volume := 0.0
	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_style_box(ThemeBuilder._box(Color("#0e1a2b"), ThemeBuilder.BORDER, 2, 3, 0), rect)
		var inner := rect.grow(-3)
		var band_start := (TARGET - ACCEPT) / MAX_VOLUME
		var band_width := ACCEPT * 2 / MAX_VOLUME
		draw_rect(Rect2(inner.position + Vector2(inner.size.x * band_start, 0), Vector2(inner.size.x * band_width, inner.size.y)), Color(0.024, 0.839, 0.627, 0.25))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(volume / MAX_VOLUME, 0, 1), inner.size.y)), Color(0.18, 0.77, 0.71, 0.75))
		var x := inner.position.x + inner.size.x * TARGET / MAX_VOLUME
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), ThemeBuilder.GREEN, 2)

var volume: float = 0.0:
	set(value):
		volume = value
		if gauge != null:
			_update_display()
var attempts := 0
var overflow_count := 0
var busy := false
var holding := false
var test: String
var fluid: String
var gauge: Gauge
var volume_text: Label
var attempts_text: Label
var aspirate_button: Button
var dispense_button: Button
var reset_button: Button
var _on_dispense: Callable
var _button_held := false

func _init(context: Dictionary, on_dispense: Callable) -> void:
	test = context["test"]
	fluid = context["fluid"]
	_on_dispense = on_dispense
	set_meta("help_key", "pipette")
	set_meta("dock_bottom", true)
	set_meta("dock_height", 380)
	_build()

func _build() -> void:
	add_theme_constant_override("separation", 5)
	add_child(UiBits.text("Pipette 500 µL %s into a sample cup" % fluid, "Muted"))
	gauge = Gauge.new()
	gauge.custom_minimum_size.y = 28
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gauge)
	var reading := UiBits.row()
	reading.add_child(UiBits.text("0", "Muted"))
	volume_text = UiBits.text("0 µL")
	volume_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reading.add_child(volume_text)
	var maximum := UiBits.text("1000 µL", "Muted")
	maximum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reading.add_child(maximum)
	add_child(reading)
	var target_text := UiBits.text("target 500 ±25", "Muted")
	target_text.add_theme_color_override("font_color", ThemeBuilder.GREEN)
	target_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(target_text)
	var controls := UiBits.row()
	aspirate_button = Button.new()
	aspirate_button.text = "Aspirate (hold)"
	aspirate_button.theme_type_variation = "BtnPrimary"
	aspirate_button.focus_mode = Control.FOCUS_NONE
	aspirate_button.button_down.connect(func():
		_button_held = true
		start_aspirate())
	aspirate_button.button_up.connect(func():
		_button_held = false
		stop_aspirate())
	aspirate_button.mouse_exited.connect(func():
		_button_held = false
		stop_aspirate())
	controls.add_child(aspirate_button)
	dispense_button = UiBits.button("Dispense (F)", dispense, "BtnAmber")
	controls.add_child(dispense_button)
	reset_button = UiBits.button("Reset (R)", reset_pipette)
	controls.add_child(reset_button)
	add_child(controls)
	attempts_text = UiBits.text("", "Muted")
	add_child(attempts_text)
	_update_display()

func set_volume(v: float) -> void:
	volume = v

func _is_active() -> bool:
	var top = Game.ui.top_panel() if Game.ui != null else null
	return top != null and top.body == self

func _process(delta: float) -> void:
	if not _is_active():
		holding = false
		return
	if not holding or busy:
		return
	volume = minf(MAX_VOLUME, volume + RATE * delta)
	if volume >= MAX_VOLUME:
		stop_aspirate()
		_overflow()

## Only the pipette actions are consumed; Esc, J, H, etc. keep reaching UIRoot.
func _input(event: InputEvent) -> void:
	if not _is_active():
		return
	if event.is_action_pressed("aspirate"):
		if not event.is_echo():
			start_aspirate()
		get_viewport().set_input_as_handled()
	elif event.is_action_released("aspirate"):
		if not _button_held:
			stop_aspirate()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dispense"):
		if not event.is_echo():
			dispense()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reset_pipette"):
		if not event.is_echo():
			reset_pipette()
		get_viewport().set_input_as_handled()

func start_aspirate() -> void:
	if not busy:
		holding = true

func stop_aspirate() -> void:
	holding = false

func reset_pipette() -> void:
	if busy:
		return
	stop_aspirate()
	volume = 0

func _overflow() -> void:
	overflow_count += 1
	Game.sfx("error")
	if overflow_count > 1:
		Game.engine.apply_penalty("pipette_miss_small", "Overfilled the pipette past 1,000 µL.")
		Game.ui.banner("Overflow again — accuracy penalty.", "oops")
	else:
		Game.ui.banner("Overflow. Reset and try again.", "oops")
	volume = 0

func dispense() -> void:
	if busy:
		return
	stop_aspirate()
	if volume <= 0:
		Game.ui.banner("Aspirate first.", "oops")
		return
	attempts += 1
	var difference := absf(volume - TARGET)
	var result := {"volumeUl": volume, "attempts": attempts, "success": difference <= ACCEPT}
	if difference > ACCEPT:
		Game.sfx("error")
		Game.ui.banner("Oops · %d µL. The cup is rejected — try again." % roundi(volume), "oops")
		_on_dispense.call(result)
		volume = 0
		return
	busy = true
	_update_display()
	Game.sfx("glass2")
	if difference <= PERFECT:
		Game.ui.banner("Perfect · 500 µL in the green band.", "perfect")
	else:
		Game.ui.banner("Good · within 50 µL, small accuracy hit.", "good")
	_on_dispense.call(result)

func _update_display() -> void:
	gauge.volume = volume
	gauge.queue_redraw()
	volume_text.text = "%d µL" % roundi(volume)
	volume_text.add_theme_color_override("font_color", ThemeBuilder.GREEN if absf(volume - TARGET) <= PERFECT else ThemeBuilder.FG)
	attempts_text.text = "Attempts: %d · retry as needed; the first overflow is free" % attempts
	aspirate_button.disabled = busy
	dispense_button.disabled = busy
	reset_button.disabled = busy