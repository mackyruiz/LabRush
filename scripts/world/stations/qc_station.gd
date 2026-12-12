class_name QcStation
extends StationBase

var panel
var qc_state: Dictionary = {}
var _epoch := 0
var _handle


func build_station() -> void:
	add_interactable("QC terminal", Vector3(0, 0.9, -0.2), Vector3(0.6, 0.55, 0.25), interact)
	Game.shift_reset.connect(_reset_shift)


func interact(_player: Node = null) -> void:
	if Game.engine.get_snapshot()["qcComplete"]:
		Game.ui.toast("QC is complete. Patient testing is unlocked.", "info")
		return
	var engine = Game.engine
	var epoch := _epoch
	Game.player.focus_on(focus_transform(), func() -> void:
		if epoch != _epoch or engine != Game.engine:
			return
		_show_panel()
	)


func _show_panel() -> void:
	var script = load("res://scripts/ui/qc_panel.gd")
	if qc_state.is_empty():
		qc_state = script.fresh_state()
	panel = script.new()
	panel.configure(qc_state)
	var engine = Game.engine
	var epoch := _epoch
	_handle = Game.ui.open_panel("Morning QC", panel, [UiBits.button("Close", _close_panel)], {"full": true, "pc": pc, "on_close": panel.mark_closed})
	panel.completed.connect(func(result: Dictionary) -> void:
		if epoch != _epoch or engine != Game.engine:
			return
		engine.complete_qc(result)
		Game.ui.toast("QC accepted. Patient testing unlocked.", "success")
		Game.ui.close_panel(_handle)
	)


func _close_panel() -> void:
	Game.ui.close_panel(_handle)


func _reset_shift() -> void:
	_epoch += 1
	qc_state = {}
	panel = null
