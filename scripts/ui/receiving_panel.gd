class_name ReceivingPanel
extends VBoxContainer
## RECEIVING panel body — port of UIRoot.openReceiving (station copy + next rack).


func _init(next_label: String) -> void:
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(UiBits.text(Copy.STATION_COPY["receiving"]))
	if not next_label.is_empty():
		add_child(UiBits.text("Next rack: %s" % next_label, "Muted"))
