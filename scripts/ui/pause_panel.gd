class_name PausePanel extends VBoxContainer

func _init(ui) -> void:
	var mute := UiBits.button("", func():
		Game.save.set_settings({"muted": not Game.save.settings()["muted"]})
		Game.apply_audio_settings()
		_refresh_mute())
	mute.name = "Mute"
	add_child(mute)
	_refresh_mute()
	var volume_row := UiBits.row()
	volume_row.add_child(UiBits.text("Volume"))
	var volume := HSlider.new()
	volume.min_value = 0
	volume.max_value = 100
	volume.step = 1
	volume.value = round(Game.save.settings()["volume"] * 100)
	volume.custom_minimum_size.x = 260
	volume.tooltip_text = "Volume"
	volume.value_changed.connect(func(v):
		Game.save.set_settings({"volume": v / 100.0})
		Game.apply_audio_settings())
	volume_row.add_child(volume)
	add_child(volume_row)
	var actions := UiBits.row()
	actions.add_child(UiBits.button("Restart shift", func(): ui.confirm("Restart shift?", "Current progress and score will be discarded.", ui.restart_shift), "BtnDanger"))
	actions.add_child(UiBits.button("Quit to title", func(): ui.confirm("Quit to title?", "Current shift progress will be lost.", ui.quit_to_title), "BtnDanger"))
	add_child(actions)

func _refresh_mute() -> void:
	get_node("Mute").text = "Unmute" if Game.save.settings()["muted"] else "Mute"