class_name PipetteSim extends RefCounted
## Physics of a two-stop air-displacement pipette (P1000). No scene dependency: the rig
## supplies an env Dictionary {zone: "tube"|"cup"|"air", height, tilt_deg, against_wall}.

signal note(text: String, tone: String)

const TARGET_UL := 500
const DEFAULT_UL := 1000
const MIN_UL := 100
const MAX_UL := 1000
const FIRST_STOP := 1.0
const SECOND_STOP := 1.25
const SERUM_UL := 2000.0
const COLUMN_BOTTOM_H := 0.05805
const COLUMN_H := 0.04095
const GEL_MARGIN := 0.004
const DEEP := 0.02
const SLOW_RELEASE := 2.0
const BUBBLE_KEEP := 0.92
const SNAP_KEEP := 0.75
const TILT_LIMIT := 20.0
const TILT_GAIN := 1.06
const DEEP_GAIN := 0.06
const FILM := 0.06
const NO_WALL_LOSS := 0.06
const SPEED_SMOOTH_SEC := 0.1

var setting := DEFAULT_UL
var has_tip := false
var tip_used := false
var plunger := 0.0
var liquid_ul := 0.0
var fluid := "serum"
var taken_ul := 0.0
var contaminated := false
var flags: Array[String] = []
var _wet := false
var _drawn_ul := 0.0
var _delivered := 0.0
var _spilled := 0.0
var _dispensing := false
var _blown_out := false
var _speed := 0.0
var _noted := {}

func reset() -> void:
	setting = DEFAULT_UL
	has_tip = false
	tip_used = false
	plunger = 0.0
	fluid = "serum"
	taken_ul = 0.0
	_clear_attempt()

func _clear_attempt() -> void:
	liquid_ul = 0.0
	contaminated = false
	_wet = false
	_drawn_ul = 0.0
	_delivered = 0.0
	_spilled = 0.0
	_dispensing = false
	_blown_out = false
	_speed = 0.0
	flags.clear()
	_noted.clear()

func begin_tube(fluid_value: String, taken: float) -> void:
	fluid = fluid_value
	taken_ul = taken

func cancel_attempt() -> void:
	if _wet:
		tip_used = true
	plunger = 0.0
	_clear_attempt()

func level_height() -> float:
	return COLUMN_H * clampf(1.0 - taken_ul / SERUM_UL, 0.0, 1.0)

func delivered_ul() -> float:
	return _delivered

func dispensing() -> bool:
	return _dispensing

func set_dial(ul: int) -> String:
	if plunger > 0.01 or liquid_ul > 0.0:
		return "Set the volume before you aspirate."
	setting = clampi(ul, MIN_UL, MAX_UL)
	return ""

func mount_tip() -> void:
	has_tip = true
	tip_used = false
	_clear_attempt()

func eject_tip(over_waste: bool) -> String:
	if not has_tip:
		return "There is no tip to eject."
	if not over_waste:
		return "Hold the tip over the tip waste to eject it."
	has_tip = false
	tip_used = false
	plunger = 0.0
	_clear_attempt()
	return ""

func update_env(env: Dictionary) -> void:
	if env["zone"] == "tube" and has_tip and env["height"] <= GEL_MARGIN and not flags.has("gel"):
		contaminated = true
		_wet = true
		_flag("gel", "The tip touched the gel. That %s is contaminated: eject the tip." % fluid, "oops")

func move_plunger(target: float, dt: float, env: Dictionary, snapped := false) -> void:
	target = clampf(target, 0.0, SECOND_STOP)
	var dp := target - plunger
	var k := 1.0 - exp(-dt / SPEED_SMOOTH_SEC)
	var inst := absf(dp) / maxf(dt, 0.0001)
	if dp < 0.0:
		_speed = lerpf(_speed, inst, k)
	elif dp > 0.0:
		_speed = 0.0
	else:
		_speed = lerpf(_speed, 0.0, k)
	if dp < 0.0:
		_draw(-dp, env, snapped)
	elif dp > 0.0:
		_press(plunger, target, env)
	plunger = target
	update_env(env)

func _draw(travel: float, env: Dictionary, snapped: bool) -> void:
	var drawn := setting * travel
	if env["zone"] != "tube" or not has_tip or env["height"] >= level_height():
		return
	if plunger > FIRST_STOP + 0.001:
		_flag("second_stop", "You aspirated from the second stop: that draws too much.", "warn")
	if setting != TARGET_UL:
		_flag("dial")
	if tip_used and not flags.has("reused"):
		contaminated = true
		_flag("reused", "That tip was already used: a used tip contaminates the sample.", "oops")
	var keep := 1.0
	if snapped:
		keep = SNAP_KEEP
		_flag("snapped", "The plunger snapped back: bubbles and a short draw.", "oops")
	elif _speed > SLOW_RELEASE:
		keep = BUBBLE_KEEP
		_flag("bubbles", "Too fast: ease the plunger up slowly.", "warn")
	var gain := 1.0
	if absf(env["tilt_deg"]) > TILT_LIMIT:
		gain = TILT_GAIN
		_flag("tilted", "Hold the pipette vertical while aspirating.", "warn")
	var immersion: float = level_height() - env["height"]
	if immersion > DEEP:
		_flag("deep", "Too deep: keep the tip just under the surface.", "warn")
	var available := immersion / COLUMN_H * SERUM_UL
	var want := drawn * keep * gain
	var got := minf(want, available)
	if got < want - 0.5:
		_flag("air", "The tip came out of the %s and drew air." % fluid, "warn")
	liquid_ul += got
	_drawn_ul += got
	taken_ul += got
	_wet = true

func _press(from: float, to: float, env: Dictionary) -> void:
	if from < FIRST_STOP and to >= FIRST_STOP:
		if liquid_ul > 0.0:
			_release(liquid_ul * (1.0 - FILM), env, true)
		elif env["zone"] == "tube" and env["height"] < level_height():
			_note_once("blew", "Press to the first stop before the tip goes into the %s." % fluid)
	if from < SECOND_STOP - 0.0001 and to >= SECOND_STOP - 0.0001 and _dispensing and liquid_ul > 0.0:
		_release(liquid_ul, env, false)
		_blown_out = true

func _release(amount: float, env: Dictionary, first: bool) -> void:
	liquid_ul -= amount
	match env["zone"]:
		"cup":
			var loss := 0.0
			if first and not env["against_wall"]:
				loss = NO_WALL_LOSS
				_flag("no_wall", "Touch the tip to the cup wall at an angle when you dispense.", "warn")
			_delivered += amount * (1.0 - loss)
			_dispensing = true
		"tube":
			taken_ul = maxf(0.0, taken_ul - amount)
		_:
			_spilled += amount
			_dispensing = true
			_flag("spilled", "Dispensed outside the cup.", "oops")

func dispense_complete() -> bool:
	return _dispensing and plunger <= 0.05

func take_result() -> Dictionary:
	if _delivered > 0.0 and not _blown_out:
		_flag("no_blowout")
	var volume := _delivered
	if flags.has("deep") and _delivered > 0.0:
		volume += _drawn_ul * DEEP_GAIN
	var result := {"volumeUl": roundi(volume), "contaminated": contaminated, "flags": flags.duplicate()}
	tip_used = true
	_clear_attempt()
	return result

func _flag(code: String, text := "", tone := "warn") -> void:
	if flags.has(code):
		return
	flags.append(code)
	if text != "":
		note.emit(text, tone)

func _note_once(key: String, text: String) -> void:
	if _noted.has(key):
		return
	_noted[key] = true
	note.emit(text, "warn")
