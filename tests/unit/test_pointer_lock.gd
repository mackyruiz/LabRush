extends GutTest

## PointerLock remembers whether the page or the user ended the last lock: a browser (Chrome) lets the
## page take back a lock it released itself without a fresh click, but not one the user ended with Esc.

var pointer: FakeBrowserPointer

func before_each() -> void:
	pointer = FakeBrowserPointer.new()
	pointer.web = true

## Takes the lock the way a gesture does.
func _lock() -> void:
	pointer.user_activation = true
	pointer.capture()
	pointer.observe()
	pointer.user_activation = false
	assert_true(pointer.captured())

func test_a_page_that_never_held_the_lock_may_not_re_take_it_without_a_gesture() -> void:
	assert_false(pointer.relock_allowed())
	pointer.release()
	assert_false(pointer.relock_allowed(), "releasing nothing changes nothing")

func test_releasing_a_held_lock_allows_the_next_one_without_a_gesture() -> void:
	_lock()
	pointer.release()
	assert_true(pointer.relock_allowed())
	assert_true(pointer.unlocked_by_page, "the (fake) browser agrees")
	pointer.capture()
	pointer.observe()
	assert_true(pointer.captured(), "and it is granted with no user activation")

func test_a_lock_the_user_ended_needs_a_gesture_again() -> void:
	_lock()
	pointer.user_takes_pointer()
	pointer.observe()
	assert_false(pointer.relock_allowed())
	pointer.capture()
	assert_false(pointer.captured(), "the browser refuses without activation")

func test_a_user_exit_after_a_page_release_wins() -> void:
	_lock()
	pointer.release()
	assert_true(pointer.relock_allowed())
	_lock_again_with_activation()
	pointer.user_takes_pointer()
	pointer.observe()
	assert_false(pointer.relock_allowed(), "the latest end of the lock was the user's")

func _lock_again_with_activation() -> void:
	pointer.user_activation = true
	pointer.capture()
	pointer.observe()
	pointer.user_activation = false

func test_a_request_the_browser_never_answers_counts_as_a_refusal_and_stops_after_the_limit() -> void:
	_lock()
	pointer.release()
	pointer.browser_allows = false
	for i in range(PointerLock.MAX_REFUSALS):
		assert_true(pointer.relock_allowed(), "attempt %d is still allowed" % (i + 1))
		pointer.capture()
		assert_false(pointer.captured())
		pointer.advance_clock(PointerLock.GRANT_WAIT_MSEC + 10)
		pointer.observe()
	assert_false(pointer.relock_allowed(), "after %d refusals it waits for a gesture" % PointerLock.MAX_REFUSALS)

func test_a_granted_lock_clears_the_refusal_count() -> void:
	_lock()
	pointer.release()
	pointer.browser_allows = false
	pointer.capture()
	pointer.advance_clock(PointerLock.GRANT_WAIT_MSEC + 10)
	pointer.observe()
	pointer.browser_allows = true
	pointer.capture()
	pointer.observe()
	assert_true(pointer.captured())
	pointer.release()
	assert_true(pointer.relock_allowed())

func test_a_request_is_in_flight_until_the_browser_answers() -> void:
	pointer.grant_delay_msec = 300
	pointer.user_activation = true
	pointer.capture()
	assert_true(pointer.requesting())
	assert_false(pointer.captured())
	pointer.advance_clock(310)
	assert_false(pointer.requesting())
	assert_true(pointer.captured())

func test_the_desktop_needs_none_of_this() -> void:
	pointer.web = false
	pointer.capture()
	assert_true(pointer.captured())
	assert_false(pointer.requesting())
	pointer.release()
	assert_false(pointer.captured())
