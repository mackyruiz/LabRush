extends GutTest

## The aliquot bench end to end: technique decides the cup, and the mouse steers the tip.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_pipetting.json"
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
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

func _to_aliquot() -> PipetteRig:
	await driver.complete_qc()
	await driver.receive()
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))
	assert_true(await driver.spin("SPC-1001A", 10))
	await driver.aliquot("SPC-1001A")
	return game.world.stations.aliquot.rig

func _penalty_codes() -> Array:
	return game.engine.get_snapshot().penalties.map(func(p): return p["code"])

func test_clean_technique_fills_the_cup_and_the_session_ends_when_the_tip_is_ejected() -> void:
	var rig := await _to_aliquot()
	await driver.pipette({"eject": false})
	assert_true(game.world.specimens.cups.has("SPC-1001A"))
	assert_true(game.ui.top_panel().body is PipetteHud)
	assert_eq(rig.current_step(), 6)
	rig.move_end_to(PipetteRig.WASTE + Vector3(0, PipetteRig.WASTE_SIZE.y + 0.03, 0))
	assert_true(rig.eject())
	await get_tree().process_frame
	assert_null(game.ui.top_panel())
	var entry: Dictionary = game.engine.get_snapshot().aliquots[0]
	assert_eq(entry["volumeUl"], 500)
	assert_eq(entry["flags"], [])
	assert_true(entry["accepted"])
	for code in _penalty_codes():
		assert_false(str(code).begins_with("pipette_"))

func test_aspirating_from_the_second_stop_overdraws_and_the_cup_is_rejected() -> void:
	await _to_aliquot()
	await driver.pipette({"press": 1.25, "eject": false})
	assert_false(game.world.specimens.cups.has("SPC-1001A"))
	var entry: Dictionary = game.engine.get_snapshot().aliquots[0]
	assert_eq(entry["volumeUl"], 625)
	assert_true(entry["flags"].has("second_stop"))
	assert_false(entry["accepted"])
	assert_true(_penalty_codes().has("pipette_miss_large"))
	assert_not_null(game.ui.top_panel())

func test_touching_the_gel_contaminates_the_aliquot_and_a_used_tip_contaminates_the_next() -> void:
	await _to_aliquot()
	await driver.pipette({"depth": 0.04, "eject": false})
	assert_false(game.world.specimens.cups.has("SPC-1001A"))
	assert_true(_penalty_codes().has("aliquot_contaminated"))
	assert_true(game.engine.get_snapshot().aliquots[0]["flags"].has("gel"))
	await driver.pipette({"keep_tip": true, "eject": false})
	assert_true(game.engine.get_snapshot().aliquots[1]["flags"].has("reused"))
	assert_false(game.world.specimens.cups.has("SPC-1001A"))

func test_moving_the_mouse_over_the_bench_steers_the_tip_and_the_wheel_lowers_it() -> void:
	var rig := await _to_aliquot()
	await get_tree().create_timer(0.8).timeout
	var cam: Camera3D = game.player.camera
	var world_point := rig.to_global(Vector3(PipetteRig.HOLDER.x, rig.end.y, PipetteRig.HOLDER.z))
	var at := cam.unproject_position(world_point)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)
	await get_tree().process_frame
	assert_almost_eq(rig.end.x, PipetteRig.HOLDER.x, 0.005)
	assert_almost_eq(rig.end.z, PipetteRig.HOLDER.z, 0.005)
	var before := rig.end.y
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = at
	wheel.global_position = at
	get_viewport().push_input(wheel, true)
	await get_tree().process_frame
	assert_almost_eq(rig.end.y, before - PipetteRig.WHEEL_STEP, 0.0005)

func test_dragging_the_plunger_stops_at_the_first_stop_and_springs_back_on_release() -> void:
	var rig := await _to_aliquot()
	await get_tree().create_timer(0.8).timeout
	var over_box := PipetteRig.TIP_BOX + Vector3(0, PipetteRig.TIP_BOX_SIZE.y + 0.05, 0)
	rig.move_end_to(over_box)
	rig.move_end_to(over_box - Vector3(0, 0.06, 0))
	assert_true(rig.sim.has_tip)
	var at := Vector2(640, 200)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	press.global_position = at
	get_viewport().push_input(press, true)
	await get_tree().process_frame
	var drag := InputEventMouseMotion.new()
	drag.position = at + Vector2(0, 300)
	drag.global_position = drag.position
	drag.relative = Vector2(0, 300)
	get_viewport().push_input(drag, true)
	await get_tree().create_timer(0.3).timeout
	assert_almost_eq(rig.sim.plunger, PipetteSim.FIRST_STOP, 0.001)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = at
	release.global_position = at
	get_viewport().push_input(release, true)
	await get_tree().create_timer(0.3).timeout
	assert_eq(rig.sim.plunger, 0.0)
