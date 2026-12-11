class_name ClsPanel extends VBoxContainer

const SCOPE_REMINDER := "CA scope reminder: waived and moderate-complexity testing in chemistry, microbiology, diagnostic immunology, and hematology (coagulation and smear review other than manual WBC differentials). Competency is verified — you report your own results."

var _ui
var _engine
var _handle
var _closed := true
var _owns_pause := false

func open():
	if not _closed:
		return _handle
	_ui = Game.ui
	_engine = Game.engine
	_closed = false
	UiBits.clear(self)
	add_theme_constant_override("separation", 12)
	var snapshot: Dictionary = _engine.get_snapshot()
	var objective: Dictionary = snapshot.get("objective", {})
	add_child(UiBits.text("Ask Nguyen, CLS", "Heading"))
	add_child(UiBits.text(Copy.CLS_HINTS.get(objective.get("kind", ""), "Keep the rack moving.")))
	add_child(UiBits.text(SCOPE_REMINDER))
	_ui.pause_for_ui()
	_owns_pause = true
	_handle = _ui.open_panel("CLS desk", self, [UiBits.button("Thanks", close, "BtnPrimary")], {"full": true, "on_close": _on_close})
	return _handle

func close() -> void:
	if not _closed and Game.ui == _ui:
		_ui.close_panel(_handle)

func _on_close() -> void:
	if _closed:
		return
	_closed = true
	if _owns_pause:
		_owns_pause = false
		# A stale dialog must never resume the replacement shift's clock.
		if is_instance_valid(_ui) and Game.ui == _ui and Game.engine == _engine:
			_ui.resume_from_ui()
