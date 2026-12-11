class_name LabWorld
extends Node3D

const STATION_DIR := "res://scripts/world/stations/"
const STATION_SCRIPTS := {
	"receiving": "receiving_station.gd", "accession": "accession_station.gd",
	"centrifuge": "centrifuge_station.gd", "aliquot": "aliquot_station.gd",
	"qc": "qc_station.gd", "chem": "analyzer_station.gd",
	"hema": "analyzer_station.gd", "coag": "analyzer_station.gd",
	"fridge": "flavor_station.gd", "biohazard": "flavor_station.gd",
	"eyewash": "flavor_station.gd", "microscope": "microscope_station.gd",
	"report": "report_station.gd", "printer": "printer_station.gd", "cls": "cls_station.gd",
}

var stations: Dictionary = {}
var specimens: SpecimenWorld
var title_camera: Camera3D
var _orbit := 0.0

func _init() -> void:
	specimens = SpecimenWorld.new()
	specimens.name = "Specimens"
	add_child(specimens)
	title_camera = Camera3D.new()
	title_camera.name = "TitleCamera"
	title_camera.cull_mask &= ~2
	add_child(title_camera)

func _ready() -> void:
	_build_room()
	for entry in LabLayout.STATIONS:
		var script: Script = load(STATION_DIR + STATION_SCRIPTS[entry["id"]])
		assert(script != null, "Station script is required: " + entry["id"])
		var station: StationBase = script.new()
		station.configure(entry)
		stations[entry["id"]] = station
		add_child(station)
	for entry in LabLayout.DECOR:
		var prop := Kit.spawn(entry["name"], entry["pos"], entry["yaw"], self)
		Kit.add_box_collider(prop)
	for pos in LabLayout.LAMPS:
		Kit.spawn("lampSquareCeiling", pos, 0, self)
		var light := OmniLight3D.new()
		light.position = Vector3(pos.x, 2.1, pos.z)
		light.omni_range = 7
		light.light_energy = 0.9
		light.shadow_enabled = false
		add_child(light)
	specimens.finish_build()
	var marker: Node3D = load("res://scripts/world/objective_marker.gd").new()
	marker.name = "ObjectiveMarker"
	add_child(marker)
	_update_title_camera()

func _build_room() -> void:
	var w := LabLayout.ROOM_W
	var d := LabLayout.ROOM_D
	var h := LabLayout.ROOM_H
	var t := LabLayout.WALL_T
	_room_box(Vector3(w, t, d), Vector3(w / 2, -t / 2, d / 2), Color("c9d3dc"))
	var ceiling := _room_box(Vector3(w, t, d), Vector3(w / 2, h + t / 2, d / 2), Color("e8edf2"))
	ceiling.layers = 2
	_room_box(Vector3(w + 2 * t, h, t), Vector3(w / 2, h / 2, -t / 2), Color("dfe6ee"))
	_room_box(Vector3(t, h, d), Vector3(-t / 2, h / 2, d / 2), Color("dfe6ee"))
	_room_box(Vector3(t, h, d), Vector3(w + t / 2, h / 2, d / 2), Color("dfe6ee"))
	_room_box(Vector3(LabLayout.DOOR_X0, h, t), Vector3(LabLayout.DOOR_X0 / 2, h / 2, d + t / 2), Color("dfe6ee"))
	var right_w := w - LabLayout.DOOR_X1
	_room_box(Vector3(right_w, h, t), Vector3(LabLayout.DOOR_X1 + right_w / 2, h / 2, d + t / 2), Color("dfe6ee"))
	var env := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("0b1220")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("9fb3c8")
	settings.ambient_light_energy = 0.6
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = settings
	add_child(env)

func _room_box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = StationBase.material(color)
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)
	return mi

func _process(delta: float) -> void:
	var game := get_tree().root.get_node("Game")
	if game.ui == null or game.ui.get("screen") != "lab":
		_orbit += delta * 0.08
		_update_title_camera()
		title_camera.make_current()

func _update_title_camera() -> void:
	title_camera.position = Vector3(7 + cos(_orbit) * 6, 3, 5 + sin(_orbit) * 6)
	title_camera.look_at(Vector3(7, 1, 5), Vector3.UP)
