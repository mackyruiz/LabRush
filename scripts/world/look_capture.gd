class_name LookCapture
extends RefCounted

## When the pointer should be captured for mouse look, and when the game may ask for it. All pure
## functions of their arguments, so the rules are unit-tested without a display or a browser.
##
## Mouse look is on whenever the player is in the lab with no panel open. A desktop can capture the
## pointer from code at any time. A browser grants pointer lock to a request made while the page has
## transient user activation (a click or a key press other than Esc), and also, in Chrome, to one
## made at any time after the page itself released the previous lock. So on the web a request is made
## inside a gesture, shortly after one, or whenever the last lock was ours to release; otherwise it
## is left pending until the next gesture.

## How long after a gesture a web request is still expected to be granted (Chrome's transient
## activation lasts about five seconds).
const ACTIVATION_MSEC := 4000
## Minimum gap between automatic requests that are not made inside a gesture.
const RETRY_MSEC := 500

## How long a held Esc is believed (a release event lost to a focus change must not block forever).
const ESCAPE_HELD_MAX_MSEC := 3000

## On the web a lock taken while Esc is still down is ended by the browser when the key comes up, so
## requests wait for the release. (Desktop captures are not affected by Esc.)
static func escape_blocks(is_web: bool, escape_down: bool, since_escape_msec: int) -> bool:
	return is_web and escape_down and since_escape_msec < ESCAPE_HELD_MAX_MSEC

## The pointer should be captured: in the lab, no panel open, and (desktop) the window focused.
static func wants_look(in_lab: bool, panel_open: bool, window_focused: bool) -> bool:
	return in_lab and not panel_open and window_focused

## A genuine user gesture that a browser accepts for pointer lock: any key press (not Esc, which
## the browser keeps for itself, and not key repeat) or any mouse button or touch press.
static func is_gesture(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and event.keycode != KEY_ESCAPE and event.physical_keycode != KEY_ESCAPE
	if event is InputEventMouseButton:
		return event.pressed
	if event is InputEventScreenTouch:
		return event.pressed
	return false

static func activation_live(now_msec: int, last_gesture_msec: int) -> bool:
	return now_msec - last_gesture_msec < ACTIVATION_MSEC

## Whether to ask for the capture now. Desktop: always when wanted. Web: inside a gesture; or, with
## the retry gap passed, while the last gesture's activation is live, or while a lock the page
## released itself can be re-taken without a gesture (`relock_allowed`, see PointerLock).
static func should_attempt(wants: bool, captured: bool, requesting: bool, is_web: bool, gesture_now: bool, activation_is_live: bool, relock_allowed: bool, retry_ready: bool) -> bool:
	if not wants or captured or requesting:
		return false
	if not is_web:
		return true
	if gesture_now:
		return true
	return (activation_is_live or relock_allowed) and retry_ready

## The "look around" hint is shown only while look is wanted and the pointer is genuinely not
## captured (and no request is in flight).
static func hint_needed(wants: bool, captured: bool, requesting: bool) -> bool:
	return wants and not captured and not requesting
