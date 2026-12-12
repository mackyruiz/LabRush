class_name PointerLock
extends RefCounted

## The game's one door to the mouse pointer (capture for mouse look, release for panels), so the
## rules in LookCapture can be tested with a fake and the web's asynchronous pointer lock is
## handled in one place. Autoloaded as Game.pointer.

## A browser answers a lock request a moment later; during this wait the request counts as in flight.
const GRANT_WAIT_MSEC := 400

var _requested_msec := -1000000
var _locked_frame := -1
var _locked_cached := false

func is_web() -> bool:
	return OS.has_feature("web")

## Desktop only: a window without focus cannot hold the pointer. (A browser tab that cannot lock
## simply has the request refused, and it is retried.)
func window_focused() -> bool:
	return is_web() or DisplayServer.window_is_focused()

## The pointer really is captured (on the web: the browser says the canvas holds the lock).
func captured() -> bool:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return not is_web() or _locked()

## A web lock request has been made and the browser has not answered yet.
func requesting() -> bool:
	return is_web() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _locked() and Time.get_ticks_msec() - _requested_msec < GRANT_WAIT_MSEC

func capture() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# The engine believes it is captured but the browser refused: ask again.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_requested_msec = Time.get_ticks_msec()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func release() -> void:
	_requested_msec = -1000000
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _locked() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _locked_frame:
		_locked_frame = frame
		_locked_cached = bool(JavaScriptBridge.eval("document.pointerLockElement !== null", true))
	return _locked_cached
