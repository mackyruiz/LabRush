class_name PcScreenInput
extends Control
## Full-window transparent mouse catcher for one panel on a PC screen. It maps clicks on the
## monitor, as seen from the zoomed camera, into the PC's SubViewport; a left click beside the
## monitor steps away like the old backdrop click did.

var _pc: LabPc
var _handle


func _init(pc: LabPc, handle) -> void:
	_pc = pc
	_handle = handle
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var at: Variant = _pc.to_viewport(event.global_position, get_viewport().get_camera_3d())
	if at == null:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _handle.dismissible:
			Game.ui.close_panel(_handle)
		accept_event()
		return
	var forwarded: InputEvent = event.duplicate()
	forwarded.position = at
	forwarded.global_position = at
	_pc.viewport.push_input(forwarded, true)
	accept_event()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or Game.ui.top_panel() != _handle:
		return
	if event.is_action("pause") or event.is_action("journal") or event.is_action("help"):
		return
	_pc.viewport.push_input(event)
	if _pc.viewport.is_input_handled():
		get_viewport().set_input_as_handled()
