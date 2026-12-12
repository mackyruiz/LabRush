extends GutTest

## LookCapture is the policy behind "mouse look is always on in the lab": pure functions, no
## display or browser needed.

func _key(code: Key, pressed := true, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	return event

func _click(pressed := true) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event

func test_wants_look_only_in_the_lab_with_no_panel_and_a_focused_window() -> void:
	assert_true(LookCapture.wants_look(true, false, true))
	assert_false(LookCapture.wants_look(false, false, true), "title, intro and scorecard are not the lab")
	assert_false(LookCapture.wants_look(true, true, true), "a panel (pause included) frees the pointer")
	assert_false(LookCapture.wants_look(true, false, false), "a window without focus cannot hold the pointer")

func test_any_key_press_or_click_is_a_gesture_but_not_esc_release_or_repeat() -> void:
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_E, KEY_Q, KEY_SPACE, KEY_J, KEY_H]:
		assert_true(LookCapture.is_gesture(_key(code)), "key %s" % OS.get_keycode_string(code))
	assert_true(LookCapture.is_gesture(_click()))
	assert_false(LookCapture.is_gesture(_key(KEY_ESCAPE)), "browsers keep Esc for themselves: it grants no activation")
	assert_false(LookCapture.is_gesture(_key(KEY_W, false)), "a key release")
	assert_false(LookCapture.is_gesture(_key(KEY_W, true, true)), "key repeat")
	assert_false(LookCapture.is_gesture(_click(false)), "a button release")
	assert_false(LookCapture.is_gesture(InputEventMouseMotion.new()), "mouse motion")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	assert_true(LookCapture.is_gesture(touch))

func test_desktop_always_asks_when_look_is_wanted_and_missing() -> void:
	assert_true(LookCapture.should_attempt(true, false, false, false, false, false, false, false), "no gesture needed")
	assert_false(LookCapture.should_attempt(false, false, false, false, true, true, true, true), "not wanted")
	assert_false(LookCapture.should_attempt(true, true, false, false, true, true, true, true), "already captured")
	assert_false(LookCapture.should_attempt(true, false, true, false, true, true, true, true), "a request is already in flight")

func test_web_asks_inside_a_gesture_or_while_the_last_gesture_is_fresh() -> void:
	assert_true(LookCapture.should_attempt(true, false, false, true, true, false, false, false), "inside the gesture itself")
	assert_true(LookCapture.should_attempt(true, false, false, true, false, true, false, true), "shortly after a gesture")
	assert_false(LookCapture.should_attempt(true, false, false, true, false, true, false, false), "but not faster than the retry gap")
	assert_false(LookCapture.should_attempt(true, false, false, true, false, false, false, true), "no gesture, no lock of ours to re-take: stay pending")

func test_web_re_takes_a_lock_the_page_released_itself_without_a_gesture() -> void:
	assert_true(LookCapture.should_attempt(true, false, false, true, false, false, true, true), "Esc closing a panel ten seconds after the last click")
	assert_false(LookCapture.should_attempt(true, false, false, true, false, false, true, false), "still no faster than the retry gap")
	assert_false(LookCapture.should_attempt(true, true, false, true, false, false, true, true), "already locked")
	assert_false(LookCapture.should_attempt(true, false, true, true, false, false, true, true), "an answer is pending")
	assert_false(LookCapture.should_attempt(false, false, false, true, false, false, true, true), "in a panel there is nothing to look at")

func test_web_waits_for_esc_to_come_up_before_locking() -> void:
	assert_true(LookCapture.escape_blocks(true, true, 50), "a lock taken now would be ended by the Esc release")
	assert_false(LookCapture.escape_blocks(true, false, 50), "Esc is up")
	assert_false(LookCapture.escape_blocks(false, true, 50), "the desktop does not care")
	assert_false(LookCapture.escape_blocks(true, true, LookCapture.ESCAPE_HELD_MAX_MSEC), "a lost key-up cannot block forever")

func test_activation_expires_after_four_seconds() -> void:
	assert_true(LookCapture.activation_live(1000, 0))
	assert_true(LookCapture.activation_live(3999, 0))
	assert_false(LookCapture.activation_live(4000, 0))
	assert_false(LookCapture.activation_live(10, -1000000), "no gesture yet")

func test_the_hint_shows_only_while_look_is_wanted_and_genuinely_missing() -> void:
	assert_true(LookCapture.hint_needed(true, false, false))
	assert_false(LookCapture.hint_needed(true, true, false), "captured")
	assert_false(LookCapture.hint_needed(true, false, true), "the browser is still answering")
	assert_false(LookCapture.hint_needed(false, false, false), "in a panel, nothing to look at")
