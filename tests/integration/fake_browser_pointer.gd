class_name FakeBrowserPointer
extends PointerLock

## A stand-in for the display server (desktop) or the browser (web) under PointerLock, replacing only
## the primitives so the real bookkeeping in PointerLock runs.
##
## The web rules are Chrome's: a lock request is granted when the page has user activation (a fresh
## click or key press, set by the test with `user_activation`), or when the page itself released the
## previous lock (`unlocked_by_page`); a lock the user ended with Esc needs activation again.
## `browser_allows = false` refuses everything (a tab without focus, a browser with stricter rules).

var web := false
var focused := true
var user_activation := false
var unlocked_by_page := false
var browser_allows := true
## The browser answers this many milliseconds after the request.
var grant_delay_msec := 0

var mode := false # the engine's mouse mode is CAPTURED
var lock := false # document.pointerLockElement is the canvas
var requests := 0
var grants := 0
var refusals := 0
var clock_skew := 0

var escape_down := false
var _locked_with_escape_down := false
var _grant_at := -1

func is_web() -> bool:
	return web

func window_focused() -> bool:
	return web or focused

func _now() -> int:
	return Time.get_ticks_msec() + clock_skew

func _mode_captured() -> bool:
	return mode

func _locked() -> bool:
	if _grant_at >= 0 and _now() >= _grant_at:
		_grant_at = -1
		lock = true
		_locked_with_escape_down = escape_down
		grants += 1
	return lock

func _set_mode(captured_mode: bool) -> void:
	if captured_mode:
		mode = true
		requests += 1
		if not web:
			return
		if browser_allows and (user_activation or unlocked_by_page):
			_grant_at = _now() + grant_delay_msec
		else:
			refusals += 1 # the browser answers with an error; the engine's mode stays CAPTURED
	else:
		mode = false
		_grant_at = -1
		if lock:
			lock = false
			unlocked_by_page = true # the page itself exited the lock

## Whether the pointer is captured, as the player sees it.
func is_held() -> bool:
	return captured()

## Esc in the browser, alt-tab on the desktop: the pointer is taken away, not released by the game.
func user_takes_pointer() -> void:
	mode = false
	lock = false
	_grant_at = -1
	_locked_with_escape_down = false
	unlocked_by_page = false

func advance_clock(msec: int) -> void:
	clock_skew += msec

## The Esc key goes down. A lock taken while it is down is ended by the browser when it comes up.
func hold_escape() -> void:
	escape_down = true

func release_escape() -> void:
	escape_down = false
	if lock and _locked_with_escape_down:
		user_takes_pointer()
