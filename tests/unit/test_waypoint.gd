extends GutTest

const ORIGIN := Vector3(7, 0, 9)

func test_stand_points_are_in_world_space_for_rotated_stations() -> void:
	# QC: pos (11.6, 0, 0.45), stand 1.2 m in front (+Z) of a yaw-0 bench.
	var qc: Vector3 = Waypoint.stand_point("qc")
	assert_almost_eq(qc, Vector3(11.6, 0, 1.65), Vector3.ONE * 0.001)
	# CHEM: east wall, yaw -90 degrees, so its front (+Z local) faces -X.
	var chem: Vector3 = Waypoint.stand_point("chem")
	assert_almost_eq(chem, Vector3(13.6 - 1.1, 0, 2.6), Vector3.ONE * 0.001)
	# CLS desk: yaw 180 degrees, so its front faces -Z.
	var cls: Vector3 = Waypoint.stand_point("cls")
	assert_almost_eq(cls, Vector3(11.0, 0, 8.2 - 1.2), Vector3.ONE * 0.001)
	assert_null(Waypoint.stand_point("nowhere"))

func test_relative_angle_is_clockwise_from_the_facing_direction() -> void:
	var cases := [
		# [player yaw, target offset (dx, dz), expected clockwise degrees]
		[0.0, Vector3(0, 0, -5), 0.0],      # facing -Z, target dead ahead
		[0.0, Vector3(5, 0, 0), 90.0],      # +X is to the right
		[0.0, Vector3(-5, 0, 0), -90.0],    # -X is to the left
		[0.0, Vector3(0, 0, 5), 180.0],     # directly behind
		[PI / 2.0, Vector3(-5, 0, 0), 0.0], # yawed left 90 degrees: now facing -X
		[PI / 2.0, Vector3(0, 0, -5), 90.0],
		[-PI / 2.0, Vector3(5, 0, 0), 0.0], # yawed right 90 degrees: now facing +X
		[PI, Vector3(0, 0, 5), 0.0],        # turned around: facing +Z
		[0.0, Vector3(5, 0, -5), 45.0],     # ahead-right diagonal
	]
	for entry in cases:
		var degrees := rad_to_deg(Waypoint.relative_angle(ORIGIN, entry[0], ORIGIN + entry[1]))
		if absf(entry[2]) == 180.0:
			degrees = absf(degrees)
		assert_almost_eq(degrees, entry[2], 0.01, "yaw %.0f deg toward %s" % [rad_to_deg(entry[0]), entry[1]])

func test_relative_angle_wraps_instead_of_exceeding_half_a_turn() -> void:
	# Yaw 350 degrees (equivalent to -10): the target dead ahead of -10 is 0, not 350.
	var yaw := deg_to_rad(350.0)
	var ahead := ORIGIN + Vector3(-sin(yaw), 0, -cos(yaw)) * 4.0
	assert_almost_eq(Waypoint.relative_angle(ORIGIN, yaw, ahead), 0.0, 0.001)
	for turn in range(-720, 721, 45):
		var angle := Waypoint.relative_angle(ORIGIN, deg_to_rad(turn), ORIGIN + Vector3(3, 0, -4))
		assert_true(angle > -PI - 0.0001 and angle <= PI + 0.0001, "angle %.2f stays within a half turn" % angle)

func test_distance_is_horizontal() -> void:
	assert_almost_eq(Waypoint.distance(ORIGIN, ORIGIN + Vector3(3, 5, -4)), 5.0, 0.001, "height is ignored")
	assert_eq(Waypoint.relative_angle(ORIGIN, 1.3, ORIGIN), 0.0, "standing on the target has no bearing")

func test_caption_names_the_station_and_one_decimal_of_distance() -> void:
	assert_eq(Waypoint.caption("qc", 6.24), "QC · 6.2 m")
	assert_eq(Waypoint.caption("chem", 12.0), "CHEM · 12.0 m")
	assert_eq(Waypoint.caption("qc", 0.3, Waypoint.Mode.HERE), "QC · here")

func _snapshot(status: String, station: String) -> Dictionary:
	return {"status": status, "objective": {"kind": "x", "station": station, "text": ""}}

func test_cue_points_at_every_objective_station_and_names_it() -> void:
	var cue := WaypointCue.new()
	add_child_autofree(cue)
	for station_id in ["receiving", "accession", "centrifuge", "aliquot", "qc", "chem", "hema", "coag", "report", "printer", "cls"]:
		var stand: Vector3 = Waypoint.stand_point(station_id)
		# Stand 6 m south-west of the point and face it.
		var from := stand + Vector3(-4.0, 0, 4.5)
		var yaw := atan2(-(stand.x - from.x), -(stand.z - from.z))
		cue.update_for(_snapshot("active", station_id), from, yaw)
		assert_true(cue.visible, "%s: shown while far away" % station_id)
		assert_eq(cue.station_id, station_id)
		assert_almost_eq(cue.arrow.angle, 0.0, 0.001, "%s: arrow is centred when facing it" % station_id)
		assert_eq(cue.label.text, Waypoint.caption(station_id, Waypoint.distance(from, stand)))

func test_cue_stays_visible_all_the_way_in_and_hides_only_when_idle_complete_or_unknown() -> void:
	var cue := WaypointCue.new()
	add_child_autofree(cue)
	var stand: Vector3 = Waypoint.stand_point("qc")
	for metres in [8.0, 3.2, 2.4, 1.5, 1.0, 0.7, 0.3, 0.0]:
		cue.update_for(_snapshot("qc", "qc"), stand + Vector3(metres, 0, 0), 0.0)
		assert_true(cue.visible, "still shown %.1f m from the stand point" % metres)
	cue.update_for(_snapshot("idle", "qc"), stand + Vector3(0, 0, 5), 0.0)
	assert_false(cue.visible, "no cue before the shift starts")
	cue.update_for(_snapshot("complete", "report"), stand + Vector3(0, 0, 5), 0.0)
	assert_false(cue.visible, "no cue once the shift is complete")
	cue.update_for(_snapshot("active", "nowhere"), stand + Vector3(0, 0, 5), 0.0)
	assert_false(cue.visible, "an unknown station id has no stand point")

func test_cue_swaps_the_arrow_for_a_ring_and_says_here_on_the_stand_point() -> void:
	var cue := WaypointCue.new()
	add_child_autofree(cue)
	var stand: Vector3 = Waypoint.stand_point("centrifuge")
	cue.update_for(_snapshot("active", "centrifuge"), stand + Vector3(0, 0, 5), 0.0)
	assert_eq(cue.mode, Waypoint.Mode.FAR)
	assert_false(cue.arrow.here)
	assert_eq(cue.label.text, "CENTRIFUGE · 5.0 m")
	cue.update_for(_snapshot("active", "centrifuge"), stand + Vector3(0, 0, 1.5), 0.0)
	assert_eq(cue.mode, Waypoint.Mode.NEAR, "closing in keeps the arrow and the distance")
	assert_false(cue.arrow.here)
	assert_eq(cue.label.text, "CENTRIFUGE · 1.5 m")
	cue.update_for(_snapshot("active", "centrifuge"), stand + Vector3(0, 0, 0.4), 0.0)
	assert_eq(cue.mode, Waypoint.Mode.HERE)
	assert_true(cue.arrow.here, "a ring replaces the arrow")
	assert_eq(cue.label.text, "CENTRIFUGE · here")

func test_cue_does_not_flicker_around_its_thresholds() -> void:
	var cue := WaypointCue.new()
	add_child_autofree(cue)
	var stand: Vector3 = Waypoint.stand_point("qc")
	var snapshot := _snapshot("active", "qc")
	# Walking in and wobbling across each entry threshold changes state once, not every step.
	var transitions := 0
	var last: int = -1
	for metres in [3.4, 2.9, 2.6, 2.4, 2.6, 2.4, 2.7, 2.45, 1.0, 0.7, 0.55, 0.7, 0.55, 0.75, 0.5]:
		cue.update_for(snapshot, stand + Vector3(metres, 0, 0), 0.0)
		if cue.mode != last:
			transitions += 1
			last = cue.mode
	assert_eq(transitions, 3, "FAR -> NEAR -> HERE, with no flicker on the way")

func test_cue_resets_to_far_when_the_objective_moves_to_another_station() -> void:
	var cue := WaypointCue.new()
	add_child_autofree(cue)
	var qc: Vector3 = Waypoint.stand_point("qc")
	cue.update_for(_snapshot("active", "qc"), qc, 0.0)
	assert_eq(cue.mode, Waypoint.Mode.HERE)
	# The next objective is the report desk, several metres away: no leftover "here".
	cue.update_for(_snapshot("active", "report"), qc, 0.0)
	assert_eq(cue.mode, Waypoint.Mode.FAR)
	assert_false(cue.arrow.here)

func test_next_mode_thresholds_and_hysteresis() -> void:
	var far := Waypoint.Mode.FAR
	var near := Waypoint.Mode.NEAR
	var here := Waypoint.Mode.HERE
	assert_eq(Waypoint.next_mode(far, 2.6), far, "entering NEAR takes 2.5 m")
	assert_eq(Waypoint.next_mode(far, 2.4), near)
	assert_eq(Waypoint.next_mode(near, 2.9), near, "NEAR is kept out to 3.0 m")
	assert_eq(Waypoint.next_mode(near, 3.1), far)
	assert_eq(Waypoint.next_mode(near, 0.7), near, "entering HERE takes 0.6 m")
	assert_eq(Waypoint.next_mode(near, 0.5), here)
	assert_eq(Waypoint.next_mode(here, 0.79), here, "HERE is kept out to 0.8 m")
	assert_eq(Waypoint.next_mode(here, 0.81), near)
	assert_eq(Waypoint.next_mode(here, 3.5), far, "jumping away (teleport) is handled")
	assert_eq(Waypoint.next_mode(far, 0.0), here, "arriving from far (teleport) is handled")

func test_marker_fades_out_within_three_metres_and_is_gone_at_one_and_a_half() -> void:
	assert_eq(Waypoint.marker_fade(8.0), 1.0)
	assert_eq(Waypoint.marker_fade(3.0), 1.0)
	assert_between(Waypoint.marker_fade(2.0), 0.1, 0.9, "partly faded around 2 m")
	assert_eq(Waypoint.marker_fade(1.5), 0.0)
	assert_eq(Waypoint.marker_fade(0.0), 0.0)
	var previous := 1.0
	for tenth in range(30, 0, -1):
		var value := Waypoint.marker_fade(tenth / 10.0)
		assert_lte(value, previous + 0.0001, "the fade never grows as the player closes in")
		previous = value

func test_cue_never_takes_mouse_input() -> void:
	var cue := WaypointCue.new()
	add_child_autofree(cue)
	var controls: Array = [cue] + cue.find_children("*", "Control", true, false)
	for control in controls:
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s must ignore the mouse" % control.name)
