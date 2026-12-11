class_name Interactable
extends StaticBody3D

var label: String = ""
var on_interact: Callable
var prompt_fn: Callable

func _init() -> void:
	collision_layer = 2
	collision_mask = 0

func interact(player: Node) -> void:
	if on_interact.is_valid():
		on_interact.call(player)

func get_prompt(_player: Node) -> String:
	if prompt_fn.is_valid():
		return prompt_fn.call()
	return "E  Use %s" % label

## Hover feedback hook; slots override it to brighten their footprint plate.
func set_highlight(_on: bool) -> void:
	pass
