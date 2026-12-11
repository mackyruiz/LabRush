extends GutTest

## Regression: sprinting into counters, desks, analyzers and the centrifuge must never
## lift the player onto a work surface (a hand playthrough reported the camera ending up
## above the counter top). The player is stepped directly, so the sweeps run in seconds.

const SAVE_PATH := "user://test_player_collision.json"
const STEP := 1.0 / 60.0
const MAX_RISE := 0.05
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
	# Let the physics server register every collider before stepping the player.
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

## Starts at `start` facing `yaw`, holds Shift+W for `seconds`, returns the highest y reached.
func _sprint(start: Vector3, yaw: float, seconds: float = 1.5) -> float:
	var player: Player = game.player
	player.teleport_to(start, yaw)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var highest := player.global_position.y
	for i in range(int(seconds / STEP)):
		player._physics_process(STEP)
		highest = maxf(highest, player.global_position.y)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	return highest

func _yaw_toward(from: Vector3, target: Vector3) -> float:
	var direction := target - from
	return atan2(-direction.x, -direction.z)

func test_sprint_into_qc_and_aliquot_counters_front_ends_and_corners() -> void:
	var cases := {
		"qc front": [Vector3(11.6, 0, 3.0), 0.0],
		"qc east end": [Vector3(13.4, 0, 0.45), PI / 2.0],
		"qc west end": [Vector3(10.2, 0, 0.45), -PI / 2.0],
		"qc front-east corner": [Vector3(13.0, 0, 2.5), PI / 4.0],
		"aliquot front": [Vector3(8.6, 0, 3.0), 0.0],
		"aliquot east end": [Vector3(10.2, 0, 0.45), PI / 2.0],
		"aliquot front-east corner": [Vector3(9.9, 0, 2.5), PI / 4.0],
		"aliquot front-west corner": [Vector3(7.3, 0, 2.5), -PI / 4.0],
		"gap between counters": [Vector3(7.5, 0, 3.0), 0.0],
	}
	for label in cases:
		var highest := _sprint(cases[label][0], cases[label][1])
		assert_lt(highest, MAX_RISE, "%s: the player must stay on the floor (highest y %.3f)" % [label, highest])

func test_sprint_at_every_station_from_all_sides() -> void:
	for entry in LabLayout.STATIONS:
		var center: Vector3 = entry["pos"]
		var radius: float = maxf(entry["footprint"].x, entry["footprint"].y) / 2.0 + 1.2
		for k in range(12):
			var angle := k * TAU / 12.0
			var start := center + Vector3(cos(angle), 0, sin(angle)) * radius
			start.x = clampf(start.x, 0.5, 13.5)
			start.z = clampf(start.z, 0.5, 9.5)
			var highest := _sprint(start, _yaw_toward(start, center), 1.2)
			assert_lt(highest, MAX_RISE, "%s from %.0f deg: highest y %.3f" % [entry["id"], rad_to_deg(angle), highest])

func test_random_hand_walk_never_leaves_the_floor() -> void:
	var player: Player = game.player
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var highest := 0.0
	for walk in range(12):
		player.teleport_to(Vector3(rng.randf_range(0.5, 13.5), 0, rng.randf_range(1.5, 9.0)), rng.randf_range(0, TAU))
		for step in range(2400):
			if step % 20 == 0:
				for action in ["move_forward", "move_back", "move_left", "move_right"]:
					Input.action_release(action)
					if rng.randf() < 0.45:
						Input.action_press(action)
				if rng.randf() < 0.9:
					Input.action_press("sprint")
				else:
					Input.action_release("sprint")
				player.rotate_y(rng.randf_range(-1.0, 1.0))
			player._physics_process(STEP)
			highest = maxf(highest, player.global_position.y)
	assert_lt(highest, MAX_RISE, "random sprinting must never lift the player (highest y %.3f)" % highest)

## The oversized slot/terminal/item colliders live on the interact layer only; nothing the
## player can touch (layer 1) may be interactable, and the player only collides with layer 1.
func test_player_collides_only_with_world_layer_and_no_interactable_is_on_it() -> void:
	var player: Player = game.player
	assert_eq(player.collision_mask, 1, "the player must only collide with the world layer")
	assert_lte(player.floor_max_angle, deg_to_rad(30.0), "the lab has no ramps, so no slope is walkable")
	var offenders: Array[String] = []
	for node in main.find_children("*", "CollisionObject3D", true, false):
		var body := node as CollisionObject3D
		if body is Interactable:
			if body.collision_layer & player.collision_mask != 0:
				offenders.append("%s (layer %d)" % [body.get_path(), body.collision_layer])
	assert_eq(offenders, [], "interactables must not be on the player's collision mask")
