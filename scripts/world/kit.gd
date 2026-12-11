class_name Kit
extends RefCounted

const KIT_SCALE := 2.0
const DIR := "res://assets/kenney/furniture/"

static func spawn(model: String, center_bottom: Vector3, yaw: float, parent: Node3D) -> Node3D:
	var scene: PackedScene = load(DIR + model + ".glb")
	var node: Node3D = scene.instantiate()
	node.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * KIT_SCALE), Vector3.ZERO)
	parent.add_child(node)
	var box := world_aabb(node)
	var bottom_center := box.position + Vector3(box.size.x * 0.5, 0.0, box.size.z * 0.5)
	node.position += _world_transform(parent).basis.inverse() * (center_bottom - bottom_center)
	return node

static func _collect(node: Node, xf: Transform3D, bounds: Array[AABB]) -> void:
	if node is MeshInstance3D:
		var box: AABB = xf * (node as MeshInstance3D).get_aabb()
		if bounds.is_empty():
			bounds.append(box)
		else:
			bounds[0] = bounds[0].merge(box)
	for child in node.get_children():
		if child is Node3D:
			_collect(child, xf * (child as Node3D).transform, bounds)

## Works before entering the scene tree as well as with transformed parents.
static func _world_transform(node: Node3D) -> Transform3D:
	var parent := node.get_parent_node_3d()
	if parent == null or node.top_level:
		return node.transform
	return _world_transform(parent) * node.transform

static func world_aabb(node: Node3D) -> AABB:
	var bounds: Array[AABB] = []
	_collect(node, _world_transform(node), bounds)
	return bounds[0] if not bounds.is_empty() else AABB()

static func add_box_collider(node: Node3D) -> StaticBody3D:
	var box := world_aabb(node)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	cs.shape = shape
	body.transform = _world_transform(node).affine_inverse() * Transform3D(Basis.IDENTITY, box.position + box.size * 0.5)
	body.add_child(cs)
	node.add_child(body)
	return body
