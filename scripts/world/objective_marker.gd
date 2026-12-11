extends Node3D

var _time := 0.0
var _station: StationBase
var _snapshot: Dictionary = {}
var _diamond: MeshInstance3D
var _diamond_material: StandardMaterial3D
var _beam_material: StandardMaterial3D
const BEAM_ALPHA := 0.55
## 1 when the player is far from the objective's stand point, 0 right at it (Waypoint.marker_fade),
## so the beam and diamond never cover the monitor or sign of the station being used.
var fade := 1.0

## Unshaded teal that ignores depth, so the marker stays visible over lamps and benches.
static func _unshaded(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.render_priority = 10
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func _ready() -> void:
	_diamond = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.5
	_diamond.mesh = mesh
	_diamond_material = _unshaded(Color("2ec4b6"))
	_diamond.material_override = _diamond_material
	_diamond.rotation = Vector3(PI / 4, 0, PI / 4)
	add_child(_diamond)
	# A thin beam below the diamond reads from across the lab even when the diamond is small.
	var beam := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.04
	beam_mesh.bottom_radius = 0.04
	beam_mesh.height = 1.1
	beam.mesh = beam_mesh
	_beam_material = _unshaded(Color(0.18, 0.77, 0.71, BEAM_ALPHA))
	beam.material_override = _beam_material
	beam.position.y = -0.72
	add_child(beam)
	var game := get_tree().root.get_node("Game")
	game.engine_changed.connect(_refresh)
	game.shift_reset.connect(func(): _refresh(game.engine.get_snapshot()))
	_refresh(game.engine.get_snapshot())

func _refresh(snapshot: Dictionary) -> void:
	_snapshot = snapshot
	var world = get_tree().root.get_node("Game").world
	var target: String = snapshot.get("objective", {}).get("station", "")
	_station = world.stations.get(target)
	for id in world.stations:
		world.stations[id].set_objective(id == target and snapshot.get("status") != "complete")

func _process(delta: float) -> void:
	_time += delta
	var game := get_tree().root.get_node("Game")
	var stand = null if _station == null else Waypoint.stand_point(_station.station_id)
	fade = 1.0
	if stand != null and game.player != null:
		fade = Waypoint.marker_fade(Waypoint.distance(game.player.global_position, stand))
	_diamond_material.albedo_color.a = fade
	_beam_material.albedo_color.a = BEAM_ALPHA * fade
	scale = Vector3.ONE * (0.6 + 0.4 * fade)
	visible = _station != null and fade > 0.01 and _snapshot.get("status") != "complete" and game.ui != null and game.ui.get("screen") == "lab"
	if _station != null:
		global_position = _station.to_global(Vector3(0, 2.3 + sin(_time * PI) * 0.08, 0))
	_diamond.rotation.y += delta
