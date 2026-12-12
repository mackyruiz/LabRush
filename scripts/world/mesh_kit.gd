class_name MeshKit
extends RefCounted

## Coordinates this close to a sphere's centre plane count as on it: a UV sphere's vertex at
## 90 degrees has a cosine of about 1e-17, which must not be pushed out like a real +x vertex.
const PLANE_EPSILON := 1e-6


## Rounded-edge box: a UV sphere of `radius` whose vertices are pushed out by the inner
## half-extents, so the faces are flat and every edge and corner is rounded.
static func rounded_box(size: Vector3, radius: float, segments: int = 4) -> ArrayMesh:
	var r := clampf(radius, 0.0005, minf(size.x, minf(size.y, size.z)) * 0.5 - 0.0001)
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = 2.0 * r
	sphere.rings = 2 * segments
	sphere.radial_segments = 4 * segments
	var arrays := sphere.get_mesh_arrays()
	var inner := size * 0.5 - Vector3(r, r, r)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Godot's sphere has no vertex exactly on its x and z axes, so stretch it to reach `r` there.
	var reach := Vector3.ZERO
	for v in vertices:
		reach = reach.max(v.abs())
	var stretch := Vector3(r, r, r) / reach
	for i in vertices.size():
		var v := vertices[i] * stretch
		vertices[i] = v + Vector3(_side(v.x) * inner.x, _side(v.y) * inner.y, _side(v.z) * inner.z)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _side(value: float) -> float:
	return 0.0 if absf(value) < PLANE_EPSILON else signf(value)
