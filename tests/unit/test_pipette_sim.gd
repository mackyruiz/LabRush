extends GutTest

## The pipette physics: every technique error maps to a measurable change in delivered volume.

var sim: PipetteSim

func before_each() -> void:
	sim = PipetteSim.new()

func _air() -> Dictionary:
	return {"zone": "air", "height": 1.0, "tilt_deg": 0.0, "against_wall": false}

func _tube(depth: float, tilt := 0.0) -> Dictionary:
	return {"zone": "tube", "height": sim.level_height() - depth, "tilt_deg": tilt, "against_wall": false}

func _cup(wall := true) -> Dictionary:
	return {"zone": "cup", "height": 1.0, "tilt_deg": 20.0, "against_wall": wall}

func _run(opts := {}) -> Dictionary:
	var o := {"dial": 500, "press": 1.0, "release": 0.8, "depth": 0.015, "tilt": 0.0, "wall": true, "blowout": true}
	o.merge(opts, true)
	sim.set_dial(o["dial"])
	sim.mount_tip()
	sim.move_plunger(o["press"], 0.2, _air())
	sim.move_plunger(0.0, o["release"], _tube(o["depth"], o["tilt"]))
	sim.move_plunger(1.0, 0.2, _cup(o["wall"]))
	if o["blowout"]:
		sim.move_plunger(1.25, 0.1, _cup(o["wall"]))
	sim.move_plunger(0.0, 0.2, _cup(o["wall"]))
	return sim.take_result()

func test_clean_technique_delivers_500() -> void:
	var r := _run()
	assert_almost_eq(float(r["volumeUl"]), 500.0, 1.0)
	assert_eq(r["flags"], [])
	assert_false(r["contaminated"])

func test_no_blowout_leaves_the_film_in_the_tip() -> void:
	var r := _run({"blowout": false})
	assert_almost_eq(float(r["volumeUl"]), 470.0, 1.0)
	assert_eq(r["flags"], ["no_blowout"])

func test_dispensing_off_the_cup_wall_leaves_a_drop() -> void:
	var r := _run({"wall": false})
	assert_almost_eq(float(r["volumeUl"]), 472.0, 1.0)
	assert_true(r["flags"].has("no_wall"))

func test_fast_release_draws_bubbles() -> void:
	var r := _run({"release": 0.1})
	assert_almost_eq(float(r["volumeUl"]), 460.0, 1.0)
	assert_true(r["flags"].has("bubbles"))

func test_tilted_aspiration_overdraws() -> void:
	var r := _run({"tilt": 25.0})
	assert_almost_eq(float(r["volumeUl"]), 530.0, 1.0)
	assert_true(r["flags"].has("tilted"))

func test_aspirating_from_the_second_stop_overdraws() -> void:
	var r := _run({"press": 1.25})
	assert_almost_eq(float(r["volumeUl"]), 625.0, 1.0)
	assert_true(r["flags"].has("second_stop"))

func test_shallow_tip_draws_air() -> void:
	var r := _run({"depth": 0.005})
	assert_almost_eq(float(r["volumeUl"]), 244.0, 1.0)
	assert_true(r["flags"].has("air"))

func test_deep_tip_carries_liquid_on_the_outside() -> void:
	var r := _run({"depth": 0.025})
	assert_almost_eq(float(r["volumeUl"]), 530.0, 1.0)
	assert_true(r["flags"].has("deep"))

func test_wrong_dial_changes_the_volume() -> void:
	var r := _run({"dial": 400})
	assert_almost_eq(float(r["volumeUl"]), 400.0, 1.0)
	assert_true(r["flags"].has("dial"))

func test_dial_is_locked_while_liquid_is_in_the_tip() -> void:
	sim.set_dial(500)
	sim.mount_tip()
	sim.move_plunger(1.0, 0.2, _air())
	sim.move_plunger(0.0, 0.8, _tube(0.015))
	assert_gt(sim.liquid_ul, 0.0)
	assert_ne(sim.set_dial(300), "")
	assert_eq(sim.setting, 500)

func test_a_used_tip_contaminates_the_next_draw() -> void:
	_run()
	assert_true(sim.has_tip)
	sim.move_plunger(1.0, 0.2, _air())
	sim.move_plunger(0.0, 0.8, _tube(0.015))
	assert_true(sim.contaminated)
	assert_true(sim.flags.has("reused"))

func test_touching_the_gel_contaminates() -> void:
	sim.mount_tip()
	sim.update_env(_tube(sim.level_height() - 0.002))
	assert_true(sim.contaminated)
	assert_true(sim.flags.has("gel"))
