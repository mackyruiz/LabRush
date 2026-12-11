extends GutTest

## Rotor slots must be easy to aim at: from the stand point and +-30 degrees, empty-handed,
## holding the sample tube or the balance tube, and with tubes already standing in the rotor
## (a tube in slot 7 used to hide slot 1 from the stand point). The real player ray does the
## casting and `Player.aim_target()` is what E would act on.
##
## Limits, and why: two neighbouring slots are 0.14 m apart, so a sideways error can only be
## forgiven up to about half of that (2.5 to 3 degrees from the stand point, less from the
## side); and a tube standing next to a slot is also a target, so beside a loaded slot the
## sideways tolerance is the same 1.5 degrees on both. Vertical error has no such limit.

const QaScript = preload("res://scripts/app/qa.gd")
const SAVE_PATH := "user://test_rotor_aim.json"
const APPROACHES := [0.0, -30.0, 30.0]
## Aim errors in degrees, applied to a ray that is dead on the target.
const PITCH_ERRORS := [0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0]
const YAW_ERRORS := [0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.0, -2.0, 3.0, -3.0]
const REQUIRED_RATE := 0.99
const FORGIVEN_EVERYWHERE := ["centre", "pitch 0.5", "pitch 1.0", "pitch 1.5", "pitch 2.0", "yaw 0.5", "yaw 1.0", "yaw 1.5"]
var game: Node
var main: Node3D
var driver
var original_save: SaveStore
## kind -> [hits, rays], over every slot and over slot 1 alone.
var all_slots := {}
var slot_one := {}
var misses: Array[String] = []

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
	all_slots = {}
	slot_one = {}
	misses = []
	await get_tree().physics_frame
	await get_tree().physics_frame

func after_each() -> void:
	game.ui.close_all()
	main.queue_free()
	await get_tree().process_frame
	game.save = original_save
	game.new_shift()
	DirAccess.remove_absolute(SAVE_PATH)

func _slot(index: int) -> Slot:
	return game.world.specimens.get_slot("rotor", str(index))

func _tube() -> LabItem:
	return game.world.specimens.items["SPC-1001A"]

func _prepare_order() -> void:
	await driver.complete_qc()
	await driver.receive()
	assert_true(await driver.accession_order([
		{"specimenId": "SPC-1001A", "accepted": true},
		{"specimenId": "SPC-1001B", "accepted": true},
	], ["GOLD_SST", "LAVENDER_EDTA"]))

## The player at the centrifuge's stand point, rotated about `target` by `approach` degrees.
func _stand(target: Vector3, approach: float) -> void:
	var station: StationBase = game.world.stations.centrifuge
	var stand: Vector3 = station.to_global(station.data.stand)
	var pivot := Vector3(target.x, 0, target.z)
	var offset := Vector3(stand.x, 0, stand.z) - pivot
	game.player.teleport_to(pivot + offset.rotated(Vector3.UP, deg_to_rad(approach)), 0.0)

## What the crosshair sits on for a slot: its marker, or the middle of the tube in it.
func _look_at(slot: Slot) -> Vector3:
	return slot.global_position + (slot.global_basis.y * 0.07 if slot.item != null else Vector3.ZERO)

## Points the player's view at `target` plus an error (x = yaw, y = pitch, degrees).
func _aim(target: Vector3, error: Vector2 = Vector2.ZERO) -> void:
	var player: Player = game.player
	var direction: Vector3 = target - player.camera.global_position
	player.rotation.y = atan2(-direction.x, -direction.z) + deg_to_rad(error.x)
	player.head.rotation.x = atan2(direction.y, Vector2(direction.x, direction.z).length()) + deg_to_rad(error.y)
	player.ray.force_raycast_update()

func _kind(error: Vector2) -> String:
	if error.x != 0.0:
		return "yaw %.1f" % absf(error.x)
	if error.y != 0.0:
		return "pitch %.1f" % absf(error.y)
	return "centre"

func _count(into: Dictionary, kind: String, hit: bool) -> void:
	if not into.has(kind):
		into[kind] = [0, 0]
	into[kind][1] += 1
	if hit:
		into[kind][0] += 1

## Aims at every rotor slot from every approach with every error and records how often the
## player's resolved aim target is that slot (or the tube standing in it).
func _sweep() -> void:
	var player: Player = game.player
	var errors: Array[Vector2] = [Vector2.ZERO]
	for pitch in PITCH_ERRORS:
		errors.append(Vector2(0, pitch))
	for yaw in YAW_ERRORS:
		errors.append(Vector2(yaw, 0))
	for index in range(12):
		var slot := _slot(index)
		var target := _look_at(slot)
		for approach in APPROACHES:
			_stand(target, approach)
			for error in errors:
				_aim(target, error)
				var got = player.aim_target()
				var hit: bool = got == slot or (slot.item != null and got == slot.item)
				_count(all_slots, _kind(error), hit)
				if index == 0:
					_count(slot_one, _kind(error), hit)
				if not hit and misses.size() < 200:
					misses.append("slot %d approach %.0f %s -> %s" % [index + 1, approach, error, _describe(got)])

func _describe(collider: Object) -> String:
	if collider == null:
		return "nothing"
	if collider is Slot:
		return "slot %s" % (int(collider.slot_arg) + 1)
	if collider is LabItem:
		return "item %s %s" % [collider.kind, collider.specimen_id]
	return String(collider.get_path()).replace("/root/GutRunner/", "")

func _rate(stats: Dictionary, kind: String) -> float:
	return float(stats[kind][0]) / float(stats[kind][1])

func _digest(stats: Dictionary) -> String:
	var keys := stats.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append("%s %d/%d" % [key, stats[key][0], stats[key][1]])
	return ", ".join(parts)

## Every slot forgives FORGIVEN_EVERYWHERE; slot 1 also forgives a 2 degree sideways error;
## with `unloaded`, so does every other slot.
func _check(label: String, unloaded: bool) -> void:
	print("ROTOR %s | all slots: [%s]" % [label, _digest(all_slots)])
	print("ROTOR %s | slot 1:    [%s]" % [label, _digest(slot_one)])
	for kind in FORGIVEN_EVERYWHERE:
		assert_gte(_rate(all_slots, kind), REQUIRED_RATE, "%s: every slot, %s" % [label, kind])
		assert_gte(_rate(slot_one, kind), REQUIRED_RATE, "%s: slot 1, %s" % [label, kind])
	assert_gte(_rate(slot_one, "yaw 2.0"), REQUIRED_RATE, "%s: slot 1, yaw 2.0" % label)
	if unloaded:
		assert_gte(_rate(all_slots, "yaw 2.0"), REQUIRED_RATE, "%s: every slot, yaw 2.0" % label)
	for miss in misses.slice(0, 4):
		print("   MISS ", miss)

func test_empty_handed_empty_rotor() -> void:
	_sweep()
	_check("empty-handed, empty rotor", true)

func test_holding_the_balance_tube() -> void:
	game.player.try_interact(game.world.specimens.balance)
	assert_eq(game.player.held, game.world.specimens.balance)
	_sweep()
	_check("holding the balance tube", true)

func test_holding_the_sample_tube() -> void:
	await _prepare_order()
	game.player.try_interact(_tube())
	assert_eq(game.player.held, _tube())
	_sweep()
	_check("holding the sample tube", true)

func test_sample_in_slot_seven_empty_handed() -> void:
	await _prepare_order()
	assert_true(await driver.carry(_tube(), "rotor", "6"))
	await get_tree().physics_frame
	_sweep()
	_check("sample tube in slot 7, empty-handed", false)

func test_sample_in_slot_seven_holding_the_balance() -> void:
	await _prepare_order()
	assert_true(await driver.carry(_tube(), "rotor", "6"))
	game.player.try_interact(game.world.specimens.balance)
	assert_eq(game.player.held, game.world.specimens.balance)
	_sweep()
	_check("sample tube in slot 7, holding the balance", false)

func test_both_tubes_loaded() -> void:
	await _prepare_order()
	assert_true(await driver.carry(_tube(), "rotor", "0"))
	assert_true(await driver.carry(game.world.specimens.balance, "rotor", "6"))
	await get_tree().physics_frame
	_sweep()
	_check("sample in slot 1 and balance in slot 7", false)

func test_the_rotor_is_tipped_toward_the_player() -> void:
	var far := _slot(0)
	var near := _slot(6)
	assert_gt(far.global_position.y, near.global_position.y + 0.15, "slot 1 stands higher than slot 7")
	assert_gt(far.global_basis.y.z, 0.3, "the rotor's normal leans toward the player")
	# From the stand point the sight line meets the rotor at a steep angle, not a grazing one.
	var stand: Vector3 = game.world.stations.centrifuge.to_global(game.world.stations.centrifuge.data.stand)
	var eye := stand + Vector3(0, 1.6, 0)
	var sight := (far.global_position - eye).normalized()
	assert_gt(rad_to_deg(asin(-far.global_basis.y.dot(sight))), 35.0, "angle between the line of sight and the rotor")

## Holds the sample tube, looks a little off slot 1 and presses E.
func test_pressing_e_places_the_held_tube_in_the_snapped_slot() -> void:
	await _prepare_order()
	game.player.try_interact(_tube())
	_stand(_slot(0).global_position, 0.0)
	_aim(_slot(0).global_position, Vector2(1.0, 1.5))
	assert_eq(game.player.aim_target(), _slot(0), "the slightly-off aim resolves to slot 1")
	_press_interact()
	assert_eq(_slot(0).item, _tube(), "E placed the tube in slot 1")
	assert_null(game.player.held)

func test_the_assist_never_weakens_the_placement_rules() -> void:
	# The lavender EDTA tube must not be centrifuged; aiming well at slot 1 does not change that.
	await _prepare_order()
	var edta: LabItem = game.world.specimens.items["SPC-1001B"]
	game.player.try_interact(edta)
	assert_eq(game.player.held, edta)
	_stand(_slot(0).global_position, 0.0)
	_aim(_slot(0).global_position, Vector2(1.0, 1.5))
	assert_eq(game.player.aim_target(), _slot(0), "the aim still snaps to slot 1")
	_press_interact()
	assert_null(_slot(0).item, "the placement was refused")
	assert_eq(game.player.held, edta, "and the tube is still in hand")

func test_an_occupied_slot_is_named_as_occupied_while_holding_something() -> void:
	await _prepare_order()
	assert_true(await driver.carry(_tube(), "rotor", "0"))
	game.player.try_interact(game.world.specimens.balance)
	_stand(_slot(0).global_position, 0.0)
	_aim(_look_at(_slot(0)))
	assert_eq(game.player.aim_target(), _slot(0))
	assert_string_contains(_slot(0).get_prompt(game.player), "Rotor slot 1")
	assert_string_contains(_slot(0).get_prompt(game.player), "occupied")

func test_the_snapped_slot_is_highlighted_and_named_in_the_prompt() -> void:
	await _prepare_order()
	assert_true(await driver.carry(_tube(), "rotor", "6"))
	_stand(_slot(0).global_position, 0.0)
	_aim(_slot(0).global_position, Vector2(1.5, 2.0))
	assert_eq(game.player.aim_target(), _slot(0))
	game.player.refresh_aim_feedback(true)
	assert_string_contains(game.ui.hud.prompt.text, "rotor slot 1")
	assert_true(_slot(0)._aim_ring.visible, "the snapped slot's ring is lit")
	assert_false(_slot(6)._aim_ring.visible, "and no other slot's")
	# Looking well away from the rotor clears both.
	game.player.head.rotation.x = deg_to_rad(40.0)
	game.player.ray.force_raycast_update()
	game.player.refresh_aim_feedback(true)
	assert_false(_slot(0)._aim_ring.visible)
	assert_eq(game.ui.hud.prompt.text, "")
	# An uncaptured pointer targets nothing.
	_aim(_slot(0).global_position, Vector2(1.5, 2.0))
	game.player.refresh_aim_feedback(false)
	assert_false(_slot(0)._aim_ring.visible)
	assert_eq(game.ui.hud.prompt.text, "")

func _press_interact() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	game.player._unhandled_input(event)
