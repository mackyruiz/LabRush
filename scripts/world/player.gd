class_name Player
extends CharacterBody3D

const SPEED := 3.2
const SPRINT_SPEED := 5.0
const MOUSE_SENS := 0.0025
const PITCH_LIMIT := deg_to_rad(80.0)
const CAPTURE_SETTLE_FRAMES := 3
## InputEvent.DEVICE_ID_INTERNAL in the engine; it is not exposed to GDScript.
const INTERNAL_DEVICE_ID := -2

var head: Node3D
var camera: Camera3D
var ray: RayCast3D
var hand_anchor: Node3D
var held: LabItem
var focused := false
var _focus_tween: Tween
var _pitch := 0.0
var _step_time := 0.0
var _was_captured := false
var _shake_amount := 0.0
var _shake_left := 0.0
## Last user gesture (click or key press), for the web's transient-activation rule.
var _gesture_msec := -1000000
var _next_attempt_msec := 0
## Esc is physically down (it closes a panel on the press, but a browser ends a pointer lock on the
## release if the lock was taken while the key was still held).
var _escape_down := false
var _escape_msec := 0
var _hovered: Interactable
## Mouse motion is ignored until this process frame (see _begin_capture_settle).
var _look_unlock_frame := 0

func _init() -> void:
	collision_layer = 0
	# The lab floor is flat and every station is made of boxes: nothing is walkable
	# beyond a shallow slope, so a counter edge can never be treated as a ramp.
	floor_max_angle = deg_to_rad(25.0)
	collision_mask = 1
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.75
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = 0.875
	add_child(cs)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = 1.6
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera3D"
	head.add_child(camera)
	ray = RayCast3D.new()
	ray.name = "RayCast3D"
	ray.target_position = Vector3(0, 0, -2.2)
	ray.collision_mask = 1 | 2
	ray.enabled = true
	camera.add_child(ray)
	hand_anchor = Node3D.new()
	hand_anchor.name = "HandAnchor"
	hand_anchor.position = Vector3(0.32, -0.28, -0.55)
	camera.add_child(hand_anchor)

func _ready() -> void:
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

## Any key press or click is a user gesture a browser accepts for pointer lock: capture inside it,
## before anything else handles the event (a movement key still moves, a click still interacts).
func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE):
		_escape_down = event.pressed
		_escape_msec = Time.get_ticks_msec()
	if not LookCapture.is_gesture(event):
		return
	_gesture_msec = Time.get_ticks_msec()
	if event.is_action_pressed("pause") or event.is_action_pressed("journal"):
		return # these open a panel, which frees the pointer again
	if event is InputEventMouseButton and get_viewport().gui_get_hovered_control() != null:
		return # a click on a HUD button is that button's, not a look-around click
	request_look(true)

func _unhandled_input(event: InputEvent) -> void:
	if _blocking() or focused or not _in_lab():
		return
	var pointer = _pointer()
	if event is InputEventMouseMotion and pointer != null and pointer.captured():
		handle_motion(event)
	if event.is_action_pressed("interact"):
		var target = aim_target()
		if held == null or target is Slot:
			try_interact(target)
	elif event.is_action_pressed("return_item"):
		return_held()

func _physics_process(delta: float) -> void:
	var move := Vector2.ZERO
	var sprinting := false
	if not _blocking() and not focused and _in_lab():
		move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		sprinting = Input.is_action_pressed("sprint")
	var direction := basis * Vector3(move.x, 0, move.y)
	var speed := SPRINT_SPEED if sprinting else SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if not is_on_floor():
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * delta
	else:
		velocity.y = 0
	move_and_slide()
	if move.length_squared() > 0 and is_on_floor():
		_step_time += delta
		var interval := 0.33 if sprinting else 0.5
		if _step_time >= interval:
			_step_time -= interval
			var game := _game()
			if game != null and game.has_method("sfx"):
				game.sfx("footstep0%d" % randi_range(0, 3), 0.3)
	else:
		_step_time = 0

func _process(delta: float) -> void:
	var game := _game()
	var pointer = _pointer()
	if pointer != null:
		pointer.observe()
	var captured: bool = pointer != null and pointer.captured()
	if _was_captured and not captured and _in_lab() and not _blocking() and not focused:
		# Pointer lock lost without a panel (alt-tab, web Esc): pause. The pause panel keeps the
		# pointer free; Resume captures it again.
		if game != null and game.ui != null and game.ui.has_method("open_pause"):
			game.ui.open_pause()
	if captured and not _was_captured:
		_begin_capture_settle()
	_was_captured = captured
	request_look(false, true)
	refresh_aim_feedback(captured)
	if _shake_left > 0:
		_shake_left = maxf(0, _shake_left - delta)
		camera.h_offset = randf_range(-_shake_amount, _shake_amount)
		camera.v_offset = randf_range(-_shake_amount, _shake_amount)
	else:
		camera.h_offset = 0
		camera.v_offset = 0

## Highlights what the crosshair is on and shows its prompt. With the pointer not captured
## (menus, the click-to-look state) nothing is targeted.
func refresh_aim_feedback(captured: bool) -> void:
	var game := _game()
	var text := ""
	var hovered: Interactable = null
	if _in_lab() and not _blocking() and not focused and captured:
		var target = aim_target()
		if target is Interactable:
			hovered = target
		if held != null and not target is Slot:
			text = "Hands full — Q puts the %s back" % held.label
		elif target is Interactable:
			text = target.get_prompt(self)
	if hovered != _hovered:
		if is_instance_valid(_hovered):
			_hovered.set_highlight(false)
		_hovered = hovered
		if _hovered != null:
			_hovered.set_highlight(true)
	if game != null and game.ui != null:
		var hud = game.ui.get("hud")
		if hud != null and hud.has_method("set_prompt"):
			hud.set_prompt(text)

func _game() -> Node:
	var tree = Engine.get_main_loop()
	return tree.root.get_node_or_null("Game") if tree is SceneTree else null

func _blocking() -> bool:
	var game := _game()
	return game != null and game.ui != null and game.ui.has_method("is_blocking") and game.ui.is_blocking()

func _in_lab() -> bool:
	var game := _game()
	return game != null and game.world != null and game.ui != null and game.ui.get("screen") == "lab"

## The slot the aim assist selects (see AimAssist), or null. A ray that hits an unrelated
## collider nearer than a slot keeps that collider; hitting the rotor assembly itself never
## shadows a slot, so tubes in front slots cannot hide the ones behind them.
func aim_slot() -> Slot:
	if not is_inside_tree():
		return null
	var hit = ray.get_collider()
	var limit := ray.target_position.length()
	if hit != null and not _is_snap_part(hit):
		limit = camera.global_position.distance_to(ray.get_collision_point())
	var specimens = _specimens()
	var accepts: Callable = func(slot: Slot) -> bool: return specimens != null and specimens.can_place_here(held, slot)
	return AimAssist.snap(camera.global_position, -camera.global_basis.z, get_tree().get_nodes_in_group(Slot.SNAP_GROUP), limit, held != null, accepts)

## What E acts on: the snapped slot when there is one, otherwise whatever the ray hit.
func aim_target() -> Object:
	var slot := aim_slot()
	return slot if slot != null else ray.get_collider()

func _is_snap_part(node: Object) -> bool:
	if node is Slot:
		return node.slot_kind in Slot.SNAP_KINDS
	return node is LabItem and node.slot != null and node.slot.slot_kind in Slot.SNAP_KINDS

func _specimens():
	var game := _game()
	return game.world.get("specimens") if game != null and game.world != null else null

func try_interact(target) -> void:
	if target is Interactable:
		target.interact(self)

func return_held() -> void:
	var game := _game()
	if held == null or game == null or game.world == null:
		return
	var specimens = game.world.get("specimens")
	if specimens != null and specimens.has_method("return_held"):
		specimens.return_held()

func focus_on(xform: Transform3D, on_arrived: Callable) -> void:
	if _focus_tween != null:
		_focus_tween.kill()
	focused = true
	var start := camera.global_transform
	camera.top_level = true
	camera.global_transform = start
	_focus_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_property(camera, "global_transform", xform, 0.35)
	if on_arrived.is_valid():
		_focus_tween.tween_callback(on_arrived)

func release_focus() -> void:
	if not focused:
		return
	if _focus_tween != null:
		_focus_tween.kill()
	_focus_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_property(camera, "global_transform", head.global_transform, 0.35)
	_focus_tween.tween_callback(func() -> void:
		camera.top_level = false
		camera.transform = Transform3D.IDENTITY
		focused = false
	)

func teleport_to(pos: Vector3, yaw: float) -> void:
	if _focus_tween != null:
		_focus_tween.kill()
		_focus_tween = null
	camera.top_level = false
	camera.transform = Transform3D.IDENTITY
	camera.h_offset = 0
	camera.v_offset = 0
	focused = false
	_shake_left = 0
	if is_inside_tree():
		global_position = pos
	else:
		position = pos
	rotation = Vector3(0, yaw, 0)
	_pitch = 0
	head.rotation = Vector3.ZERO
	velocity = Vector3.ZERO

func shake(amount: float, seconds: float) -> void:
	_shake_amount = amount
	_shake_left = seconds

## A panel closed (or the lab was entered): the game itself had released the pointer, so a missing
## capture is not "lost" (no pause), and mouse look comes back. Every way a panel can close ends here.
func resume_look() -> void:
	_was_captured = false
	request_look()

## Captures the pointer for mouse look if it is wanted (see LookCapture) and not already held. Called
## when look resumes, inside every click or key press, and every frame (`retry`); on the web a
## request outside a user gesture is made only while a gesture's activation is live or the page
## released the last lock itself; otherwise it waits for the next key press or click.
func request_look(gesture_now := false, retry := false) -> void:
	var pointer = _pointer()
	if pointer == null:
		return
	var now := Time.get_ticks_msec()
	if LookCapture.escape_blocks(pointer.is_web(), _escape_down, now - _escape_msec):
		return # try again the frame after Esc is released
	var retry_ready := not retry or now >= _next_attempt_msec
	var attempt := LookCapture.should_attempt(_wants_look(pointer), pointer.captured(), pointer.requesting(), pointer.is_web(), gesture_now, LookCapture.activation_live(now, _gesture_msec), pointer.relock_allowed(), retry_ready)
	if not attempt:
		return
	pointer.capture()
	_was_captured = pointer.captured()
	if _was_captured:
		_begin_capture_settle()
	elif retry:
		_next_attempt_msec = now + LookCapture.RETRY_MSEC

func _pointer():
	var game := _game()
	return game.pointer if game != null else null

## In the lab, no panel open, window focused (desktop).
func _wants_look(pointer) -> bool:
	return LookCapture.wants_look(_in_lab(), _blocking(), pointer.window_focused())

## True while mouse look is wanted but the pointer is not captured (and no request is in flight):
## the HUD then tells the player to click or press a key.
func look_missing() -> bool:
	var pointer = _pointer()
	return pointer != null and not focused and LookCapture.hint_needed(_wants_look(pointer), pointer.captured(), pointer.requesting())

## Capturing the pointer makes the display server warp it to the window centre, and X11 can
## report that jump as one large relative motion. Mouse look ignores the first few frames
## after every capture, so only deliberate mouse movement ever turns the player.
func _begin_capture_settle() -> void:
	_look_unlock_frame = Engine.get_process_frames() + CAPTURE_SETTLE_FRAMES

## Mouse motion from the player. Motion the engine synthesizes itself (hover refresh after a
## UI change, device id -2) is not the player moving and never turns the camera.
func handle_motion(event: InputEventMouseMotion) -> bool:
	if event.device == INTERNAL_DEVICE_ID:
		return false
	return apply_look(event.relative)

## Mouse look: yaw turns the body, pitch tilts the head. Returns false when the motion is
## ignored because the pointer was only just captured.
func apply_look(relative: Vector2) -> bool:
	if Engine.get_process_frames() < _look_unlock_frame:
		return false
	rotate_y(-relative.x * MOUSE_SENS)
	_pitch = clampf(_pitch - relative.y * MOUSE_SENS, -PITCH_LIMIT, PITCH_LIMIT)
	head.rotation.x = _pitch
	return true
