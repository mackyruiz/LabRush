extends GutTest

## Mouse look is always on in the lab: whatever closes a panel, or enters the lab, leaves the pointer
## captured without a click (desktop), and on the web a key press or click captures it, without
## being swallowed. A fake pointer stands in for the display server and the browser.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_look_always_on.json"

class FakePointer extends PointerLock:
	var web := false
	var focused := true
	var locked := false
	## A browser may refuse a lock request (no user activation, Esc cooldown).
	var grant := true
	var captures := 0

	func is_web() -> bool:
		return web

	func window_focused() -> bool:
		return web or focused

	func captured() -> bool:
		return locked

	func requesting() -> bool:
		return false

	func capture() -> void:
		captures += 1
		locked = grant

	func release() -> void:
		locked = false

var game: Node
var main: Node3D
var driver
var fake: FakePointer
var original_save: SaveStore
var original_pointer: PointerLock

func before_each() -> void:
	game = get_tree().root.get_node("Game")
	original_save = game.save
	original_pointer = game.pointer
	DirAccess.remove_absolute(SAVE_PATH)
	game.save = SaveStore.new(SAVE_PATH)
	game.new_shift()
	fake = FakePointer.new()
	game.pointer = fake
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	driver = QaScript.Driver.new(game)
	game.ui.enter_lab()
	await _frames(3)

func after_each() -> void:
	Input.action_release("move_forward")
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.pointer = original_pointer
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event

## The pointer left without the player's doing but with no pause (a browser refusal, a fresh page).
func _release_quietly() -> void:
	fake.locked = false
	game.player._was_captured = false

func _press(code: Key) -> void:
	get_viewport().push_input(_key(code))

func _press_button(text: String) -> void:
	for button in game.ui.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and button.text == text:
			button.pressed.emit()
			return
	fail_test("no visible button " + text)

func _click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event)

## The player's last gesture was `seconds` ago.
func _gesture_ago(seconds: float) -> void:
	game.player._gesture_msec = Time.get_ticks_msec() - int(seconds * 1000.0)

# --- Desktop -----------------------------------------------------------------------------------

func test_entering_the_lab_captures_the_pointer_without_a_click() -> void:
	assert_true(fake.locked)
	game.ui.show_title()
	assert_false(fake.locked, "the title screen has a visible pointer")
	game.ui.show_intro()
	game.ui.enter_lab()
	assert_true(fake.locked, "Clock in captures it")
	assert_false(game.player.look_missing())
	assert_false(game.ui.hud.look_hint.visible)

func test_restarting_the_shift_captures_the_pointer() -> void:
	game.ui.open_pause()
	game.ui.restart_shift()
	await _frames(2)
	assert_true(fake.locked)

func test_a_panel_closed_by_its_button_leaves_the_pointer_captured() -> void:
	game.ui.open_journal()
	assert_false(fake.locked, "a panel frees the pointer")
	_press_button("Close")
	assert_true(fake.locked)

func test_a_panel_closed_by_esc_leaves_the_pointer_captured() -> void:
	game.ui.open_journal()
	_press(KEY_ESCAPE)
	assert_null(game.ui.top_panel(), "Esc closed the journal")
	assert_true(fake.locked)

func test_a_panel_closed_automatically_leaves_the_pointer_captured() -> void:
	await driver.use_station("qc")
	assert_not_null(game.ui.top_panel())
	assert_false(fake.locked)
	game.ui.close_all() # what a timer or a completed task does: no input event at all
	assert_true(fake.locked)

func test_the_qc_panel_closing_when_qc_completes_captures_the_pointer() -> void:
	await driver.complete_qc()
	await _frames(2)
	assert_null(game.ui.top_panel())
	assert_true(fake.locked)

func test_pause_then_resume_captures_the_pointer_and_esc_still_pauses() -> void:
	_press(KEY_ESCAPE)
	assert_not_null(game.ui.top_panel(), "Esc opens the pause panel")
	assert_false(fake.locked)
	await _frames(3)
	assert_false(fake.locked, "the pause panel keeps the pointer free, however long it is open")
	_press_button("Resume")
	assert_null(game.ui.top_panel())
	assert_true(fake.locked)

func test_closing_a_station_panel_captures_the_pointer_after_the_camera_returns() -> void:
	var station: StationBase = game.world.stations.centrifuge
	game.player.teleport_to(station.to_global(station.data.stand), station.global_rotation.y)
	game.player.focus_on(station.focus_transform(), Callable())
	await get_tree().create_timer(0.5).timeout
	assert_true(game.player.focused)
	game.ui.open_journal()
	assert_false(fake.locked)
	game.ui.close_all()
	assert_true(fake.locked, "captured at once, while the camera tween runs")
	await get_tree().create_timer(0.6).timeout
	assert_false(game.player.focused, "the camera is back on the player")
	assert_true(fake.locked)
	assert_false(game.ui.hud.look_hint.visible)

func test_an_unfocused_window_is_not_captured_until_it_has_focus_again() -> void:
	fake.focused = false
	game.ui.open_journal()
	await _frames(2)
	game.ui.close_all()
	await _frames(3)
	assert_false(fake.locked, "a window without focus cannot hold the pointer")
	assert_null(game.ui.top_panel(), "and that is not a reason to pause")
	fake.focused = true
	await _frames(2)
	assert_true(fake.locked, "back in focus: look is on again, no click")

func test_losing_the_pointer_in_the_lab_still_opens_pause_and_our_own_releases_do_not() -> void:
	game.ui.open_journal()
	_press_button("Close")
	await _frames(3)
	assert_null(game.ui.top_panel(), "our own capture changes never open the pause panel")
	fake.locked = false # the OS took the pointer (alt-tab)
	fake.focused = false
	await _frames(2)
	assert_not_null(game.ui.top_panel(), "losing the pointer pauses, as before")
	assert_false(fake.locked)
	await _frames(3)
	assert_false(fake.locked, "and the pause panel is not recaptured over")

func test_every_task_screen_closing_path_in_a_full_shift_ends_captured() -> void:
	await driver.complete_qc()
	await driver.receive()
	await _frames(2)
	assert_true(fake.locked, "receiving closed")
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))
	await _frames(2)
	assert_true(fake.locked, "accession decisions and the order of draw closed")
	assert_true(await driver.spin("SPC-1001A", 10))
	var cup: LabItem = await driver.dispense_cup("SPC-1001A")
	assert_not_null(cup)
	await get_tree().create_timer(1.5).timeout
	assert_null(game.ui.top_panel(), "the pipette panel closed itself after the dispense")
	assert_true(fake.locked, "aliquot success closed by a timer")

# --- Web ---------------------------------------------------------------------------------------

func test_web_a_panel_closed_by_a_click_captures_inside_that_click() -> void:
	fake.web = true
	game.ui.open_journal()
	_gesture_ago(0.0)
	_press_button("Close")
	assert_true(fake.locked, "no second click needed")

func test_web_an_automatic_close_with_no_fresh_gesture_waits_for_a_key_press() -> void:
	fake.web = true
	game.ui.open_journal()
	_gesture_ago(30.0)
	game.ui.close_all()
	assert_false(fake.locked, "no user activation: a request would be refused")
	await _frames(3)
	assert_false(fake.locked, "and it is not retried without activation")
	assert_true(game.player.look_missing())
	assert_true(game.ui.hud.look_hint.visible, "the hint shows while capture is genuinely missing")
	assert_eq(game.ui.hud.look_hint.text, "Click or press any key to look around")
	_press(KEY_W)
	assert_true(fake.locked, "the key press captures")
	await _frames(1)
	assert_false(game.ui.hud.look_hint.visible)

func test_web_the_key_press_that_captures_also_moves() -> void:
	fake.web = true
	_release_quietly()
	_gesture_ago(30.0)
	var player: Player = game.player
	player.teleport_to(Vector3(7, 0, 9), 0.0)
	await _frames(2)
	var start := player.global_position
	_press(KEY_W)
	Input.action_press("move_forward")
	assert_true(fake.locked, "W captured")
	for i in range(10):
		player._physics_process(0.05)
	assert_gt(start.distance_to(player.global_position), 0.1, "and W still moved the player")

func test_web_an_automatic_close_shortly_after_a_gesture_captures_at_once() -> void:
	fake.web = true
	game.ui.open_journal()
	_gesture_ago(1.0) # e.g. the F press that dispensed, 0.9 s before the panel closes itself
	game.ui.close_all()
	assert_true(fake.locked, "the gesture's activation is still live")

func test_web_a_refused_request_is_retried_and_never_pauses() -> void:
	fake.web = true
	fake.grant = false
	game.ui.open_journal()
	_gesture_ago(0.1)
	fake.captures = 0
	game.ui.close_all()
	assert_eq(fake.captures, 1, "the first attempt was refused")
	assert_false(fake.locked)
	await _frames(3)
	assert_null(game.ui.top_panel(), "a refused lock is not a lost lock: no pause panel")
	fake.grant = true
	await get_tree().create_timer(LookCapture.RETRY_MSEC / 1000.0 + 0.2).timeout
	assert_true(fake.locked, "retried inside the activation window once the browser allows it")

func test_web_esc_is_not_a_gesture_so_it_alone_does_not_capture() -> void:
	fake.web = true
	game.ui.open_journal()
	_gesture_ago(30.0)
	_press(KEY_ESCAPE)
	assert_null(game.ui.top_panel())
	assert_false(fake.locked, "Esc grants no activation")
	_press(KEY_A)
	assert_true(fake.locked, "any other key does")

func test_web_a_journal_or_pause_key_does_not_capture_just_to_release_again() -> void:
	fake.web = true
	_release_quietly()
	_gesture_ago(30.0)
	fake.captures = 0
	_press(KEY_J)
	assert_not_null(game.ui.top_panel())
	assert_eq(fake.captures, 0, "J opens a panel; capturing first would be churn")

# --- Clicks ------------------------------------------------------------------------------------

## Looks at `point` from the station's stand point and updates the ray.
func _aim_at(station: StationBase, point: Vector3) -> void:
	var player: Player = game.player
	player.teleport_to(station.to_global(station.data.stand), 0.0)
	var direction: Vector3 = point - player.camera.global_position
	player.rotation.y = atan2(-direction.x, -direction.z)
	player.head.rotation.x = atan2(direction.y, Vector2(direction.x, direction.z).length())
	player.ray.force_raycast_update()

func test_the_first_click_is_not_swallowed_it_captures_and_interacts() -> void:
	fake.web = true
	_release_quietly()
	_gesture_ago(30.0)
	var balance: LabItem = game.world.specimens.balance
	_aim_at(game.world.stations.centrifuge, balance.global_position + Vector3(0, 0.07, 0))
	assert_null(game.player.held)
	_click()
	assert_true(fake.locked, "the click captured the pointer")
	assert_eq(game.player.held, balance, "and the same click picked the balance tube up")

func test_a_click_on_a_station_terminal_opens_it_in_one_click() -> void:
	fake.web = true
	_release_quietly()
	_gesture_ago(30.0)
	var station: StationBase = game.world.stations.qc
	var terminal: Interactable
	for child in station.get_children():
		if child is Interactable and not child is Slot:
			terminal = child
	_aim_at(station, terminal.global_position + Vector3(0, 0.25, 0))
	assert_eq(game.player.ray.get_collider(), terminal, "the crosshair is on the QC terminal")
	_click()
	await get_tree().create_timer(0.6).timeout # the station eases the camera in, then opens its panel
	assert_not_null(game.ui.top_panel(), "one click opened the QC panel")
