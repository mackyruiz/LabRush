class_name Telemetry
extends Node
## Read-only state dump for hand-play QA drivers. Only created when the game is
## started with `--qa-telemetry=<path>`; it never changes game state.

const INTERVAL := 0.2

var path: String
var _elapsed := INTERVAL

func _init(output_path: String = "") -> void:
	path = output_path
	name = "Telemetry"

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	write_now()

func snapshot() -> Dictionary:
	var game: Node = get_tree().root.get_node("Game")
	var player: Player = game.player
	var ui = game.ui
	var engine_snapshot: Dictionary = game.engine.get_snapshot()
	var objective: Dictionary = engine_snapshot["objective"]
	var top = ui.top_panel() if ui != null else null
	var held = null
	if player != null and player.held != null:
		var item: LabItem = player.held
		held = {"kind": item.kind, "label": item.label, "specimenId": item.specimen_id, "test": item.test}
	return {
		"sampled_msec": Time.get_ticks_msec(),
		"player": {
			"x": player.global_position.x,
			"y": player.global_position.y,
			"z": player.global_position.z,
			"yaw_deg": fposmod(rad_to_deg(player.rotation.y), 360.0),
			"pitch_deg": rad_to_deg(player.head.rotation.x),
			"focused": player.focused,
		},
		"held": held,
		"prompt": ui.hud.prompt.text if ui != null and ui.hud != null else "",
		"objective": {"kind": objective["kind"], "station": objective["station"], "text": objective["text"]},
		"objective_station": _objective_station(objective["station"]),
		"engine_status": engine_snapshot["status"],
		"elapsedSec": engine_snapshot["elapsedSec"],
		"screen": ui.screen if ui != null else "",
		"panel": top.title if top != null else null,
		"mouse_mode": _mouse_mode_name(Input.mouse_mode),
		"look_hint": ui.hud.look_hint.visible if ui != null and ui.hud != null else false,
		"pointer_captured": game.pointer.captured(),
	}

func write_now() -> void:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(snapshot(), "\t"))
	file.close()
	DirAccess.rename_absolute(temporary, path)

## World-space station position and the point the layout says to stand on.
static func _objective_station(station_id: String) -> Variant:
	var stand = Waypoint.stand_point(station_id)
	if stand == null:
		return null
	for entry in LabLayout.STATIONS:
		if entry["id"] == station_id:
			var pos: Vector3 = entry["pos"]
			return {
				"id": station_id,
				"pos": {"x": pos.x, "y": pos.y, "z": pos.z},
				"stand": {"x": stand.x, "y": stand.y, "z": stand.z},
				"stand_yaw_deg": fposmod(rad_to_deg(float(entry["yaw"])), 360.0),
			}
	return null

static func _mouse_mode_name(mode: int) -> String:
	match mode:
		Input.MOUSE_MODE_VISIBLE: return "VISIBLE"
		Input.MOUSE_MODE_HIDDEN: return "HIDDEN"
		Input.MOUSE_MODE_CAPTURED: return "CAPTURED"
		Input.MOUSE_MODE_CONFINED: return "CONFINED"
		Input.MOUSE_MODE_CONFINED_HIDDEN: return "CONFINED_HIDDEN"
	return str(mode)
