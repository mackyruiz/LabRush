extends GutTest

var _count := 0
var _last_snapshot: Dictionary
var game: Node


func before_each() -> void:
	game = get_tree().root.get_node("Game")


func _count_change(snapshot) -> void:
	_count += 1
	_last_snapshot = snapshot


func test_new_shift_replaces_engine_and_emits() -> void:
	var old = game.engine
	watch_signals(game)
	game.new_shift()
	assert_ne(game.engine, old)
	assert_signal_emitted(game, "shift_reset")


func test_engine_changes_relay() -> void:
	game.new_shift()
	game.engine_changed.connect(_count_change)
	_count = 0
	game.engine.start_shift()
	game.engine_changed.disconnect(_count_change)
	assert_eq(_count, 1)
	assert_eq(_last_snapshot["status"], "qc")
