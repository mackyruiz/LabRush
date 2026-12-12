extends GutTest

## PC stations: the camera zooms onto the monitor and the panel runs on its screen.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_lab_pc.json"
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

func _click_at(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
	await get_tree().process_frame

func test_using_a_terminal_zooms_onto_its_monitor_and_runs_the_panel_on_it() -> void:
	await driver.use_station("qc")
	var qc: StationBase = game.world.stations.qc
	var top = game.ui.top_panel()
	assert_eq(top.pc, qc.pc)
	assert_true(qc.pc.viewport.is_ancestor_of(top.root))
	var cam: Camera3D = game.player.camera
	var view := get_viewport().get_visible_rect().size
	var screen_top := qc.pc.project_to_view(Vector2(576, 0), cam)
	var screen_bottom := qc.pc.project_to_view(Vector2(576, 720), cam)
	var screen_left := qc.pc.project_to_view(Vector2(0, 360), cam)
	var screen_right := qc.pc.project_to_view(Vector2(LabPc.VIEWPORT_SIZE.x, 360), cam)
	# The screen fills FILL of the view along whichever axis is tighter (the window may not be 16:9).
	var fill := maxf((screen_bottom.y - screen_top.y) / view.y, (screen_right.x - screen_left.x) / view.x)
	assert_almost_eq(fill, LabPc.FILL, 0.02)
	assert_almost_eq((screen_top.y + screen_bottom.y) * 0.5, view.y * 0.5, 4.0)
	assert_false(game.ui.hud.visible)

func test_a_click_on_the_monitor_presses_the_button_under_it() -> void:
	await driver.use_station("qc")
	var qc: StationBase = game.world.stations.qc
	var top = game.ui.top_panel()
	var close: Button
	for button in top.footer.find_children("*", "Button", true, false):
		if button.text == "Close":
			close = button
	assert_not_null(close)
	await get_tree().process_frame
	await _click_at(qc.pc.project_to_view(close.get_global_rect().get_center(), game.player.camera))
	assert_null(game.ui.top_panel())

func test_clicking_beside_the_monitor_steps_away_from_the_terminal() -> void:
	await driver.use_station("qc")
	var view := get_viewport().get_visible_rect().size
	await _click_at(Vector2(4, view.y * 0.5))
	assert_null(game.ui.top_panel())
	await get_tree().create_timer(0.5).timeout
	assert_false(game.player.focused)
	assert_true(game.ui.hud.visible)

func test_the_call_provider_dialog_opens_on_the_report_monitor() -> void:
	await driver.complete_qc()
	assert_true(await driver.process_first_order())
	await driver.open_report()
	game.world.stations.report.panel.open_callback("BMP")
	assert_eq(game.ui.top_panel().pc, game.world.stations.report.pc)
	assert_true(game.ui.top_panel().title.begins_with("Call provider"))
