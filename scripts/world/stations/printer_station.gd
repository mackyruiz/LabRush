class_name PrinterStation
extends StationBase

var _paper: MeshInstance3D
var _paper_material: StandardMaterial3D
var _paper_origin: Vector3
var _animation: Tween

func build_station() -> void:
	var tabletop := to_local(Kit.world_aabb(props["sideTableDrawers"]).end).y
	var body := add_box(Vector3(0.45, 0.25, 0.35), Vector3(0, tabletop + 0.125, 0), Color("9fb3c8"))
	Kit.add_box_collider(body)
	add_box(Vector3(0.25, 0.025, 0.015), Vector3(0, tabletop + 0.14, 0.18), Color("0b1220"))
	add_interactable("printer", Vector3(0, tabletop, 0), Vector3(0.45, 0.28, 0.38), func(_player):
		Game.ui.toast(Copy.STATION_COPY["printer"], "info", 3500))
	_paper = MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.18, 0.25)
	_paper.mesh = mesh
	_paper.rotation.x = -PI / 2
	_paper_origin = Vector3(0, tabletop + 0.14, 0.06)
	_paper.position = _paper_origin
	_paper_material = material(Color.WHITE)
	_paper_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paper.material_override = _paper_material
	_paper.hide()
	add_child(_paper)
	Game.shift_reset.connect(reset_order)

func print() -> void:
	if _animation != null:
		_animation.kill()
	_paper.position = _paper_origin
	_paper_material.albedo_color = Color.WHITE
	_paper.show()
	Game.sfx("switch")
	_animation = create_tween()
	_animation.tween_property(_paper, "position:z", _paper_origin.z + 0.25, 0.6)
	_animation.tween_interval(0.8)
	_animation.tween_property(_paper_material, "albedo_color:a", 0.0, 0.3)
	_animation.tween_callback(_paper.hide)

func reset_order() -> void:
	if _animation != null:
		_animation.kill()
		_animation = null
	if is_instance_valid(_paper):
		_paper.hide()
		_paper.position = _paper_origin
		_paper_material.albedo_color = Color.WHITE
