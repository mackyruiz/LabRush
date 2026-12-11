extends GutTest

## The camera must never turn or slide on its own: a centrifuge START (shake, focus-free spin,
## failed spin), a focus release, or simply standing still leave yaw, pitch and position
## exactly where the player put them. Only mouse motion and key input may move the player.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_player_stability.json"
const TOLERANCE := 0.00001
var game: Node
var main: Node3D
var driver
var original_save: SaveStore

func before_each() -> void:
	game = get_tree().root.get_node("Game")
	original_save = game.save
	DirAccess.remove_absolute(SAVE_PATH)
	game.save = SaveStore.new(SAVE_PATH)
	game.new_shift()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	driver = QaScript.Driver.new(game)
	game.ui.enter_lab()
	await get_tree().physics_frame
	await get_tree().physics_frame

func after_each() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint"]:
		Input.action_release(action)
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

## Everything that defines where the player looks and stands.
func _pose() -> Dictionary:
	var player: Player = game.player
	return {
		"position": player.global_position,
		"yaw": player.rotation.y,
		"pitch": player.head.rotation.x,
		"head": player.head.global_transform,
		"velocity": player.velocity,
	}

func _assert_same_pose(before: Dictionary, label: String) -> void:
	var after := _pose()
	assert_almost_eq(after["yaw"], before["yaw"], TOLERANCE, "%s: yaw changed by %.4f deg" % [label, rad_to_deg(after["yaw"] - before["yaw"])])
	assert_almost_eq(after["pitch"], before["pitch"], TOLERANCE, "%s: pitch changed" % label)
	assert_almost_eq(after["position"], before["position"], Vector3.ONE * 0.0005, "%s: position moved by %s" % [label, after["position"] - before["position"]])
	assert_true(after["head"].is_equal_approx(before["head"]), "%s: head transform changed" % label)

## Seats a sample and the balance in the rotor, with the player standing at the centrifuge.
func _load_rotor(sample_slot: String, balance_slot: String) -> void:
	await driver.complete_qc()
	await driver.receive()
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))
	assert_true(await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", sample_slot))
	assert_true(await driver.carry(game.world.specimens.balance, "rotor", balance_slot))
	var station: StationBase = game.world.stations.centrifuge
	game.player.teleport_to(station.to_global(station.data.stand), deg_to_rad(329.0))
	game.player.head.rotation.x = deg_to_rad(-17.0)
	game.player._pitch = deg_to_rad(-17.0)
	await get_tree().physics_frame
	await get_tree().physics_frame

func _start_button() -> Interactable:
	for child in game.world.stations.centrifuge.get_children():
		if child is Interactable and child.label == "Start spin":
			return child
	return null

func test_unbalanced_start_shake_leaves_yaw_pitch_and_position_alone() -> void:
	await _load_rotor("0", "3")
	var before := _pose()
	game.player.try_interact(_start_button())
	# The shake lasts 0.22 s; sample every frame while it runs and for a second after.
	var worst_yaw := 0.0
	var worst_offset := 0.0
	for frame in range(90):
		await get_tree().process_frame
		worst_yaw = maxf(worst_yaw, absf(game.player.rotation.y - before["yaw"]))
		worst_offset = maxf(worst_offset, absf(game.player.camera.h_offset) + absf(game.player.camera.v_offset))
	print("STABILITY unbalanced: max yaw change %.6f deg, max camera offset %.4f, accuracy %s" % [rad_to_deg(worst_yaw), worst_offset, game.engine.get_snapshot().metrics.accuracy])
	assert_gt(worst_offset, 0.0, "the shake really ran")
	assert_eq(game.player.camera.h_offset, 0.0, "the shake ends with the camera centred")
	assert_eq(game.player.camera.v_offset, 0.0)
	_assert_same_pose(before, "unbalanced START")

func test_wrong_preset_start_leaves_the_pose_alone() -> void:
	await _load_rotor("0", "6")
	var before := _pose()
	game.player.try_interact(_start_button())
	await get_tree().create_timer(1.0).timeout
	assert_eq(game.engine.get_snapshot().metrics.accuracy < 100.0, true, "the wrong default preset costs accuracy")
	_assert_same_pose(before, "wrong-preset START")

func test_successful_spin_leaves_the_pose_alone() -> void:
	await _load_rotor("0", "6")
	game.world.stations.centrifuge.select_preset(3000, 10)
	var before := _pose()
	game.player.try_interact(_start_button())
	await get_tree().create_timer(4.6).timeout
	assert_true(game.world.specimens.items["SPC-1001A"].spun, "the spin finished")
	_assert_same_pose(before, "successful spin")

func test_shake_is_a_camera_offset_only() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 1.65), deg_to_rad(342.0))
	player.head.rotation.x = deg_to_rad(10.0)
	await get_tree().physics_frame
	var before := _pose()
	for round in range(3):
		# Overlapping shakes must not stack up or leave anything behind.
		player.shake(0.02, 0.22)
		await get_tree().create_timer(0.1).timeout
		player.shake(0.05, 0.3)
		await get_tree().create_timer(0.5).timeout
	assert_eq(player.camera.h_offset, 0.0)
	assert_eq(player.camera.v_offset, 0.0)
	_assert_same_pose(before, "overlapping shakes")
	assert_true(player.camera.transform.is_equal_approx(Transform3D.IDENTITY), "the camera is back on the head")

func test_release_focus_restores_the_exact_pre_focus_view() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 1.65), deg_to_rad(334.0))
	player.head.rotation.x = deg_to_rad(-12.0)
	await get_tree().physics_frame
	var before := _pose()
	var camera_before := player.camera.global_transform
	player.focus_on(game.world.stations.centrifuge.focus_transform(), Callable())
	await get_tree().create_timer(0.6).timeout
	assert_true(player.focused)
	player.release_focus()
	await get_tree().create_timer(0.6).timeout
	assert_false(player.focused)
	_assert_same_pose(before, "focus and release")
	assert_true(player.camera.global_transform.is_equal_approx(camera_before), "the camera is exactly where it was before focusing")
	assert_false(player.camera.top_level)

func test_release_focus_during_a_pending_arrival_still_restores_the_view() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 1.65), deg_to_rad(334.0))
	await get_tree().physics_frame
	var before := _pose()
	player.focus_on(game.world.stations.centrifuge.focus_transform(), Callable())
	await get_tree().create_timer(0.1).timeout
	player.release_focus()
	await get_tree().create_timer(0.7).timeout
	_assert_same_pose(before, "release mid-tween")

func test_player_stops_dead_when_input_stops() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 3.5), 0.0)
	await get_tree().physics_frame
	Input.action_press("move_forward")
	Input.action_press("sprint")
	# 0.3 s at 5 m/s covers 1.5 m: still short of the counter 2.3 m away.
	await get_tree().create_timer(0.3).timeout
	assert_gt(player.velocity.length(), 4.0, "sprinting")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rest := player.global_position
	var worst := 0.0
	for frame in range(120):
		await get_tree().physics_frame
		worst = maxf(worst, player.global_position.distance_to(rest))
		assert_almost_eq(player.velocity.x, 0.0, 0.0001, "no horizontal velocity at rest")
		assert_almost_eq(player.velocity.z, 0.0, 0.0001)
	print("STABILITY rest: drift %.6f m over 2 s after a sprint stops" % worst)
	assert_lt(worst, 0.0005, "no drift while at rest")

func test_telemetry_is_read_only() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 1.65), deg_to_rad(342.0))
	await get_tree().physics_frame
	var before := _pose()
	var telemetry := Telemetry.new("user://test_stability_telemetry.json")
	add_child_autofree(telemetry)
	for i in range(10):
		telemetry.write_now()
		await get_tree().process_frame
	_assert_same_pose(before, "telemetry writes")
	DirAccess.remove_absolute("user://test_stability_telemetry.json")

func test_mouse_motion_is_ignored_for_a_few_frames_after_the_pointer_is_captured() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 3.0), deg_to_rad(334.0))
	var yaw := player.rotation.y
	# X11 reports the warp to the window centre on capture as one huge relative motion.
	player.recapture_if_wanted()
	player._begin_capture_settle()
	assert_false(player.apply_look(Vector2(-180, 40)), "the capture warp is swallowed")
	assert_eq(player.rotation.y, yaw, "yaw did not turn")
	for frame in range(Player.CAPTURE_SETTLE_FRAMES + 1):
		await get_tree().process_frame
	assert_true(player.apply_look(Vector2(100, 0)), "deliberate movement turns the player again")
	assert_almost_eq(wrapf(player.rotation.y - yaw, -PI, PI), -100.0 * Player.MOUSE_SENS, 0.00001)

func test_mouse_look_turns_yaw_and_clamps_pitch() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 3.0), 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	player.apply_look(Vector2(0, -100000))
	assert_almost_eq(player.head.rotation.x, Player.PITCH_LIMIT, 0.0001, "looking up stops at 80 degrees")
	player.apply_look(Vector2(0, 100000))
	assert_almost_eq(player.head.rotation.x, -Player.PITCH_LIMIT, 0.0001)
	player.apply_look(Vector2(-40, 0))
	assert_almost_eq(player.rotation.y, 40.0 * Player.MOUSE_SENS, 0.00001, "moving the mouse left turns the player left")

func test_synthetic_engine_motion_never_turns_the_player() -> void:
	var player: Player = game.player
	player.teleport_to(Vector3(6.4, 0, 3.0), deg_to_rad(342.0))
	for frame in range(Player.CAPTURE_SETTLE_FRAMES + 2):
		await get_tree().process_frame
	var yaw := player.rotation.y
	var synthetic := InputEventMouseMotion.new()
	synthetic.device = Player.INTERNAL_DEVICE_ID
	synthetic.relative = Vector2(-150, 60)
	assert_false(player.handle_motion(synthetic), "hover-refresh motion is not the player moving")
	assert_eq(player.rotation.y, yaw)
	var real := InputEventMouseMotion.new()
	real.relative = Vector2(-150, 0)
	assert_true(player.handle_motion(real), "motion from a real device still turns the player")
	assert_ne(player.rotation.y, yaw)
