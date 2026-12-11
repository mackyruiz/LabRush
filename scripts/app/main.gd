extends Node3D

var world: LabWorld
var player: Player
var ui: CanvasLayer

func _ready() -> void:
	var game := get_tree().root.get_node("Game")
	world = LabWorld.new()
	world.name = "LabWorld"
	player = Player.new()
	player.name = "Player"
	ui = load("res://scripts/ui/ui_root.gd").new()
	ui.name = "UIRoot"
	game.world = world
	game.player = player
	game.ui = ui
	add_child(world)
	add_child(player)
	player.teleport_to(LabLayout.SPAWN, LabLayout.SPAWN_YAW)
	add_child(ui)
	ui.show_title()
	var qa_requested := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-scenario="):
			qa_requested = true
		elif arg.begins_with("--qa-telemetry="):
			add_child(Telemetry.new(arg.trim_prefix("--qa-telemetry=")))
	if qa_requested:
		var qa: Node = load("res://scripts/app/qa.gd").new()
		qa.name = "Qa"
		add_child(qa)

func _exit_tree() -> void:
	var game := get_tree().root.get_node_or_null("Game")
	if game != null and game.world == world:
		game.world = null
		game.player = null
		game.ui = null