class_name PointerLock
extends RefCounted

## The game's one door to the mouse pointer (capture for mouse look, release for panels), so the
## rules in LookCapture can be tested with a fake and the web's asynchronous pointer lock is
## handled in one place. Autoloaded as Game.pointer.
##
## Browsers decide pointer lock requests themselves. Chrome grants a request made without a fresh
## click or key press when the previous lock was released by the page itself (document
## .exitPointerLock(), which is what opening a panel does), but not when the user ended it with
## Esc. `relock_allowed()` tracks which of the two happened, so a panel closed by Esc or a timer
## long after the last click still hands the pointer back without another gesture.

## A browser answers a lock request a moment later; during this wait the request counts as in flight.
const GRANT_WAIT_MSEC := 400
## Unanswered requests (without a gesture) after which the game stops trying until the next gesture.
const MAX_REFUSALS := 2

var _requested_msec := -1000000
var _locked_frame := -1
var _locked_cached := false
var _was_locked := false
var _released_by_game := false
var _refusals := 0
var _request_open := false

func is_web() -> bool:
	return OS.has_feature("web")

## Desktop only: a window without focus cannot hold the pointer. (A browser tab that cannot lock
## simply has the request refused, and it is retried.)
func window_focused() -> bool:
	return is_web() or DisplayServer.window_is_focused()

## The pointer really is captured (on the web: the browser says the canvas holds the lock).
func captured() -> bool:
	if not _mode_captured():
		return false
	return not is_web() or _locked()

## A web lock request has been made and the browser has not answered yet.
func requesting() -> bool:
	return is_web() and _mode_captured() and not _locked() and _now() - _requested_msec < GRANT_WAIT_MSEC

## The page itself released the last lock (so a browser will grant another without a gesture) and
## recent requests have not been refused.
func relock_allowed() -> bool:
	return _released_by_game and _refusals < MAX_REFUSALS

func capture() -> void:
	if _mode_captured():
		# The engine believes it is captured but the browser refused: ask again.
		_set_mode(false)
	_requested_msec = _now()
	_request_open = true
	_set_mode(true)

func release() -> void:
	if _was_locked or captured() or requesting():
		_released_by_game = true # we are ending a real lock: the browser will allow the next one
	_was_locked = false
	_requested_msec = -1000000
	_request_open = false
	_set_mode(false)

## Called once per frame: notices a lock the user ended (Esc, alt-tab) and requests the browser ignored.
func observe() -> void:
	var held := captured()
	if _was_locked and not held and not requesting():
		_released_by_game = false # lost without release(): the user's doing, a gesture is needed
	if held:
		_refusals = 0
		_request_open = false
	elif _request_open and is_web() and _mode_captured() and not _locked() and _now() - _requested_msec >= GRANT_WAIT_MSEC:
		_refusals += 1 # asked, and the browser never granted it
		_request_open = false
		_set_mode(false)
	_was_locked = held

# --- The display server / browser, replaceable in tests ---------------------------------------

func _mode_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func _set_mode(captured_mode: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured_mode else Input.MOUSE_MODE_VISIBLE

func _now() -> int:
	return Time.get_ticks_msec()

func _locked() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _locked_frame:
		_locked_frame = frame
		_locked_cached = bool(JavaScriptBridge.eval("document.pointerLockElement !== null", true))
	return _locked_cached
