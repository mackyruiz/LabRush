class_name ReportStation
extends StationBase

var panel
var _epoch := 0


func build_station() -> void:
	add_interactable("Report terminal", Vector3(0, 0.768, -0.15), Vector3(0.6, 0.55, 0.25), interact)
	Game.shift_reset.connect(func() -> void:
		_epoch += 1
		panel = null
	)


func interact(_player: Node = null) -> void:
	var engine = Game.engine
	var epoch := _epoch
	var order_id = engine.get_snapshot()["activeOrder"]
	if order_id != null:
		order_id = order_id["id"]
	Game.player.focus_on(focus_transform(), func() -> void:
		if epoch != _epoch or engine != Game.engine:
			return
		var current = engine.get_snapshot()["activeOrder"]
		if (current["id"] if current != null else null) != order_id:
			return
		panel = load("res://scripts/ui/report_panel.gd").new()
		panel.open(pc)
	)
