extends GutTest

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_full_shift_world.json"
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

func after_each() -> void:
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

func test_receiving_rack_is_pickable_and_placeable_through_actual_ray() -> void:
	await driver.complete_qc()
	await driver.receive()
	var rack: LabItem = game.world.specimens.rack
	var hit = await driver.ray_use("receiving", rack)
	assert_true(hit is Interactable, "Receiving counter must not occlude the rack")
	assert_eq(game.player.held, rack, "The ray interaction must pick up the rack")
	var target: Slot = game.world.specimens.get_slot("accession_rack")
	hit = await driver.ray_use("accession", target)
	assert_true(hit is Interactable, "Accession slot must protrude above the counter")
	assert_eq(target.item, rack, "The ray interaction must place the held rack")
	assert_null(game.player.held)
	assert_eq(game.engine.get_snapshot().objective.kind, "accession")

func test_full_shift_through_physical_stations_and_real_panel_callbacks() -> void:
	var completed: bool = await driver.full_shift()
	assert_true(completed, "The complete physical workflow must reach shift completion")
	if not completed:
		return
	var snapshot: Dictionary = game.engine.get_snapshot()
	assert_eq(snapshot.status, "complete")
	assert_eq(snapshot.metrics.accuracy, 100)
	assert_eq(snapshot.metrics.integrity, 100)
	assert_eq(game.ui.screen, "scorecard")
	assert_eq(snapshot.orderSummaries.size(), 3)
	assert_true(game.world.specimens.items.is_empty(), "All remaining specimen tubes must clear on order close")
	assert_true(game.world.specimens.cups.is_empty(), "Consumed cups must not retain a second specimen lifetime")
	assert_null(game.world.specimens.rack)
	assert_null(game.player.held)
	assert_eq(game.world.specimens.balance.slot, game.world.specimens.get_slot("balance_home"))
	var persisted := SaveStore.new(SAVE_PATH).get_data()
	assert_not_null(persisted.best, "The rendered scorecard must persist the best shift")
	assert_eq(persisted.best.accuracy, 100)
	assert_eq(persisted.best.integrity, 100)

func test_receive_double_click_and_stale_panel_callback_cannot_replace_racks() -> void:
	await driver.complete_qc()
	await driver.use_station("receiving")
	var receive: Callable
	for button in game.ui.top_panel().footer.find_children("*", "Button", true, false):
		if button.text == "Receive samples":
			receive = button.pressed.get_connections()[0].callable
	assert_true(receive.is_valid(), "The receiving footer must expose the receive action")
	if not receive.is_valid():
		return
	receive.call()
	var rack: LabItem = game.world.specimens.rack
	assert_not_null(rack)
	receive.call()
	assert_eq(game.world.specimens.rack, rack, "A queued second click must not destroy and respawn the active rack")
	game.ui.restart_shift()
	await driver.complete_qc()
	if receive.is_valid():
		receive.call()
	assert_null(game.engine.get_snapshot().activeOrder, "An old panel must not receive an order into a later shift")
	assert_null(game.world.specimens.rack)
