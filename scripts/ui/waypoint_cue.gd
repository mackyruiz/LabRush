class_name WaypointCue
extends PanelContainer
## HUD pill pointing toward the objective station's stand point. Far away and while closing
## in it shows a teal arrow and the distance; standing on the stand point it swaps the arrow
## for a ring and says "here", so the player knows where to stop. Purely visual: it never
## takes mouse input. The HUD hides it while a panel is open or the camera is focused.

class Arrow extends Control:
	var angle := 0.0
	## Draw a ring instead of the arrow: the player has reached the stand point.
	var here := false

	func _init() -> void:
		custom_minimum_size = Vector2(34, 34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center := size / 2.0
		if here:
			draw_arc(center, 11.0, 0.0, TAU, 32, ThemeBuilder.TEAL_SOFT, 3.0, true)
			draw_circle(center, 4.5, ThemeBuilder.TEAL_SOFT, true, -1.0, true)
			return
		draw_set_transform(center, angle)
		# Plain triangle: the narrow apex is unmistakably the direction of travel.
		var points := PackedVector2Array([Vector2(0, -15), Vector2(10, 11), Vector2(-10, 11)])
		draw_colored_polygon(points, ThemeBuilder.TEAL_SOFT)
		draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[0]]), ThemeBuilder.BG, 1.5, true)

var arrow: Arrow
var label: Label
## Station id currently pointed at, or "" while there is nothing to point at.
var station_id := ""
## Current Waypoint.Mode; kept between updates so the thresholds have hysteresis.
var mode: int = Waypoint.Mode.FAR
var _far_style: StyleBoxFlat
var _close_style: StyleBoxFlat

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_far_style = ThemeBuilder._box(Color(ThemeBuilder.BG, 0.82), ThemeBuilder.BORDER, 1, 6, 6)
	# Close to the station the border turns teal: slow down and stop on the marker.
	_close_style = ThemeBuilder._box(Color(ThemeBuilder.BG, 0.88), ThemeBuilder.TEAL, 2, 6, 6)
	add_theme_stylebox_override("panel", _far_style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	arrow = Arrow.new()
	row.add_child(arrow)
	label = UiBits.text("", "", 20)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	visible = false

## Shows the cue for the engine's objective, or hides it when there is nothing to point at:
## the shift is idle or complete, or the objective names no known station. It stays visible
## all the way to the stand point; using the station (a panel opens, the camera focuses)
## hides it through the HUD.
func update_for(snapshot: Dictionary, player_position: Vector3, player_yaw: float) -> void:
	var target = null
	var objective_station := ""
	if snapshot["status"] != "idle" and snapshot["status"] != "complete":
		objective_station = snapshot["objective"]["station"]
		target = Waypoint.stand_point(objective_station)
	if target == null:
		station_id = ""
		mode = Waypoint.Mode.FAR
		visible = false
		return
	if objective_station != station_id:
		mode = Waypoint.Mode.FAR
	station_id = objective_station
	var metres := Waypoint.distance(player_position, target)
	mode = Waypoint.next_mode(mode, metres)
	arrow.here = mode == Waypoint.Mode.HERE
	arrow.angle = Waypoint.relative_angle(player_position, player_yaw, target)
	arrow.queue_redraw()
	label.text = Waypoint.caption(objective_station, metres, mode)
	add_theme_stylebox_override("panel", _far_style if mode == Waypoint.Mode.FAR else _close_style)
	visible = true
