extends GutTest

func test_rounded_box_fills_its_size_and_keeps_unit_normals() -> void:
	var mesh := MeshKit.rounded_box(Vector3(0.4, 0.1, 0.2), 0.02)
	var box := mesh.get_aabb()
	assert_almost_eq(box.position, Vector3(-0.2, -0.05, -0.1), Vector3.ONE * 1e-4)
	assert_almost_eq(box.size, Vector3(0.4, 0.1, 0.2), Vector3.ONE * 1e-4)
	var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	assert_gt(normals.size(), 0)
	for normal in normals:
		assert_almost_eq(normal.length(), 1.0, 1e-4)

func test_oversized_radius_is_clamped_to_the_box() -> void:
	var mesh := MeshKit.rounded_box(Vector3(0.1, 0.1, 0.1), 1.0)
	assert_almost_eq(mesh.get_aabb().size, Vector3(0.1, 0.1, 0.1), Vector3.ONE * 1e-4)
