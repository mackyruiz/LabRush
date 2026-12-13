class_name LabItem
extends Interactable

var kind: String = "tube"
var order_id: String = ""
var specimen_id: String = ""
var test: String = ""
var tube: String = ""
var fluid: String = ""
var slot: Slot
var home_slot: Slot
var spun: bool = false
var label_text: Label3D
var _body_shape: CollisionShape3D
var _liquid: Node3D
var _cap: MeshInstance3D
var _serum: MeshInstance3D

func to_dict() -> Dictionary:
	return {"kind": kind, "orderId": order_id, "specimenId": specimen_id, "test": test}

static func make_tube(specimen_view: Dictionary, order_view: Dictionary) -> LabItem:
	var item := LabItem.new()
	item.kind = "tube"
	item.order_id = order_view.get("id", "")
	item.specimen_id = specimen_view.get("id", "")
	item.test = specimen_view.get("test", "")
	item.tube = specimen_view.get("tube", "")
	item.label = Rules.tube_label(item.tube)
	item.name = "Tube_" + item.specimen_id
	item._tube_visuals(Rules.tube_color(item.tube), Color("7a0f1f"))
	var identity: Dictionary = specimen_view.get("label", {})
	item._add_label("%s\n%s\n%s" % [identity.get("name", ""), identity.get("dob", ""), identity.get("mrn", "")], Vector3(0, 0.067, 0.023), 32, 0.00027)
	var paper := QuadMesh.new()
	paper.size = Vector2(0.048, 0.07)
	var paper_node := MeshInstance3D.new()
	paper_node.mesh = paper
	paper_node.material_override = _material(Color.WHITE)
	paper_node.position = Vector3(0, 0.067, 0.0225)
	item.add_child(paper_node)
	return item

static func make_balance() -> LabItem:
	var item := LabItem.new()
	item.kind = "balance"
	item.label = "balance tube"
	item.name = "BalanceTube"
	item._tube_visuals(Color.WHITE, Color("cfe8e6"))
	return item

static func make_cup(specimen_id_value: String, test_value: String, fluid_value: String, order_id_value: String) -> LabItem:
	var item := LabItem.new()
	item.kind = "cup"
	item.specimen_id = specimen_id_value
	item.test = test_value
	item.fluid = fluid_value
	item.order_id = order_id_value
	item.label = "%s cup" % fluid_value
	item.name = "Cup_" + specimen_id_value
	# Built 1.3x larger than the real cup so it stays easy to see and aim at.
	item._cylinder(item, 0.034, 0.0585, 0.02925, Color(0.875, 0.914, 0.96, 0.45))
	item._cylinder(item, 0.03, 0.0325, 0.0182, _fluid_color(fluid_value))
	item._add_label("%s\n%s" % ["PT/INR" if test_value == "PT_INR" else test_value, fluid_value], Vector3(0, 0.1, 0), 32, 0.0009)
	item.label_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	item.label_text.modulate = Color("e6f1ff")
	Fonts.set_label3d_outline(item.label_text, 8)
	item.label_text.outline_modulate = Color("0b1220")
	item._collider(Vector3(0.08, 0.12, 0.08))
	return item

static func make_rack(order_view: Dictionary) -> LabItem:
	var item := LabItem.new()
	item.kind = "rack"
	item.order_id = order_view.get("id", "")
	item.label = "specimen rack"
	item.name = "SpecimenRack"
	var base := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.32, 0.06, 0.11)
	base.mesh = mesh
	base.material_override = _material(Color("f4f5f6"))
	base.position.y = 0.03
	item.add_child(base)
	var specimens: Array = order_view.get("specimens", [])
	for i in range(specimens.size()):
		var child := make_tube(specimens[i], order_view)
		child.position = Vector3((i - (specimens.size() - 1) / 2.0) * 0.11, 0.06, 0)
		child.collision_layer = 0
		item.add_child(child)
	item._body_shape = item._collider(Vector3(0.32, 0.24, 0.11))
	return item

func set_capped(on: bool) -> void:
	if _cap != null:
		_cap.visible = on

## Lowers the serum surface as the pipette draws from the tube (1.0 = untouched).
func set_serum_fraction(f: float) -> void:
	if _serum == null:
		return
	f = clampf(f, 0.02, 1.0)
	_serum.scale.y = f
	_serum.position.y = 0.05805 + 0.04095 * f * 0.5

func set_spun(fluid_value: String) -> void:
	spun = true
	fluid = fluid_value
	if _liquid != null:
		_liquid.free()
	_liquid = Node3D.new()
	add_child(_liquid)
	var height := 0.091
	_cylinder(_liquid, 0.019, height * 0.55, 0.008 + height * 0.275, Color("7a0f1f"))
	_serum = _cylinder(_liquid, 0.019, height * 0.45, 0.008 + height * 0.775, _fluid_color(fluid_value))
	if tube == "GOLD_SST":
		_cylinder(_liquid, 0.0195, 0.004, 0.008 + height * 0.55, Color("a0a5aa"))

func _tube_visuals(cap_color: Color, liquid_color: Color) -> void:
	_cylinder(self, 0.022, 0.13, 0.065, Color(0.875, 0.914, 0.96, 0.45))
	_liquid = Node3D.new()
	add_child(_liquid)
	_cylinder(_liquid, 0.019, 0.091, 0.0535, liquid_color)
	_cap = _cylinder(self, 0.025, 0.025, 0.1425, cap_color)
	_collider(Vector3(0.07, 0.16, 0.07))

func _collider(size: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position.y = size.y / 2.0
	add_child(cs)
	return cs

## A rack is picked up as a whole (its collider covers the tubes) until it is seated at
## accession, where each tube is its own target and the rack shrinks to its base so it
## does not steal aim from the tubes standing in it.
func set_tubes_targetable(on: bool) -> void:
	var size := Vector3(0.32, 0.07 if on else 0.24, 0.11)
	(_body_shape.shape as BoxShape3D).size = size
	_body_shape.position.y = size.y / 2.0

func _add_label(text: String, pos: Vector3, font_size: int, pixel_size: float) -> void:
	label_text = Label3D.new()
	label_text.text = text
	Fonts.style_label3d(label_text, font_size, pixel_size, 0)
	label_text.modulate = Color("0b1220")
	label_text.position = pos
	add_child(label_text)

static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.5
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	return mat

static func _fluid_color(fluid_value: String) -> Color:
	return Color("f2d16b") if fluid_value == "serum" else Color("e8e3b0")

static func _cylinder(parent: Node3D, radius: float, height: float, y: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mi.mesh = mesh
	mi.material_override = _material(color)
	mi.position.y = y
	parent.add_child(mi)
	return mi
