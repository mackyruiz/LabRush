class_name SettingsPanel extends VBoxContainer

var handle

func _init() -> void:
	add_child(UiBits.text("Audio settings are shared across shifts."))
	add_child(UiBits.button("Unmute" if Game.save.settings()["muted"] else "Mute", func():
		Game.save.set_settings({"muted": not Game.save.settings()["muted"]})
		Game.apply_audio_settings()
		Game.ui.close_panel(handle), "BtnPrimary"))