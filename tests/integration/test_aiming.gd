extends GutTest

## Aiming the crosshair at a VISIBLE target must select that target: from the layout's
## stand point, from a +-30 degree side approach, and with +-1.5 degree aim error. The
## real player RayCast3D (reach 2.2 m, mask 1|2) does the casting and Player.aim_target()
## resolves it, so the rotor's aim assist is part of what is measured. Rotor slots are held
## to a stricter standard (see ROTOR_YAW_ERROR / ROTOR_PITCH_ERROR) and have their own
## exhaustive sweep in test_rotor_aim.gd.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_aiming.json"
const APPROACHES := [0.0, -30.0, 30.0]
## Aim error every target must forgive (degrees). A pitch error is stretched along the bench
## by the shallow (about 20 degree) viewing angle, so it is bounded by the slot spacing.
const YAW_ERROR := 1.5
const PITCH_ERROR := 0.5
## The rotor slots forgive a much larger vertical error: the rotor is tilted toward the player
## and the aim assist projects the ray onto it.
const ROTOR_YAW_ERROR := 1.5
const ROTOR_PITCH_ERROR := 2.0
const AIM_ERRORS := [
	Vector2(0, 0),
	Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(1.0, 0), Vector2(-1.0, 0), Vector2(1.5, 0), Vector2(-1.5, 0),
	Vector2(0, 0.5), Vector2(0, -0.5), Vector2(0, 1.0), Vector2(0, -1.0), Vector2(0, 1.5), Vector2(0, -1.5),
]
const ROTOR_ERRORS := AIM_ERRORS + [Vector2(0, 2.0), Vector2(0, -2.0)]
var game: Node
var main: Node3D
var driver
var original_save: SaveStore
var hits := 0
var rays := 0
var stats := {}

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
	hits = 0
	rays = 0
	stats = {}
	await get_tree().physics_frame
	await get_tree().physics_frame

func after_each() -> void:
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

func _slot(kind: String, arg: String = "") -> Slot:
	return game.world.specimens.get_slot(kind, arg)

func _button(station_id: String, label: String) -> Interactable:
	for child in game.world.stations[station_id].get_children():
		if child is Interactable and child.label == label:
			return child
	return null

## Player at the station's stand point, rotated about the target by `approach` degrees.
func _stand(station_id: String, target: Vector3, approach: float) -> void:
	var station: StationBase = game.world.stations[station_id]
	var stand: Vector3 = station.to_global(station.data.stand)
	var pivot := Vector3(target.x, 0, target.z)
	var offset := Vector3(stand.x, 0, stand.z) - pivot
	game.player.teleport_to(pivot + offset.rotated(Vector3.UP, deg_to_rad(approach)), 0.0)

## Casts the player's ray at `target` plus an aim error (x = yaw, y = pitch, degrees).
func _cast(target: Vector3, error: Vector2) -> Object:
	var player: Player = game.player
	var direction: Vector3 = target - player.camera.global_position
	player.rotation.y = atan2(-direction.x, -direction.z) + deg_to_rad(error.x)
	player.head.rotation.x = atan2(direction.y, Vector2(direction.x, direction.z).length()) + deg_to_rad(error.y)
	player.ray.force_raycast_update()
	return player.aim_target()

## Every approach and aim error against one target. Rays within the guaranteed aim error
## (YAW_ERROR / PITCH_ERROR) must select `expected`; larger errors are only reported.
func _sweep(label: String, station_id: String, target: Vector3, expected: Array, errors: Array = AIM_ERRORS, approaches: Array = APPROACHES, tolerance: Vector2 = Vector2(YAW_ERROR, PITCH_ERROR)) -> Array[String]:
	var misses: Array[String] = []
	for approach in approaches:
		_stand(station_id, target, approach)
		for error in errors:
			var collider = _cast(target, error)
			var kind := "centre"
			if error.x != 0.0:
				kind = "yaw %.1f" % absf(error.x)
			elif error.y != 0.0:
				kind = "pitch %.1f" % absf(error.y)
			if not stats.has(kind):
				stats[kind] = [0, 0]
			stats[kind][1] += 1
			rays += 1
			var guaranteed := absf(error.x) <= tolerance.x and absf(error.y) <= tolerance.y
			if collider in expected:
				hits += 1
				stats[kind][0] += 1
			elif guaranteed:
				misses.append("%s approach %.0f aim %s -> %s" % [label, approach, error, _describe(collider)])
	return misses

func _describe(collider: Object) -> String:
	if collider == null:
		return "nothing"
	if collider is Slot:
		return "slot %s:%s" % [collider.slot_kind, collider.slot_arg]
	if collider is LabItem:
		return "item %s %s" % [collider.kind, collider.specimen_id]
	if collider is Interactable:
		return "interactable " + collider.label
	return String(collider.get_path()).replace("/root/GutRunner/", "")

func _slot_expected(slot: Slot) -> Array:
	return [slot, slot.item] if slot.item != null else [slot]

func _rotor_sweep() -> Array[String]:
	var misses: Array[String] = []
	for i in range(12):
		var slot := _slot("rotor", str(i))
		misses.append_array(_sweep("rotor %d" % (i + 1), "centrifuge", _look_at(slot), _slot_expected(slot), ROTOR_ERRORS, APPROACHES, Vector2(ROTOR_YAW_ERROR, ROTOR_PITCH_ERROR)))
	return misses

## What the crosshair sits on for a slot: its marker, or the middle of the tube in it.
func _look_at(slot: Slot) -> Vector3:
	return slot.global_position + (slot.global_basis.y * 0.07 if slot.item != null else Vector3.ZERO)

func _report(label: String, misses: Array[String]) -> void:
	var parts: Array[String] = []
	var keys := stats.keys()
	keys.sort()
	for key in keys:
		parts.append("%s %d/%d" % [key, stats[key][0], stats[key][1]])
	print("AIM %s: %d/%d rays hit  [%s]" % [label, hits, rays, ", ".join(parts)])
	for miss in misses.slice(0, 6):
		print("   MISS ", miss.replace("/root/GutRunner/", ""))
	assert_eq(misses.slice(0, 8), [], "%s: %d misses within the guaranteed aim error" % [label, misses.size()])

func test_rotor_slots_each_resolve_from_the_stand_point_and_side_approaches() -> void:
	_report("rotor slots", _rotor_sweep())
	assert_eq(stats["pitch 2.0"][0], stats["pitch 2.0"][1], "every slot forgives a 2 degree vertical error")

## The root cause of the original mis-aims: 0.1 m wide, 0.12 m tall boxes at 0.1 m spacing
## overlapped their neighbours and stood in the line of sight to the far discs.
func test_rotor_slot_colliders_are_flat_and_do_not_overlap() -> void:
	var slots: Array[Slot] = []
	for i in range(12):
		slots.append(_slot("rotor", str(i)))
	for slot in slots:
		var shape := slot._collision.shape as CylinderShape3D
		assert_not_null(shape, "rotor slot %s uses a cylinder matching its disc" % slot.slot_arg)
		var top: float = slot._collision.position.y + shape.height / 2.0
		assert_lte(top, 0.02, "the collider rises at most 2 cm above the marker")
		assert_gte(shape.radius, 0.04, "at least as wide as the visible disc")
	for i in range(12):
		for j in range(i + 1, 12):
			var a := slots[i]
			var b := slots[j]
			var gap := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length() - (a._collision.shape as CylinderShape3D).radius - (b._collision.shape as CylinderShape3D).radius
			assert_gt(gap, 0.01, "rotor slots %d and %d keep a gap" % [i + 1, j + 1])

func test_rotor_slots_resolve_while_holding_an_item() -> void:
	game.player.try_interact(game.world.specimens.balance)
	assert_not_null(game.player.held, "the balance tube is in hand")
	_report("rotor slots holding the balance tube", _rotor_sweep())

func test_rotor_slots_resolve_with_tubes_in_the_rotor() -> void:
	await driver.complete_qc()
	await driver.receive()
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))
	assert_true(await driver.carry(game.world.specimens.items["SPC-1001A"], "rotor", "0"))
	assert_true(await driver.carry(game.world.specimens.balance, "rotor", "6"))
	await get_tree().physics_frame
	# The balance tube in slot 7 stands in front of slot 1 from the stand point; the rotor is
	# tilted and the aim assist ignores what is in the way, so every slot is still reachable.
	_report("rotor with a sample tube and the balance loaded", _rotor_sweep())

## The keys lie on the 30 degree deck, so each is aimed at the centre of its collider.
func _collider_centre(button: Interactable) -> Vector3:
	for child in button.get_children():
		if child is CollisionShape3D:
			return child.global_position
	return button.global_position

func test_preset_buttons_and_start_resolve_with_aim_error() -> void:
	var misses: Array[String] = []
	for label in ["3,000 × 10", "3,000 × 15", "1,000 × 5", "5,000 × 5", "Start spin", "Stop spin"]:
		var button := _button("centrifuge", label)
		assert_not_null(button, "%s exists" % label)
		misses.append_array(_sweep("key " + label, "centrifuge", _collider_centre(button), [button]))
	_report("program keys, START and STOP", misses)

func test_analyzer_ports_and_run_buttons_resolve() -> void:
	var misses: Array[String] = []
	for analyzer in ["CHEM", "HEMA", "COAG"]:
		var port := _slot("analyzer_port", analyzer)
		misses.append_array(_sweep("%s port" % analyzer, analyzer.to_lower(), port.global_position, [port]))
		var run := _button(analyzer.to_lower(), "RUN " + analyzer)
		misses.append_array(_sweep("%s RUN" % analyzer, analyzer.to_lower(), run.global_position + Vector3(0, 0.02, 0), [run]))
	_report("analyzer ports and RUN", misses)

func test_accession_scanner_rack_slot_and_reject_trays_resolve() -> void:
	var misses: Array[String] = []
	for entry in [["accession_rack", ""], ["scanner", ""], ["reject_tray", "0"], ["reject_tray", "1"], ["reject_tray", "2"]]:
		var slot := _slot(entry[0], entry[1])
		misses.append_array(_sweep("%s %s" % entry, "accession", slot.global_position, [slot]))
	_report("accession slots and reject trays", misses)

func test_other_bench_slots_resolve() -> void:
	var misses: Array[String] = []
	for entry in [["receiving", "", "receiving"], ["balance_home", "", "centrifuge"], ["centrifuge_tray", "", "centrifuge"], ["aliquot_holder", "", "aliquot"], ["aliquot_cup", "", "aliquot"]]:
		var slot := _slot(entry[0], entry[1])
		misses.append_array(_sweep(entry[0], entry[2], slot.global_position, _slot_expected(slot)))
	_report("receiving, balance, tray, aliquot slots", misses)

func test_rack_tubes_resolve_at_accession() -> void:
	await driver.complete_qc()
	await driver.receive()
	assert_true(await driver.place_rack())
	await get_tree().physics_frame
	var misses: Array[String] = []
	for specimen_id in game.world.specimens.items:
		var slot := _slot("rack_slot", specimen_id)
		# Two tall tubes stand 0.11 m apart, so from a 30 degree side one hides part of the other.
		misses.append_array(_sweep("rack slot " + specimen_id, "accession", slot.global_position + Vector3(0, 0.09, 0), _slot_expected(slot), AIM_ERRORS, APPROACHES, Vector2(0.5, 0.5)))
	_report("rack tubes at accession", misses)
