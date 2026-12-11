extends GutTest

const IDS := ["receiving", "accession", "qc", "centrifuge", "aliquot", "chem", "hema", "coag",
	"microscope", "report", "cls", "fridge", "biohazard", "eyewash", "printer"]


func _rect_corners(st: Dictionary) -> Array:
	var f: Vector2 = st["footprint"]
	var p: Vector3 = st["pos"]
	var out := []
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			var w := Vector3(sx * f.x, 0, sz * f.y).rotated(Vector3.UP, st["yaw"])
			out.append(Vector2(p.x + w.x, p.z + w.z))
	return out


func _aabb(st: Dictionary) -> Rect2:
	var c := _rect_corners(st)
	var r := Rect2(c[0], Vector2.ZERO)
	for v in c:
		r = r.expand(v)
	return r


func _dist_to_rect(pt: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - pt.x, 0.0), pt.x - r.end.x)
	var dy := maxf(maxf(r.position.y - pt.y, 0.0), pt.y - r.end.y)
	return Vector2(dx, dy).length()


func _stand_world(st: Dictionary) -> Vector2:
	var w: Vector3 = st["pos"] + (st["stand"] as Vector3).rotated(Vector3.UP, st["yaw"])
	return Vector2(w.x, w.z)


func test_station_ids():
	var ids := []
	for st in LabLayout.STATIONS:
		ids.append(st["id"])
	assert_eq(ids.size(), 15)
	var a := ids.duplicate()
	a.sort()
	var b := IDS.duplicate()
	b.sort()
	assert_eq_deep(a, b)


func test_footprints_inside_room_and_disjoint():
	var room := Rect2(0, 0, LabLayout.ROOM_W, LabLayout.ROOM_D)
	var rects := []
	for st in LabLayout.STATIONS:
		var r := _aabb(st)
		assert_true(room.grow(0.001).encloses(r), "%s inside room" % st["id"])
		rects.append(r)
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			assert_false(rects[i].intersects(rects[j]), "%s overlaps %s" % [LabLayout.STATIONS[i]["id"], LabLayout.STATIONS[j]["id"]])


func test_stand_points_clear():
	for st in LabLayout.STATIONS:
		var p := _stand_world(st)
		assert_true(p.x >= 0.35 and p.x <= LabLayout.ROOM_W - 0.35 and p.y >= 0.35 and p.y <= LabLayout.ROOM_D - 0.35, "%s stand clear of walls" % st["id"])
		for o in LabLayout.STATIONS:
			assert_true(_dist_to_rect(p, _aabb(o)) >= 0.35, "%s stand near %s" % [st["id"], o["id"]])


func test_spawn_clear():
	var p := Vector2(LabLayout.SPAWN.x, LabLayout.SPAWN.z)
	assert_true(p.x >= 0.35 and p.x <= LabLayout.ROOM_W - 0.35 and p.y >= 0.35 and p.y <= LabLayout.ROOM_D - 0.35, "spawn clear of walls")
	for o in LabLayout.STATIONS:
		assert_true(_dist_to_rect(p, _aabb(o)) >= 0.35, "spawn near %s" % o["id"])
