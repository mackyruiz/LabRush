extends GutTest

## AimAssist picks the slot a view ray is closest to. Two flat slots 0.12 m apart (A at
## x = -0.06, B at x = +0.06) on a bench at y = 1.0, seen from the player's eye.

const EYE := Vector3(0, 1.6, 1.4)
var slot_a: Slot
var slot_b: Slot

func before_each() -> void:
	slot_a = _slot(-0.06)
	slot_b = _slot(0.06)

func _slot(x: float) -> Slot:
	var slot := Slot.new()
	slot.slot_kind = "rotor"
	slot.slot_arg = str(x)
	add_child_autofree(slot)
	slot.position = Vector3(x, 1.0, 0)
	return slot

func _tube() -> LabItem:
	var tube := LabItem.make_balance()
	add_child_autofree(tube)
	return tube

## Snaps a ray from the eye through `point`.
func _snap(point: Vector3, holding: bool = false, accepts: Callable = func(_slot) -> bool: return true, limit: float = 2.2, radius: float = AimAssist.SNAP_RADIUS) -> Slot:
	var direction := (point - EYE).normalized()
	return AimAssist.snap(EYE, direction, [slot_a, slot_b], limit, holding, accepts, radius)

func test_nearest_slot_to_the_ray_is_selected() -> void:
	assert_eq(_snap(Vector3(-0.06, 1.0, 0)), slot_a)
	assert_eq(_snap(Vector3(0.06, 1.0, 0)), slot_b)
	assert_eq(_snap(Vector3(-0.03, 1.0, 0)), slot_a, "closer to A")
	assert_eq(_snap(Vector3(0.03, 1.0, 0)), slot_b, "closer to B")

func test_a_ray_that_meets_the_plane_off_the_slot_still_snaps_to_it() -> void:
	# 5 cm in front of, behind and beside slot A.
	for offset in [Vector3(0, 0, 0.05), Vector3(0, 0, -0.05), Vector3(-0.05, 0, 0)]:
		assert_eq(_snap(slot_a.position + offset), slot_a, "offset %s" % offset)

func test_no_slot_outside_the_snap_radius_is_selected() -> void:
	assert_null(_snap(Vector3(0.0, 1.0, -0.1)), "10 cm behind both slots")
	assert_null(_snap(Vector3(-0.3, 1.0, 0)), "far to the side")
	assert_null(_snap(slot_a.position + Vector3(0, 0, 0.1)), "10 cm in front of A")
	# The radius is a parameter: 5 cm still reaches, 4 cm does not.
	assert_eq(_snap(slot_a.position + Vector3(-0.05, 0, 0), false, func(_s) -> bool: return true, 2.2, 0.06), slot_a)
	assert_null(_snap(slot_a.position + Vector3(-0.05, 0, 0), false, func(_s) -> bool: return true, 2.2, 0.04))

func test_slots_beyond_the_reach_limit_do_not_snap() -> void:
	var distance := EYE.distance_to(slot_a.position)
	assert_null(_snap(slot_a.position, false, func(_s) -> bool: return true, distance - 0.2), "an unrelated collider is nearer")
	assert_eq(_snap(slot_a.position, false, func(_s) -> bool: return true, distance + 0.2), slot_a)

func test_a_ray_pointing_away_from_the_slots_selects_nothing() -> void:
	var direction := Vector3(0, 0.3, 1).normalized()
	assert_null(AimAssist.snap(EYE, direction, [slot_a, slot_b], 2.2, false, Callable()))

func test_empty_handed_the_occupied_slot_wins_over_a_nearer_empty_one() -> void:
	slot_b.item = _tube()
	# 5 cm from A, 7 cm from B: not dead on A (that is within 4.2 cm), so the tube wins.
	assert_eq(_snap(Vector3(-0.01, 1.0, 0)), slot_b)
	assert_eq(_snap(Vector3(0.0, 1.0, 0)), slot_b, "equally far: the tube")

func test_empty_handed_a_nearer_occupied_slot_is_simply_the_nearest() -> void:
	slot_a.item = _tube()
	assert_eq(_snap(Vector3(-0.04, 1.0, 0)), slot_a)

func test_holding_an_item_the_slot_that_accepts_it_wins_over_a_nearer_one_that_does_not() -> void:
	var accepts_b: Callable = func(slot: Slot) -> bool: return slot == slot_b
	assert_eq(_snap(Vector3(-0.01, 1.0, 0), true, accepts_b), slot_b)
	var accepts_all: Callable = func(_slot) -> bool: return true
	assert_eq(_snap(Vector3(-0.01, 1.0, 0), true, accepts_all), slot_a, "both accept: the nearer")

func test_holding_an_item_an_occupied_slot_never_beats_an_empty_one_that_accepts() -> void:
	slot_a.item = _tube()
	assert_eq(_snap(Vector3(-0.015, 1.0, 0), true, func(_slot) -> bool: return true), slot_b)

func test_holding_an_item_nothing_accepts_falls_back_to_the_nearest_slot() -> void:
	assert_eq(_snap(Vector3(-0.01, 1.0, 0), true, func(_slot) -> bool: return false), slot_a)

func test_a_deliberate_aim_is_never_overridden_by_a_preference() -> void:
	slot_b.item = _tube()
	assert_eq(_snap(Vector3(-0.05, 1.0, 0)), slot_a, "dead on A, even though B holds a tube")
	var accepts_b: Callable = func(slot: Slot) -> bool: return slot == slot_b
	assert_eq(_snap(Vector3(-0.05, 1.0, 0), true, accepts_b), slot_a, "dead on A, even though only B accepts")

func test_a_tube_is_selected_through_its_body() -> void:
	slot_b.item = _tube()
	# Straight at the middle of the tube, 7 cm above its slot: the ray meets the bench 8 cm
	# behind the slot, outside any marker's radius, but it passes through the tube.
	var middle := slot_b.position + Vector3(0, 0.07, 0)
	assert_eq(_snap(middle), slot_b)
	assert_eq(_snap(middle + Vector3(0, 0, 0)), slot_b)

func test_a_tube_in_front_does_not_hide_the_marker_behind_it() -> void:
	# B is in front of A's line of sight to nothing: put A behind B on the same sight line.
	slot_a.position = Vector3(0.06, 1.0, -0.4)
	slot_b.item = _tube()
	var behind := _snap(slot_a.position)
	assert_eq(behind, slot_a, "the ray passes over the tube in front and lands on the marker behind")
	assert_eq(_snap(slot_b.position + Vector3(0, 0.07, 0)), slot_b, "aiming at the tube itself still picks it")

func test_score_is_zero_dead_on_and_one_at_the_radius() -> void:
	var direction := (slot_a.position - EYE).normalized()
	assert_almost_eq(AimAssist.score(EYE, direction, slot_a, 2.2), 0.0, 0.001)
	var edge := (slot_a.position + Vector3(-AimAssist.SNAP_RADIUS, 0, 0) - EYE).normalized()
	assert_almost_eq(AimAssist.score(EYE, edge, slot_a, 2.2), 1.0, 0.01)
