extends GutTest

func _mesh_bounds(node: Node3D) -> AABB:
	var bounds: Array[AABB] = []
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = child.global_transform * child.get_aabb()
		if bounds.is_empty():
			bounds.append(box)
		else:
			bounds[0] = bounds[0].merge(box)
	return bounds[0]

func test_cabinet_bottom_center_and_scale_at_both_yaws() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var center := Vector3(2.3, 0, -1.2)
	for yaw in [0.0, PI / 2.0]:
		var cabinet := Kit.spawn("kitchenCabinet", center, yaw, parent)
		var box := _mesh_bounds(cabinet)
		assert_almost_eq(box.position.y, center.y, 0.001)
		assert_almost_eq(box.get_center().x, center.x, 0.001)
		assert_almost_eq(box.get_center().z, center.z, 0.001)
		assert_almost_eq(box.end.y, 0.9, 0.01)

func test_spawn_before_tree_with_transformed_parent() -> void:
	var parent := Node3D.new()
	parent.position = Vector3(3, 0.2, -4)
	parent.rotation.y = 0.35
	var center := Vector3(1.5, 0.4, 2.5)
	var cabinet := Kit.spawn("kitchenCabinet", center, PI / 2.0, parent)
	var off_tree := Kit.world_aabb(cabinet)
	add_child_autofree(parent)
	var box := _mesh_bounds(cabinet)
	assert_almost_eq(off_tree.position, box.position, Vector3.ONE * 0.001)
	assert_almost_eq(box.position.y, center.y, 0.001)
	assert_almost_eq(box.get_center().x, center.x, 0.001)
	assert_almost_eq(box.get_center().z, center.z, 0.001)

func test_collider_matches_world_bounds_before_tree() -> void:
	var parent := Node3D.new()
	var cabinet := Kit.spawn("kitchenCabinet", Vector3(2, 0, 3), PI / 2.0, parent)
	var body := Kit.add_box_collider(cabinet)
	add_child_autofree(parent)
	assert_eq(body.collision_layer, 1)
	assert_eq(body.collision_mask, 0)
	var cs: CollisionShape3D = body.get_child(0)
	var box := _mesh_bounds(cabinet)
	var shape: BoxShape3D = cs.shape
	assert_almost_eq(shape.size, box.size, Vector3.ONE * 0.001)
	assert_almost_eq(cs.global_position, box.get_center(), Vector3.ONE * 0.001)
