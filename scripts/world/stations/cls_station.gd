class_name ClsStation
extends StationBase

var panel
var _epoch := 0


func build_station() -> void:
	var coat := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.25
	capsule.height = 1.6
	coat.mesh = capsule
	coat.position = Vector3(0, 0.8, -0.75)
	coat.material_override = material(Color("f4f7fb"))
	add_child(coat)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.12
	sphere.height = 0.24
	head.mesh = sphere
	head.position = Vector3(0, 1.72, -0.75)
	head.material_override = material(Color("c68a5e"))
	add_child(head)
	add_label("Nguyen, CLS", Vector3(0, 2.0, -0.75), 30, 0.003)
	add_interactable("Ask Nguyen, CLS", Vector3(0, 0, -0.75), Vector3(0.5, 1.85, 0.5), interact)
	Game.shift_reset.connect(func() -> void:
		_epoch += 1
		panel = null
	)


func interact(_player: Node = null) -> void:
	var engine = Game.engine
	var epoch := _epoch
	Game.player.focus_on(focus_transform(), func() -> void:
		if epoch != _epoch or engine != Game.engine:
			return
		panel = load("res://scripts/ui/cls_panel.gd").new()
		panel.open()
	)
