extends GutTest

## Mouse look is always on in the lab: whatever closes a panel, or enters the lab, leaves the pointer
## captured without a click (desktop). On the web the browser decides: it grants a lock to a fresh click
## or key press, and (Chrome) to any request made after the page itself released the last lock; a lock
## the user ended with Esc needs a gesture again. FakeBrowserPointer models exactly those rules, so a
## panel closed by Esc after a long idle, or by a timer, is tested the way a real browser treats it.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_look_always_on.json"

var game: Node
var main: Node3D
var driver
var fake: FakeBrowserPointer
var original_save: SaveStore
var original_pointer: PointerLock

func before_each() -> void:
	game = get_tree().root.get_node("Game")
	original_save = game.save
	original_pointer = game.pointer
	DirAccess.remove_absolute(SAVE_PATH)
	game.save = SaveStore.new(SAVE_PATH)
	game.new_shift()
	fake = FakeBrowserPointer.new()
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

func _press(code: Key) -> void:
	get_viewport().push_input(_key(code))

func _release(code: Key) -> void:
	var event := _key(code)
	event.pressed = false
	get_viewport().push_input(event)

## A quick Esc tap as the browser sees it (down, up) and the game does.
func _tap_escape() -> void:
	fake.hold_escape()
	_press(KEY_ESCAPE)
	_release(KEY_ESCAPE)
	fake.release_escape()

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

## A browser page whose pointer lock is held (the player clicked or pressed a key earlier).
func _locked_page() -> void:
	fake = FakeBrowserPointer.new()
	fake.web = true
	fake.mode = true
	fake.lock = true
	game.pointer = fake
	game.player._was_captured = true
	await _frames(2)
	assert_true(fake.is_held())

## A page that has never held the lock (just loaded, the lab entered by a script, no gesture yet).
func _fresh_page() -> void:
	fake = FakeBrowserPointer.new()
	fake.web = true
	game.pointer = fake
	game.player._was_captured = false
	await _frames(2)
	assert_false(fake.is_held())

## Time passes with no input: the game's gesture clock and the browser's activation both expire.
func _idle() -> void:
	_gesture_ago(30.0)
	fake.user_activation = false

# --- Desktop -----------------------------------------------------------------------------------

func test_entering_the_lab_captures_the_pointer_without_a_click() -> void:
	assert_true(fake.is_held())
	game.ui.show_title()
	assert_false(fake.is_held(), "the title screen has a visible pointer")
	game.ui.show_intro()
	game.ui.enter_lab()
	assert_true(fake.is_held(), "Clock in captures it")
	assert_false(game.player.look_missing())
	assert_false(game.ui.hud.look_hint.visible)

func test_restarting_the_shift_captures_the_pointer() -> void:
	game.ui.open_pause()
	game.ui.restart_shift()
	await _frames(2)
	assert_true(fake.is_held())

func test_a_panel_closed_by_its_button_leaves_the_pointer_captured() -> void:
	game.ui.open_journal()
	assert_false(fake.is_held(), "a panel frees the pointer")
	_press_button("Close")
	assert_true(fake.is_held())

func test_a_panel_closed_by_esc_leaves_the_pointer_captured() -> void:
	game.ui.open_journal()
	_press(KEY_ESCAPE)
	assert_null(game.ui.top_panel(), "Esc closed the journal")
	assert_true(fake.is_held())

func test_a_panel_closed_automatically_leaves_the_pointer_captured() -> void:
	await driver.use_station("qc")
	assert_not_null(game.ui.top_panel())
	assert_false(fake.is_held())
	game.ui.close_all() # what a timer or a completed task does: no input event at all
	assert_true(fake.is_held())

func test_the_qc_panel_closing_when_qc_completes_captures_the_pointer() -> void:
	await driver.complete_qc()
	await _frames(2)
	assert_null(game.ui.top_panel())
	assert_true(fake.is_held())

func test_pause_then_resume_captures_the_pointer_and_esc_still_pauses() -> void:
	_press(KEY_ESCAPE)
	assert_not_null(game.ui.top_panel(), "Esc opens the pause panel")
	assert_false(fake.is_held())
	await _frames(3)
	assert_false(fake.is_held(), "the pause panel keeps the pointer free, however long it is open")
	_press_button("Resume")
	assert_null(game.ui.top_panel())
	assert_true(fake.is_held())

func test_closing_a_station_panel_captures_the_pointer_after_the_camera_returns() -> void:
	var station: StationBase = game.world.stations.centrifuge
	game.player.teleport_to(station.to_global(station.data.stand), station.global_rotation.y)
	game.player.focus_on(station.focus_transform(), Callable())
	await get_tree().create_timer(0.5).timeout
	assert_true(game.player.focused)
	game.ui.open_journal()
	assert_false(fake.is_held())
	game.ui.close_all()
	assert_true(fake.is_held(), "captured at once, while the camera tween runs")
	await get_tree().create_timer(0.6).timeout
	assert_false(game.player.focused, "the camera is back on the player")
	assert_true(fake.is_held())
	assert_false(game.ui.hud.look_hint.visible)

func test_an_unfocused_window_is_not_captured_until_it_has_focus_again() -> void:
	fake.focused = false
	game.ui.open_journal()
	await _frames(2)
	game.ui.close_all()
	await _frames(3)
	assert_false(fake.is_held(), "a window without focus cannot hold the pointer")
	assert_null(game.ui.top_panel(), "and that is not a reason to pause")
	fake.focused = true
	await _frames(2)
	assert_true(fake.is_held(), "back in focus: look is on again, no click")

func test_losing_the_pointer_in_the_lab_still_opens_pause_and_our_own_releases_do_not() -> void:
	game.ui.open_journal()
	_press_button("Close")
	await _frames(3)
	assert_null(game.ui.top_panel(), "our own capture changes never open the pause panel")
	fake.user_takes_pointer() # the OS took the pointer (alt-tab)
	fake.focused = false
	await _frames(2)
	assert_not_null(game.ui.top_panel(), "losing the pointer pauses, as before")
	assert_false(fake.is_held())
	await _frames(3)
	assert_false(fake.is_held(), "and the pause panel is not recaptured over")

func test_every_task_screen_closing_path_in_a_full_shift_ends_captured() -> void:
	await driver.complete_qc()
	await driver.receive()
	await _frames(2)
	assert_true(fake.is_held(), "receiving closed")
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))
	await _frames(2)
	assert_true(fake.is_held(), "accession decisions and the order of draw closed")
	assert_true(await driver.spin("SPC-1001A", 10))
	var cup: LabItem = await driver.dispense_cup("SPC-1001A")
	assert_not_null(cup)
	await get_tree().create_timer(1.5).timeout
	assert_null(game.ui.top_panel(), "the pipette panel closed itself after the dispense")
	assert_true(fake.is_held(), "aliquot success closed by a timer")

# --- Web ---------------------------------------------------------------------------------------

func test_web_a_panel_closed_by_a_click_captures_inside_that_click() -> void:
	await _fresh_page()
	game.ui.open_journal()
	fake.user_activation = true
	_gesture_ago(0.0)
	_press_button("Close")
	assert_true(fake.is_held(), "no second click needed")

func test_web_a_page_that_has_not_locked_yet_waits_for_a_key_press() -> void:
	await _fresh_page()
	_idle()
	await _frames(3)
	assert_eq(fake.requests, 0, "no activation and no lock of ours to re-take: a request would be refused")
	assert_true(game.player.look_missing())
	assert_true(game.ui.hud.look_hint.visible, "the hint shows while capture is genuinely missing")
	assert_eq(game.ui.hud.look_hint.text, "Click or press any key to look around")
	fake.user_activation = true # the browser grants activation to the key press itself
	_press(KEY_W)
	assert_true(fake.is_held(), "the key press captures")
	await _frames(1)
	assert_false(game.ui.hud.look_hint.visible)

func test_web_the_key_press_that_captures_also_moves() -> void:
	await _fresh_page()
	_idle()
	var player: Player = game.player
	player.teleport_to(Vector3(7, 0, 9), 0.0)
	await _frames(2)
	var start := player.global_position
	fake.user_activation = true
	_press(KEY_W)
	Input.action_press("move_forward")
	assert_true(fake.is_held(), "W captured")
	for i in range(10):
		player._physics_process(0.05)
	assert_gt(start.distance_to(player.global_position), 0.1, "and W still moved the player")

func test_web_an_automatic_close_shortly_after_a_gesture_captures_at_once() -> void:
	await _fresh_page()
	game.ui.open_journal()
	fake.user_activation = true # the browser's activation from the F press, 1 s ago
	_gesture_ago(1.0)
	game.ui.close_all()
	assert_true(fake.is_held(), "the gesture's activation is still live")

func test_web_a_refused_request_is_retried_and_never_pauses() -> void:
	await _fresh_page()
	game.ui.open_journal()
	fake.user_activation = true
	_gesture_ago(0.1)
	fake.browser_allows = false
	fake.requests = 0
	game.ui.close_all()
	assert_eq(fake.requests, 1, "the first attempt was refused")
	assert_false(fake.is_held())
	await _frames(3)
	assert_null(game.ui.top_panel(), "a refused lock is not a lost lock: no pause panel")
	fake.browser_allows = true
	await get_tree().create_timer(LookCapture.RETRY_MSEC / 1000.0 + 0.2).timeout
	assert_true(fake.is_held(), "retried inside the activation window once the browser allows it")

func test_web_a_slow_browser_answer_is_not_a_lost_lock() -> void:
	await _locked_page()
	game.ui.open_journal()
	fake.grant_delay_msec = 300
	_gesture_ago(0.0)
	game.ui.close_all()
	assert_false(fake.is_held(), "the browser has not answered yet")
	assert_false(game.player.look_missing(), "and the hint does not flash meanwhile")
	await _frames(3)
	assert_null(game.ui.top_panel(), "waiting is not losing: no pause panel")
	fake.advance_clock(350)
	await _frames(2)
	assert_true(fake.is_held())

func test_web_esc_is_not_a_gesture_so_it_alone_cannot_start_a_lock() -> void:
	await _fresh_page() # the page has never held the lock, so there is nothing of ours to re-take
	game.ui.open_journal()
	_idle()
	fake.requests = 0
	_tap_escape()
	assert_null(game.ui.top_panel())
	assert_eq(fake.requests, 0, "Esc grants no activation and the page has no lock to re-take: no request")
	assert_true(game.player.look_missing())
	fake.user_activation = true
	_press(KEY_A)
	assert_true(fake.is_held(), "any other key does")

func test_web_a_journal_or_pause_key_does_not_capture_just_to_release_again() -> void:
	await _fresh_page()
	_idle()
	fake.requests = 0
	fake.user_activation = true
	_press(KEY_J)
	assert_not_null(game.ui.top_panel())
	assert_eq(fake.requests, 0, "J opens a panel; capturing first would be churn")

# --- Web: the Chrome rule that was missed -----------------------------------------------------

func test_web_a_qc_panel_closed_by_esc_after_a_long_idle_relocks_without_a_gesture() -> void:
	# E opens QC while the pointer is locked; the page releases it. Ten seconds of QC clicking later
	# the player presses Esc: no activation (Esc grants none, the last click is old), but the page
	# released the lock itself, so the browser grants the new one and look comes straight back.
	await _locked_page()
	await driver.use_station("qc")
	assert_not_null(game.ui.top_panel(), "the QC panel is open")
	assert_false(fake.is_held())
	assert_true(fake.unlocked_by_page, "opening the panel exited the lock from the page")
	_idle()
	fake.requests = 0
	fake.hold_escape()
	_press(KEY_ESCAPE)
	assert_null(game.ui.top_panel(), "Esc closed the QC panel")
	await _frames(3)
	assert_eq(fake.requests, 0, "no lock while Esc is still down: the browser ends it on the release")
	_release(KEY_ESCAPE)
	fake.release_escape()
	await _frames(3)
	assert_true(fake.is_held(), "the lock came back, and stayed, without a click or key press")
	assert_eq(fake.requests, 1)
	await _frames(2)
	assert_false(game.ui.hud.look_hint.visible)
	assert_false(game.player.look_missing())

func test_web_a_panel_closed_by_a_timer_long_after_the_last_click_relocks() -> void:
	await _locked_page()
	game.ui.open_journal()
	_idle()
	game.ui.close_all()
	assert_true(fake.is_held())

func test_web_the_qc_panel_closed_by_its_complete_button_relocks_even_without_fresh_activation() -> void:
	await _locked_page()
	await driver.complete_qc()
	await _frames(2)
	assert_null(game.ui.top_panel())
	assert_true(fake.is_held())

func test_web_a_lock_the_user_ended_with_esc_needs_a_gesture_again() -> void:
	await _locked_page()
	fake.user_takes_pointer() # Esc while locked: the browser exits the lock
	await _frames(2)
	assert_not_null(game.ui.top_panel(), "the pause panel opened")
	assert_false(fake.unlocked_by_page)
	_idle()
	fake.requests = 0
	_tap_escape() # Esc closes the pause panel again
	assert_null(game.ui.top_panel())
	assert_eq(fake.requests, 0, "a request now would be refused (and Chrome adds a cooldown): wait for a gesture")
	await _frames(2)
	assert_true(game.ui.hud.look_hint.visible)
	fake.user_activation = true
	_press(KEY_W)
	assert_true(fake.is_held())

func test_web_resume_after_the_user_ended_the_lock_captures_inside_the_click() -> void:
	await _locked_page()
	fake.user_takes_pointer()
	await _frames(2)
	fake.user_activation = true
	_gesture_ago(0.0)
	_press_button("Resume")
	assert_null(game.ui.top_panel())
	assert_true(fake.is_held())

func test_web_a_browser_that_refuses_a_gestureless_lock_is_asked_at_most_twice() -> void:
	await _locked_page()
	game.ui.open_journal()
	fake.browser_allows = false # e.g. Firefox: always wants activation
	_idle()
	fake.requests = 0
	game.ui.close_all()
	for cycle in range(5):
		fake.advance_clock(500)
		await get_tree().create_timer(0.55).timeout
	assert_lte(fake.requests, PointerLock.MAX_REFUSALS, "it gives up and waits for a gesture instead of asking forever")
	assert_false(fake.is_held())
	assert_null(game.ui.top_panel(), "and never pauses over it")
	assert_true(game.ui.hud.look_hint.visible)
	fake.browser_allows = true
	fake.user_activation = true
	_press(KEY_W)
	assert_true(fake.is_held(), "the next key press captures, whatever happened before")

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
	await _fresh_page()
	_idle()
	var balance: LabItem = game.world.specimens.balance
	_aim_at(game.world.stations.centrifuge, balance.global_position + Vector3(0, 0.07, 0))
	assert_null(game.player.held)
	fake.user_activation = true
	_click()
	assert_true(fake.is_held(), "the click captured the pointer")
	assert_eq(game.player.held, balance, "and the same click picked the balance tube up")

func test_a_click_on_a_station_terminal_opens_it_in_one_click() -> void:
	await _fresh_page()
	_idle()
	var station: StationBase = game.world.stations.qc
	var terminal: Interactable
	for child in station.get_children():
		if child is Interactable and not child is Slot:
			terminal = child
	_aim_at(station, terminal.global_position + Vector3(0, 0.25, 0))
	assert_eq(game.player.ray.get_collider(), terminal, "the crosshair is on the QC terminal")
	fake.user_activation = true
	_click()
	await get_tree().create_timer(0.6).timeout # the station eases the camera in, then opens its panel
	assert_not_null(game.ui.top_panel(), "one click opened the QC panel")
