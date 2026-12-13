class_name PipetteHud extends VBoxContainer
## In-hand pipette controls and readouts. PipetteRig owns the physics and the 3D bench;
## this turns the mouse into hand movement and shows the dial, plunger and technique steps.

const PLUNGER_PX := 120.0
const STEPS := ["1 Dial 500 µL", "2 Fresh tip", "3 1st stop above the serum", "4 Dip 1–2 cm, release slowly",
	"5 Cup wall: 1st, then 2nd stop", "6 Eject tip in waste"]

## Plunger travel: green line at the first stop, amber at the second.
class PlungerGauge extends Control:
	var value := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(260, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_style_box(ThemeBuilder._box(Color("#0e1a2b"), ThemeBuilder.BORDER, 2, 3, 0), rect)
		var inner := rect.grow(-3)
		var span := PipetteSim.SECOND_STOP
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(value / span, 0.0, 1.0), inner.size.y)), Color(0.18, 0.77, 0.71, 0.75))
		var first := inner.position.x + inner.size.x * PipetteSim.FIRST_STOP / span
		draw_line(Vector2(first, inner.position.y), Vector2(first, inner.end.y), ThemeBuilder.GREEN, 2)
		draw_line(Vector2(inner.end.x - 1, inner.position.y), Vector2(inner.end.x - 1, inner.end.y), ThemeBuilder.AMBER, 2)

var rig: PipetteRig
var dial_text: Label
var tilt_text: Label
var tip_text: Label
var gauge: PlungerGauge
var step_labels: Array[Label] = []
var _thumb_down := false
var _plunger_target := 0.0
var _dock: Control

func _init(rig_value: PipetteRig) -> void:
	rig = rig_value
	set_meta("help_key", "pipette")
	_build()

func _build() -> void:
	add_theme_constant_override("separation", 5)
	var dial_row := UiBits.row()
	dial_row.add_child(UiBits.text("Volume dial", "Muted"))
	dial_row.add_child(_dial_button("−100", -100))
	dial_row.add_child(_dial_button("−10", -10))
	dial_text = UiBits.text("1000 µL")
	dial_text.add_theme_font_override("font", Fonts.bold())
	dial_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	dial_row.add_child(dial_text)
	dial_row.add_child(_dial_button("+10", 10))
	dial_row.add_child(_dial_button("+100", 100))
	tilt_text = UiBits.text("Tilt 0°", "Muted")
	dial_row.add_child(tilt_text)
	add_child(dial_row)
	var gauge_row := UiBits.row()
	gauge_row.add_child(UiBits.text("Plunger", "Muted"))
	gauge = PlungerGauge.new()
	gauge_row.add_child(gauge)
	tip_text = UiBits.text("")
	tip_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	gauge_row.add_child(tip_text)
	add_child(gauge_row)
	var steps := HFlowContainer.new()
	steps.add_theme_constant_override("h_separation", 14)
	for step in STEPS:
		var label := UiBits.text(step, "Muted")
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		steps.add_child(label)
		step_labels.append(label)
	add_child(steps)
	add_child(UiBits.text("Mouse: move · Wheel: up/down · Hold left button and drag: plunger (Shift: 2nd stop) · Q/E: tilt · Right click: eject", "Muted", 16))
	_refresh()

## Keeps the thumb on the plunger at its current travel (the driver's equivalent of holding the button).
func hold_plunger() -> void:
	_thumb_down = true
	_plunger_target = rig.sim.plunger

func _dial_button(label: String, delta: int) -> Button:
	var b := UiBits.button(label, func() -> void: rig.set_dial(rig.sim.setting + delta), "BtnGhost")
	b.focus_mode = Control.FOCUS_NONE
	return b

func _is_active() -> bool:
	var top = Game.ui.top_panel() if Game.ui != null else null
	return top != null and top.body == self

func _dock_panel() -> Control:
	if _dock == null:
		var node := get_parent()
		while node != null and not node is PanelContainer:
			node = node.get_parent()
		_dock = node
	return _dock

## Only mouse input outside the dock and the pipette keys are consumed; Esc, J, H, etc. keep reaching UIRoot.
func _input(event: InputEvent) -> void:
	if not _is_active():
		return
	if event is InputEventMouse:
		var dock := _dock_panel()
		if dock != null and dock.get_global_rect().has_point(event.position):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _thumb_down:
				_thumb_down = false
			return
		_mouse(event)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		if event.is_action("pipette_tilt_left") or event.is_action("pipette_tilt_right") or event.is_action("pipette_blowout"):
			get_viewport().set_input_as_handled()

func _mouse(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _thumb_down:
			_plunger_target += event.relative.y / PLUNGER_PX
		else:
			_aim(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			rig.nudge_height(PipetteRig.WHEEL_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			rig.nudge_height(-PipetteRig.WHEEL_STEP)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_thumb_down = false
			elif rig.sim.has_tip:
				_thumb_down = true
				_plunger_target = rig.sim.plunger
			else:
				Game.ui.banner(PipetteRig.NO_TIP, "warn")
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			rig.eject()

## Moves the tip over the bench: the mouse ray meets the horizontal plane at the tip's height.
func _aim(pos: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var hit = Plane(rig.global_basis.y, rig.global_end()).intersects_ray(cam.project_ray_origin(pos), cam.project_ray_normal(pos))
	if hit != null:
		var local := rig.to_local(hit)
		rig.move_end_to(Vector3(local.x, rig.end.y, local.z))

func _process(delta: float) -> void:
	if not _is_active():
		_thumb_down = false
		return
	var tilt := Input.get_action_strength("pipette_tilt_left") - Input.get_action_strength("pipette_tilt_right")
	if tilt != 0.0:
		rig.set_tilt(rig.tilt_deg + tilt * PipetteRig.TILT_SPEED * delta)
	var blowout := Input.is_action_pressed("pipette_blowout")
	_plunger_target = clampf(_plunger_target, 0.0, PipetteSim.SECOND_STOP if blowout else PipetteSim.FIRST_STOP)
	if _thumb_down:
		rig.step_plunger(_plunger_target, delta, blowout)
	elif rig.sim.plunger > 0.0:
		# Thumb off: the spring returns the plunger; a fast return is a snap.
		rig.step_plunger(0.0, delta, blowout, rig.sim.plunger > 0.05)
	_refresh()

func _refresh() -> void:
	var setting := rig.sim.setting
	dial_text.text = "%04d µL" % setting
	dial_text.add_theme_color_override("font_color", ThemeBuilder.GREEN if setting == PipetteSim.TARGET_UL else ThemeBuilder.FG)
	gauge.value = rig.sim.plunger
	gauge.queue_redraw()
	tilt_text.text = "Tilt %d°" % roundi(rig.tilt_deg)
	tip_text.text = rig.depth_text()
	var current := rig.current_step()
	for i in step_labels.size():
		var number := i + 1
		step_labels[i].text = ("✓ " if number < current else "") + STEPS[i]
		step_labels[i].add_theme_color_override("font_color", ThemeBuilder.TEAL_SOFT if number == current else ThemeBuilder.MUTED)
