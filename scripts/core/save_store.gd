extends RefCounted
class_name SaveStore
## File-backed port of src/game/state/SaveStore.ts.
## Meta-progress only; unavailable storage never prevents in-memory progress.

const SAVE_KEY := "user://labrush_fp_save.json"
const BEST_KEY := "best"
const JOURNAL_KEY := "journal"
const QUIZ_BEST_KEY := "quizBest"
const SETTINGS_KEY := "settings"
const SEEN_KEY := "seen"
const DEFAULTS := {
	"best": null,
	"journal": [],
	"quizBest": 0,
	"settings": {"muted": false, "volume": 0.6},
	"seen": {},
}

var _path: String
var _data: Dictionary

func _init(path: String = SAVE_KEY) -> void:
	_path = path
	_data = _read()

static func _is_num(value: Variant) -> bool:
	return value is int or value is float

static func _coerce(raw: Variant) -> Dictionary:
	var data := DEFAULTS.duplicate(true)
	if not raw is Dictionary:
		return data
	var best = raw.get("best")
	if best is Dictionary:
		var overall = best.get("overall")
		if _is_num(overall) and is_finite(float(overall)):
			var grade = best.get("grade")
			data["best"] = {
				"overall": overall,
				"grade": grade if grade in ["A", "B", "C", "D"] else "D",
				"accuracy": best["accuracy"] if _is_num(best.get("accuracy")) else 0,
				"tat": best["tat"] if _is_num(best.get("tat")) else 0,
				"integrity": best["integrity"] if _is_num(best.get("integrity")) else 0,
				"at": best["at"] if best.get("at") is String else "",
			}
	var journal_raw = raw.get("journal")
	if journal_raw is Array:
		for id in journal_raw:
			if id is String:
				data["journal"].append(id)
	var quiz = raw.get("quizBest")
	if _is_num(quiz) and is_finite(float(quiz)):
		data["quizBest"] = int(clampf(floor(float(quiz)), 0.0, 4.0))
	var settings_raw = raw.get("settings")
	if settings_raw is Dictionary:
		var muted = settings_raw.get("muted")
		data["settings"]["muted"] = muted is bool and muted
		var volume = settings_raw.get("volume")
		data["settings"]["volume"] = clampf(float(volume), 0.0, 1.0) if _is_num(volume) and is_finite(float(volume)) else 0.6
	var seen_raw = raw.get("seen")
	if seen_raw is Dictionary:
		for flag in seen_raw:
			if seen_raw[flag] is bool and seen_raw[flag]:
				data["seen"][flag] = true
	return data

func _read() -> Dictionary:
	if not FileAccess.file_exists(_path):
		return DEFAULTS.duplicate(true)
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return DEFAULTS.duplicate(true)
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return DEFAULTS.duplicate(true)
	return _coerce(json.data)

func _write() -> void:
	var temporary := _path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_data))
	file.close()
	if DirAccess.rename_absolute(temporary, _path) != OK:
		DirAccess.remove_absolute(temporary)

func get_data() -> Dictionary:
	return _data.duplicate(true)

func set_best(score: Dictionary) -> bool:
	var previous = _data["best"]
	var improved: bool = previous == null or score["overall"] > previous["overall"]
	if improved:
		_data["best"] = score.duplicate(true)
		_write()
	return improved

func unlock_journal(ids: Array) -> void:
	var changed := false
	for id in ids:
		if not _data["journal"].has(id):
			_data["journal"].append(id)
			changed = true
	if changed:
		_write()

func journal() -> Array:
	return _data["journal"].duplicate()

func set_quiz_best(correct: float) -> void:
	var clamped := clampf(floor(correct), 0.0, 4.0)
	if clamped > _data["quizBest"]:
		_data["quizBest"] = clamped
		_write()

func quiz_best() -> int:
	return int(_data["quizBest"])

func set_settings(patch: Dictionary) -> void:
	var merged: Dictionary = _data["settings"].duplicate()
	merged.merge(patch, true)
	_data["settings"] = merged
	_write()

func settings() -> Dictionary:
	return _data["settings"].duplicate()

func mark_seen(flag: String) -> void:
	if not _data["seen"].get(flag, false):
		_data["seen"][flag] = true
		_write()

func seen(flag: String) -> bool:
	return _data["seen"].get(flag, false) == true