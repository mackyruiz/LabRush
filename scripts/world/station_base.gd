class_name StationBase
extends Node3D

var data: Dictionary = {}
var station_id: String = ""
var props: Dictionary = {}
var sign_label: Label3D
## The workstation hardware whose monitor this station's panels run on, when it has one.
var pc: LabPc

func configure(value: Dictionary) -> void:
	data = value
	station_id = data["id"]
	name = station_id
	position = data["pos"]
	rotation.y = data["yaw"]

func _ready() -> void:
	_build_props()
	sign_label = add_label(data.get("label", station_id), Vector3(0, 2.05, -0.2), 48, 0.004)
	# Hanging signs turn to face the viewer, so they never read mirrored from behind.
	sign_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	Fonts.set_label3d_outline(sign_label, 12)
	build_station()

func build_station() -> void:
	pass

func reset_order() -> void:
	pass

func set_objective(on: bool) -> void:
	sign_label.modulate = Color("5eead4") if on else Color("e6f1ff")

func focus_transform() -> Transform3D:
	if pc != null:
		return pc.zoom_transform(get_tree().root.get_node("Game").player.camera)
	var cam: Vector3 = to_global(data["cam"])
	var look: Vector3 = to_global(data["look"])
	return Transform3D(Basis.IDENTITY, cam).looking_at(look, Vector3.UP)

func add_box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = material(color)
	add_child(mi)
	return mi

## A text label in the world, in Inter Bold with a dark outline for contrast on any background.
## The glyph height in metres is about font_size * pixel_size.
func add_label(text: String, pos: Vector3, font_size: int = 24, pixel_size: float = 0.002) -> Label3D:
	var label_node := Label3D.new()
	label_node.text = text
	label_node.position = pos
	Fonts.style_label3d(label_node, font_size, pixel_size)
	label_node.modulate = Color("e6f1ff")
	label_node.outline_modulate = Color("0b1220")
	add_child(label_node)
	return label_node

func add_interactable(text: String, pos: Vector3, size: Vector3, callback: Callable) -> Interactable:
	var target := Interactable.new()
	target.label = text
	target.position = pos
	target.on_interact = callback
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = size.y * 0.5
	target.add_child(cs)
	add_child(target)
	return target

func add_slot(kind: String, arg: String, pos: Vector3, text: String = "") -> Slot:
	var anchor := Slot.new()
	anchor.slot_kind = kind
	anchor.slot_arg = arg
	anchor.label = text if not text.is_empty() else kind.replace("_", " ")
	anchor.position = pos
	add_child(anchor)
	var game := get_tree().root.get_node("Game")
	game.world.specimens.register_slot(anchor)
	return anchor

static func material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat

func _prop(model: String, pos: Vector3 = Vector3.ZERO, yaw: float = 0, collider: bool = false) -> Node3D:
	var node := Kit.spawn(model, to_global(pos), yaw, self)
	if collider:
		Kit.add_box_collider(node)
	if not props.has(model):
		props[model] = node
	return node

func _add_pc(user: String, monitor: Vector3, keyboard: Vector3, mouse: Vector3, client: Vector3) -> LabPc:
	var node := LabPc.create(data.get("label", station_id), user, monitor, keyboard, mouse, client)
	add_child(node)
	return node

func _build_props() -> void:
	if station_id in ["receiving", "accession", "centrifuge", "aliquot", "qc"]:
		var cabinet := "kitchenCabinetDrawer" if station_id in ["accession", "aliquot"] else "kitchenCabinet"
		_prop(cabinet, Vector3(-0.43, 0, 0), 0, true)
		_prop(cabinet, Vector3(0.43, 0, 0), 0, true)
	match station_id:
		"receiving":
			pc = _add_pc("R. Chen, MLT", Vector3(0.45, 0.9, -0.22), Vector3(0.45, 0.9, 0.04), Vector3(0.74, 0.9, 0.04), Vector3(0.12, 0.9, -0.26))
			add_box(Vector3(1.4, 0.65, 0.04), Vector3(0, 1.48, -0.42), Color("7ea8b9"))
			add_label("PATIENT SERVICES", Vector3(0, 1.68, -0.393), 26, 0.002)
		"accession":
			pc = _add_pc("R. Chen, MLT", Vector3(0.6, 0.9, -0.27), Vector3(0.49, 0.9, -0.04), Vector3(0.785, 0.9, -0.04), Vector3(0.27, 0.9, -0.30))
		"qc":
			pc = _add_pc("R. Chen, MLT", Vector3(0, 0.9, -0.22), Vector3(0, 0.9, 0.06), Vector3(0.30, 0.9, 0.06), Vector3(-0.33, 0.9, -0.26))
		"fridge":
			_prop("kitchenFridgeLarge", Vector3.ZERO, 0, true)
		"biohazard":
			var bin := _prop("trashcan", Vector3.ZERO, 0, true)
			for mi in bin.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = material(Color("b01b32"))
		"eyewash":
			_prop("kitchenSink", Vector3.ZERO, 0, true)
		"microscope", "report", "cls":
			_prop("desk", Vector3.ZERO, 0, true)
			if station_id == "report":
				pc = _add_pc("R. Chen, MLT", Vector3(0, 0.768, -0.17), Vector3(0, 0.768, 0.12), Vector3(0.30, 0.768, 0.12), Vector3(-0.33, 0.768, -0.22))
			elif station_id == "cls":
				# Decoration only: not assigned to `pc`, so focus stays on Nguyen.
				_add_pc("M. Nguyen, CLS", Vector3(0, 0.768, -0.17), Vector3(0, 0.768, 0.12), Vector3(0.30, 0.768, 0.12), Vector3(-0.33, 0.768, -0.22))
			if station_id == "report":
				add_box(Vector3(0.16, 0.06, 0.2), Vector3(0.5, 0.798, 0), Color("132238"))
		"printer":
			_prop("sideTableDrawers", Vector3.ZERO, 0, true)
