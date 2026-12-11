class_name MicroscopeStation
extends StationBase

var panel
var _epoch := 0


func build_station() -> void:
	var dark := Color("132238")
	var light := Color("d9e2ec")
	add_box(Vector3(0.22, 0.04, 0.28), Vector3(0, 0.788, 0), light)
	add_box(Vector3(0.05, 0.29, 0.05), Vector3(0, 0.93, -0.08), light)
	add_box(Vector3(0.2, 0.025, 0.16), Vector3(0, 0.94, 0), dark)
	var tube := _cylinder(0.035, 0.23, Vector3(0, 1.105, -0.015), light)
	tube.rotation.x = deg_to_rad(30)
	var eyepiece := _cylinder(0.043, 0.055, Vector3(0, 1.21, 0.045), dark)
	eyepiece.rotation.x = deg_to_rad(30)
	_cylinder(0.018, 0.07, Vector3(0, 0.99, -0.025), dark)
	add_interactable("Review smear", Vector3(0, 0.768, 0), Vector3(0.3, 0.5, 0.3), interact)
	Game.shift_reset.connect(func() -> void:
		_epoch += 1
		panel = null
	)


func _cylinder(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	node.mesh = mesh
	node.material_override = material(color)
	node.position = pos
	add_child(node)
	return node


func interact(_player: Node = null) -> void:
	var engine = Game.engine
	var order = engine.get_snapshot()["activeOrder"]
	var state: Dictionary = {}
	if order != null:
		for test in order["testStates"]:
			if test["test"] == "CBC":
				state = test
	if not state.is_empty() and state["comment"] != null:
		Game.ui.toast("Smear reviewed. Comment added to the CBC report.", "info")
		return
	if order == null or order["id"] != "ORD-1001" or state.is_empty() or state["results"] == null or state["released"]:
		Game.ui.toast(Copy.STATION_COPY["microscope"] + " No slide is waiting for review.", "info")
		return
	var epoch := _epoch
	var order_id: String = order["id"]
	Game.player.focus_on(focus_transform(), func() -> void:
		var current = engine.get_snapshot()["activeOrder"]
		if epoch != _epoch or engine != Game.engine or current == null or current["id"] != order_id:
			return
		panel = load("res://scripts/ui/smear_panel.gd").new()
		panel.configure("CBC")
		panel.open()
	)
