class_name Waypoint
extends RefCounted
## Pure bearing and state math for the HUD waypoint cue and the world objective marker:
## where a station's stand point lies relative to the way the player faces, and how close
## the player is. No nodes, so it is unit-testable.

## How the cue presents the stand point.
enum Mode {
	FAR,   ## arrow and distance
	NEAR,  ## still arrow and distance, close enough to start slowing down
	HERE,  ## stop: a ring replaces the arrow and the caption says "here"
}

## Entering a state takes the first distance, leaving it takes the second, so the cue never
## flickers while the player hovers around a threshold.
const NEAR_ENTER := 2.5
const NEAR_EXIT := 3.0
const HERE_ENTER := 0.6
const HERE_EXIT := 0.8
## The world marker is fully visible farther than FADE_START and gone within FADE_END of the
## stand point, so it never covers the monitor or the sign of the station being used.
const FADE_START := 3.0
const FADE_END := 1.5

## World-space point the player should stand on to use a station, or null for an unknown id.
static func stand_point(station_id: String) -> Variant:
	for entry in LabLayout.STATIONS:
		if entry["id"] == station_id:
			var pos: Vector3 = entry["pos"]
			return pos + Basis(Vector3.UP, float(entry["yaw"])) * (entry["stand"] as Vector3)
	return null

## Horizontal distance in metres from `from` to `target`.
static func distance(from: Vector3, target: Vector3) -> float:
	return Vector2(target.x - from.x, target.z - from.z).length()

## Clockwise angle in radians from where the player faces to the target, in (-PI, PI]:
## 0 = straight ahead, PI/2 = to the right, PI = directly behind, negative = to the left.
## `yaw` is the player's rotation.y (the player looks along -Z at yaw 0 and turns left as
## the yaw grows). A control rotated by this angle (clockwise on screen) points at the target.
static func relative_angle(from: Vector3, yaw: float, target: Vector3) -> float:
	var to_target := Vector2(target.x - from.x, target.z - from.z)
	if to_target.is_zero_approx():
		return 0.0
	var target_yaw := atan2(-to_target.x, -to_target.y)
	return -wrapf(target_yaw - yaw, -PI, PI)

## The cue state for the current distance, given the previous state (hysteresis).
static func next_mode(previous: int, metres: float) -> int:
	if metres <= HERE_ENTER or (previous == Mode.HERE and metres <= HERE_EXIT):
		return Mode.HERE
	if metres <= NEAR_ENTER or (previous != Mode.FAR and metres <= NEAR_EXIT):
		return Mode.NEAR
	return Mode.FAR

## "QC · 6.2 m", or "QC · here" once the player stands on the stand point.
static func caption(station_id: String, metres: float, mode: int = Mode.FAR) -> String:
	var label: String = Copy.STATION_LABELS.get(station_id, station_id.to_upper())
	if mode == Mode.HERE:
		return "%s · here" % label
	return "%s · %.1f m" % [label, metres]

## 1 while the player is far from the stand point, 0 once within FADE_END, smooth between.
static func marker_fade(metres: float) -> float:
	return smoothstep(FADE_END, FADE_START, metres)
