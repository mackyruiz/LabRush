extends Node
## Global game state: save, shift engine, audio and focus handling.

signal engine_changed(snapshot)
signal shift_reset

const STREAMS := {
	"click": preload("res://assets/audio/click.ogg"),
	"close": preload("res://assets/audio/close.ogg"),
	"confirm": preload("res://assets/audio/confirm.ogg"),
	"door": preload("res://assets/audio/door.ogg"),
	"error": preload("res://assets/audio/error.ogg"),
	"footstep00": preload("res://assets/audio/footstep00.ogg"),
	"footstep01": preload("res://assets/audio/footstep01.ogg"),
	"footstep02": preload("res://assets/audio/footstep02.ogg"),
	"footstep03": preload("res://assets/audio/footstep03.ogg"),
	"glass": preload("res://assets/audio/glass.ogg"),
	"glass2": preload("res://assets/audio/glass2.ogg"),
	"open": preload("res://assets/audio/open.ogg"),
	"run": preload("res://assets/audio/run.ogg"),
	"scan": preload("res://assets/audio/scan.ogg"),
	"switch": preload("res://assets/audio/switch.ogg"),
}
const POOL_SIZE := 6
const QUIT_DRAIN_SEC := 0.3

var save: SaveStore
var engine: ShiftEngine
var world
var ui
var player
var env_paused := false
## The mouse pointer (capture for mouse look, release for panels); tests substitute a fake.
var pointer := PointerLock.new()

var _pool: Array[AudioStreamPlayer] = []
var _quitting := false


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	save = SaveStore.new()
	var err := ContentValidator.validate_shift(Shift01.SHIFT, TestDefs.TESTS)
	if err != "":
		push_error("Content validation failed: " + err)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_pool.append(p)
	apply_audio_settings()
	new_shift()


func new_shift() -> void:
	if engine != null and engine.changed.is_connected(_on_engine_changed):
		engine.changed.disconnect(_on_engine_changed)
	engine = ShiftEngine.new(Shift01.SHIFT, TestDefs.TESTS, {"save": save})
	engine.changed.connect(_on_engine_changed)
	shift_reset.emit()


func _on_engine_changed(snapshot) -> void:
	engine_changed.emit(snapshot)


func sfx(key: String, volume := 0.45) -> void:
	var stream = STREAMS.get(key)
	if stream == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = stream
			p.volume_db = linear_to_db(volume)
			p.play()
			return


func apply_audio_settings() -> void:
	var s: Dictionary = save.settings()
	AudioServer.set_bus_mute(0, bool(s.get("muted", false)))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(float(s.get("volume", 1.0)), 0.0001)))

## Stops every pooled player, then gives the audio mixer thread a moment to
## release its playbacks before quitting; quitting mid-sound leaks them at exit.
func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	for p in _pool:
		p.stop()
		p.stream = null
	if OS.has_feature("web"):
		return
	await get_tree().create_timer(QUIT_DRAIN_SEC, true).timeout
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()
		return
	if engine == null:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		engine.pause_timer()
		env_paused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and env_paused:
		env_paused = false
		if ui == null or int(ui.get("ui_pause_count")) == 0:
			engine.resume_timer()
			if ui != null and ui.has_method("toast"):
				ui.toast("Shift timer resumed.", "info")
