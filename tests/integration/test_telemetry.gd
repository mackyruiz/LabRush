extends GutTest

const SAVE_PATH := "user://test_telemetry_save.json"
const OUT_PATH := "user://test_telemetry.json"
var game: Node
var main: Node3D
var original_save: SaveStore

func before_each() -> void:
	game = get_tree().root.get_node("Game")
	original_save = game.save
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
	for path in [SAVE_PATH, OUT_PATH, OUT_PATH + ".tmp"]:
		DirAccess.remove_absolute(path)

func _read() -> Dictionary:
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(OUT_PATH)), OK, "telemetry must be valid JSON")
	return json.data

func test_writes_player_state_objective_and_stand_point_for_drivers() -> void:
	var telemetry := Telemetry.new(OUT_PATH)
	add_child_autofree(telemetry)
	game.player.teleport_to(Vector3(5.0, 0, 6.0), PI / 2.0)
	game.player.head.rotation.x = deg_to_rad(-10.0)
	await get_tree().process_frame
	telemetry.write_now()
	var state := _read()
	assert_almost_eq(float(state["player"]["x"]), 5.0, 0.01)
	assert_almost_eq(float(state["player"]["z"]), 6.0, 0.01)
	assert_almost_eq(float(state["player"]["yaw_deg"]), 90.0, 0.01)
	assert_almost_eq(float(state["player"]["pitch_deg"]), -10.0, 0.01)
	assert_eq(state["objective"]["kind"], "qc")
	assert_eq(state["objective"]["station"], "qc")
	assert_eq(state["engine_status"], "qc")
	assert_null(state["panel"])
	assert_null(state["held"])
	# QC stands 1.2 m south of the counter: the layout's stand point in world space.
	assert_almost_eq(float(state["objective_station"]["stand"]["x"]), 11.6, 0.01)
	assert_almost_eq(float(state["objective_station"]["stand"]["z"]), 1.65, 0.01)

func test_reports_open_panel_title_and_leaves_no_partial_file() -> void:
	var telemetry := Telemetry.new(OUT_PATH)
	add_child_autofree(telemetry)
	game.ui.open_journal()
	telemetry.write_now()
	assert_eq(_read()["panel"], "Journal")
	assert_false(FileAccess.file_exists(OUT_PATH + ".tmp"), "the file is replaced atomically")
