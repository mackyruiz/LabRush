extends GutTest

## The centrifuge's own keypad: program keys with their lamps and LCD, STOP, and START.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_centrifuge_controls.json"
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

func _station() -> CentrifugeStation:
	return game.world.stations.centrifuge

func _button(label: String) -> Interactable:
	for child in _station().get_children():
		if child is Interactable and child.label == label:
			return child
	return null

func _prepare_order() -> void:
	await driver.complete_qc()
	await driver.receive()
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))

## The engine's view of SPC-1001A.
func _specimen() -> Dictionary:
	for specimen in game.engine.get_snapshot()["activeOrder"]["specimens"]:
		if specimen["id"] == "SPC-1001A":
			return specimen
	return {}

func test_program_key_selects_preset_and_shows_it_on_the_lcd() -> void:
	game.player.try_interact(_button("3,000 × 15"))
	var station := _station()
	assert_eq(station.minutes, 15)
	assert_true(station._display.text.begins_with("P2 · 3,000 rpm · 15 min"), station._display.text)
	for i in station._led_materials.size():
		assert_eq(station._led_materials[i].emission_enabled, i == 1, "lamp %d" % (i + 1))

func test_stop_when_idle_only_informs() -> void:
	game.player.try_interact(_button("Stop spin"))
	assert_eq(game.ui.toast_log.back(), "The rotor is not spinning.")
	assert_false(_station().spinning)

func test_stop_aborts_the_spin_without_spinning_the_sample() -> void:
	await _prepare_order()
	var station := _station()
	var specimens = game.world.specimens
	var balance: LabItem = specimens.balance
	assert_true(await driver.carry(specimens.items["SPC-1001A"], "rotor", "0"))
	assert_true(await driver.carry(balance, "rotor", "6"))
	station.select_preset(3000, 10)
	station.start_spin.call_deferred()
	await get_tree().create_timer(0.5).timeout
	assert_true(station.spinning, "the spin started")
	game.player.try_interact(_button("Stop spin"))
	assert_false(station.spinning)
	await get_tree().create_timer(4.0).timeout
	assert_false(_specimen()["centrifuged"], "the aborted spin did not spin the sample")
	assert_eq(game.engine.get_snapshot()["metrics"]["accuracy"], 100)
	assert_eq(specimens.get_slot("rotor", "0").item, specimens.items["SPC-1001A"])
	assert_eq(specimens.get_slot("rotor", "6").item, balance)
	await station.start_spin()
	assert_true(_specimen()["centrifuged"], "START again completes the spin")
	assert_eq(specimens.get_slot("balance_home").item, balance)
