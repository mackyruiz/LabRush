extends GutTest

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_placement_world.json"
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

func _first_rack() -> bool:
	await driver.complete_qc()
	await driver.receive()
	return await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"])

func test_wrong_placements_and_unbalanced_spin_preserve_physical_ownership() -> void:
	var ready: bool = await _first_rack()
	assert_true(ready)
	if not ready:
		return
	var world: SpecimenWorld = game.world.specimens
	var edta: LabItem = world.items["SPC-1001B"]
	game.player.try_interact(edta)
	assert_false(world.try_place(edta, world.get_slot("rotor", "0")))
	assert_string_contains(game.ui.toast_log.back(), "Do not centrifuge")
	assert_eq(game.player.held, edta)
	game.player.return_held()
	var sst: LabItem = world.items["SPC-1001A"]
	game.player.try_interact(sst)
	assert_false(world.try_place(sst, world.get_slot("aliquot_holder")))
	assert_string_contains(game.ui.toast_log.back(), "before aliquoting")
	assert_false(world.try_place(sst, world.get_slot("analyzer_port", "CHEM")))
	assert_eq(game.ui.toast_log.back(), "Centrifuge the gold SST before loading it.")
	assert_eq(game.player.held, sst, "A vetoing analyzer engine hook must not lose the held tube")
	assert_null(world.get_slot("analyzer_port", "CHEM").item)
	game.player.return_held()
	assert_true(await driver.carry(sst, "rotor", "0"))
	assert_true(await driver.carry(world.balance, "rotor", "3"))
	await game.world.stations.centrifuge.start_spin()
	assert_eq(game.engine.get_snapshot().metrics.accuracy, 90)
	assert_eq(sst.slot, world.get_slot("centrifuge_tray"))
	assert_eq(world.balance.slot, world.get_slot("balance_home"))
	assert_true(await driver.spin("SPC-1001A", 10))
	var cup: LabItem = await driver.dispense_cup("SPC-1001A")
	assert_not_null(cup)
	if cup == null:
		return
	game.player.try_interact(cup)
	assert_false(world.try_place(cup, world.get_slot("analyzer_port", "HEMA")))
	assert_eq(game.ui.toast_log.back(), "HEMA does not run BMP. BMP goes on CHEM.")
	assert_eq(game.player.held, cup)
	game.player.return_held()
	game.player.try_interact(cup)
	var hit = await driver.ray_use("chem", world.get_slot("analyzer_port", "CHEM"))
	assert_true(hit is Interactable, "The top sample port must remain reachable above the analyzer body")
	assert_eq(world.get_slot("analyzer_port", "CHEM").item, cup)
	var run_button: Interactable
	for child in game.world.stations.chem.get_children():
		if child is Interactable and child.label == "RUN CHEM":
			run_button = child
	assert_not_null(run_button)
	if run_button == null:
		return
	hit = await driver.ray_use("chem", run_button)
	assert_eq(hit, run_button, "The analyzer RUN control must be raycast-accessible")
	await get_tree().create_timer(2.1).timeout
	assert_false(world.cups.has("SPC-1001A"), "The consumed cup must clear its own registry")
	assert_false(world.items.has("SPC-1001A"), "Aliquoting must consume the source tube without discarding its sample cup")

func test_recollect_sync_moves_an_accepted_mismatched_tube_to_reject_tray() -> void:
	await driver.complete_qc()
	assert_true(await driver.process_first_order())
	await driver.finish_first_order()
	assert_true(await driver.process_second_order())
	await driver.finish_second_order()
	await driver.receive()
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1003A", "accepted": true},
		{"specimenId": "SPC-1003B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))
	var item: LabItem = game.world.specimens.items["SPC-1003B"]
	assert_eq(item.slot.slot_kind, "rack_slot")
	await driver.open_report()
	game.world.stations.report.panel.recollect("BMP")
	assert_eq(item.slot.slot_kind, "reject_tray")
	assert_eq(item.slot.item, item)
	assert_true(game.ui.toast_log.any(func(message): return "moved to the reject tray" in message))

func test_restart_during_spin_cancels_old_timers_and_restores_balance() -> void:
	assert_true(await _first_rack())
	var world: SpecimenWorld = game.world.specimens
	assert_true(await driver.carry(world.items["SPC-1001A"], "rotor", "0"))
	assert_true(await driver.carry(world.balance, "rotor", "6"))
	var centrifuge = game.world.stations.centrifuge
	centrifuge.select_preset(3000, 10)
	centrifuge.start_spin.call_deferred()
	await get_tree().create_timer(0.5).timeout
	game.ui.restart_shift()
	await get_tree().create_timer(4.0).timeout
	assert_eq(game.engine.get_snapshot().status, "qc")
	assert_eq(game.engine.get_snapshot().metrics.accuracy, 100)
	assert_false(centrifuge.spinning)
	assert_true(world.items.is_empty())
	assert_true(world.cups.is_empty())
	assert_null(game.player.held)
	assert_eq(world.balance.slot, world.get_slot("balance_home"))
	assert_null(world.get_slot("rotor", "0").item)

func test_quit_to_title_during_analyzer_run_discards_old_results() -> void:
	assert_true(await _first_rack())
	var world: SpecimenWorld = game.world.specimens
	assert_true(await driver.carry(world.items["SPC-1001B"], "analyzer_port", "HEMA"))
	var analyzer = game.world.stations.hema
	analyzer.run_sample.call_deferred()
	await get_tree().create_timer(0.2).timeout
	game.ui.quit_to_title()
	await get_tree().create_timer(2.1).timeout
	assert_eq(game.ui.screen, "title")
	assert_eq(game.engine.get_snapshot().status, "idle")
	assert_false(analyzer.running)
	assert_true(world.items.is_empty())
	assert_true(world.cups.is_empty())
	assert_eq(world.balance.slot, world.get_slot("balance_home"))

func test_restart_mid_aliquot_leaves_no_cup_and_resets_the_pipette() -> void:
	assert_true(await _first_rack())
	assert_true(await driver.spin("SPC-1001A", 10))
	await driver.aliquot("SPC-1001A")
	await driver.pipette({"stop_at": "drawn"})
	var rig: PipetteRig = game.world.stations.aliquot.rig
	assert_gt(rig.sim.liquid_ul, 0.0)
	game.ui.restart_shift()
	await get_tree().create_timer(0.5).timeout
	assert_eq(game.engine.get_snapshot().status, "qc")
	assert_true(game.world.specimens.cups.is_empty())
	assert_null(game.world.specimens.get_slot("aliquot_cup").item)
	assert_false(game.player.focused)
	assert_false(rig.sim.has_tip)
	assert_eq(rig.sim.setting, PipetteSim.DEFAULT_UL)
