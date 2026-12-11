extends GutTest

const SAVE_PATH := "user://test_waypoint_hud.json"
var game: Node
var main: Node3D
var original_save: SaveStore

func before_each() -> void:
	game = get_tree().root.get_node("Game")
	original_save = game.save
	DirAccess.remove_absolute(SAVE_PATH)
	game.save = SaveStore.new(SAVE_PATH)
	game.new_shift()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	game.ui.enter_lab()

func after_each() -> void:
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

func _cue() -> WaypointCue:
	return game.ui.hud.waypoint

func test_cue_follows_the_engine_objective_from_the_spawn_point() -> void:
	game.player.teleport_to(Vector3(7, 0, 9), 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(_cue().visible, "the QC objective is far from the spawn point")
	assert_eq(_cue().station_id, "qc")
	assert_eq(_cue().label.text, Waypoint.caption("qc", Waypoint.distance(Vector3(7, 0, 9), Waypoint.stand_point("qc"))))
	# QC is ahead and to the right of a player facing -Z at the spawn.
	assert_gt(rad_to_deg(_cue().arrow.angle), 20.0)
	assert_lt(rad_to_deg(_cue().arrow.angle), 60.0)

func test_cue_hides_while_a_panel_is_open_or_the_camera_is_focused() -> void:
	game.player.teleport_to(Vector3(7, 0, 9), 0.0)
	await get_tree().process_frame
	assert_true(_cue().visible)
	game.ui.open_journal()
	await get_tree().process_frame
	assert_false(_cue().visible, "hidden while a panel is open")
	game.ui.close_all()
	await get_tree().process_frame
	assert_true(_cue().visible, "back once the panel closes")
	game.player.focus_on(game.world.stations.centrifuge.focus_transform(), Callable())
	await get_tree().process_frame
	assert_false(_cue().visible, "hidden while the camera is focused on a station")
	game.player.release_focus()
	await get_tree().create_timer(0.5).timeout
	assert_true(_cue().visible)

## Frames for the HUD and the marker to read the player after a move.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func test_cue_and_marker_through_the_approach_to_the_qc_stand_point() -> void:
	var stand: Vector3 = Waypoint.stand_point("qc")
	var marker = game.world.get_node("ObjectiveMarker")
	game.player.teleport_to(stand + Vector3(-6.0, 0, 0), 0.0)
	await _settle()
	assert_true(_cue().visible)
	assert_eq(_cue().mode, Waypoint.Mode.FAR)
	assert_eq(_cue().label.text, "QC · 6.0 m")
	assert_true(marker.visible)
	assert_eq(marker.fade, 1.0, "the marker is fully visible from across the lab")
	game.player.teleport_to(stand + Vector3(0, 0, 1.5), 0.0)
	await _settle()
	assert_true(_cue().visible, "no longer hidden at 1.5 m")
	assert_eq(_cue().mode, Waypoint.Mode.NEAR)
	assert_false(_cue().arrow.here)
	assert_eq(_cue().label.text, "QC · 1.5 m")
	assert_false(marker.visible, "the marker is faded away 1.5 m from the stand point")
	game.player.teleport_to(stand, 0.0)
	await _settle()
	assert_true(_cue().visible, "the cue stays up on the stand point")
	assert_eq(_cue().mode, Waypoint.Mode.HERE)
	assert_true(_cue().arrow.here)
	assert_eq(_cue().label.text, "QC · here")
	assert_eq(marker.fade, 0.0, "the marker never covers the monitor at the stand point")
	assert_false(marker.visible)

func test_using_the_station_hides_the_cue_and_it_returns_as_here_afterwards() -> void:
	var qc: Vector3 = Waypoint.stand_point("qc")
	game.player.teleport_to(qc, 0.0)
	await _settle()
	assert_eq(_cue().label.text, "QC · here")
	game.player.try_interact(_qc_terminal())
	await get_tree().create_timer(0.6).timeout
	assert_not_null(game.ui.top_panel(), "the QC panel is open")
	assert_false(_cue().visible, "hidden while the station panel is open")
	game.ui.close_all()
	await get_tree().create_timer(0.6).timeout
	await _settle()
	assert_true(_cue().visible, "back after leaving the station")
	assert_eq(_cue().label.text, "QC · here")

func _qc_terminal() -> Interactable:
	for child in game.world.stations.qc.get_children():
		if child is Interactable and not child is Slot:
			return child
	return null
