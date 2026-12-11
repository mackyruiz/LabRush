class_name FlavorStation
extends StationBase

var _door: Node3D
var _door_closed_y := 0.0
var _door_open := false
var _door_tween: Tween

func build_station() -> void:
	match station_id:
		"fridge":
			_door = props["kitchenFridgeLarge"].find_child("doorRight", true, false)
			assert(_door != null, "Fridge model must contain doorRight")
			_door_closed_y = _door.rotation.y
			add_interactable("fridge", Vector3(0, 0, 0.4), Vector3(1.6, 1.9, 0.16), interact)
		"biohazard":
			add_interactable("biohazard bin", Vector3(0, 0, 0.25), Vector3(0.5, 0.75, 0.16), interact)
		"eyewash":
			add_interactable("eyewash", Vector3(0, 0, 0.5), Vector3(0.86, 1.0, 0.16), interact)
	Game.shift_reset.connect(reset_order)

func interact(_player: Node = null) -> void:
	Game.ui.toast(Copy.STATION_COPY[station_id], "info", 3500)
	if station_id != "fridge":
		return
	_door_open = not _door_open
	if _door_tween != null:
		_door_tween.kill()
	_door_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_door_tween.tween_property(_door, "rotation:y", _door_closed_y - deg_to_rad(100) if _door_open else _door_closed_y, 0.3)
	Game.sfx("open" if _door_open else "close")

func reset_order() -> void:
	if _door_tween != null:
		_door_tween.kill()
		_door_tween = null
	_door_open = false
	if is_instance_valid(_door):
		_door.rotation.y = _door_closed_y
