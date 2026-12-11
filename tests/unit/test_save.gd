extends GutTest
## Consumer cases ported from tests/save.test.ts using Godot file storage.

var _paths: Array[String] = []

func best(overall: float) -> Dictionary:
	return {
		"overall": overall, "grade": "A" if overall >= 90 else "B",
		"accuracy": 100.0, "tat": 90.0, "integrity": 100.0,
		"at": "2026-01-01T00:00:00.000Z",
	}

func case_path(name: String) -> String:
	var path := "user://test_save_" + name + ".json"
	cleanup(path)
	_paths.append(path)
	return path

func cleanup(path: String) -> void:
	for candidate in [path, path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)

func after_each():
	for path in _paths:
		cleanup(path)
	_paths.clear()

func write_raw(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file)
	if file != null:
		file.store_string(text)
		file.close()

func test_starts_from_defaults_when_empty():
	var store := SaveStore.new(case_path("defaults"))
	var data := store.get_data()
	assert_null(data["best"])
	assert_eq_deep(data["journal"], [])
	assert_eq_deep(data["settings"], {"muted": false, "volume": 0.6})
	assert_eq(data["quizBest"], 0)
	assert_eq_deep(data["seen"], {})

func test_persists_meta_progress_to_file():
	var path := case_path("persist")
	var store := SaveStore.new(path)
	assert_true(store.set_best(best(88)))
	store.unlock_journal(["qc", "bmp"])
	store.unlock_journal(["bmp", "cbc"])
	store.set_quiz_best(3)
	store.set_settings({"muted": true})
	store.mark_seen("tutorial-qc")
	var reloaded := SaveStore.new(path)
	assert_eq(reloaded.get_data()["best"]["overall"], 88.0)
	assert_eq_deep(reloaded.journal(), ["qc", "bmp", "cbc"])
	assert_eq(reloaded.quiz_best(), 3)
	assert_true(reloaded.settings()["muted"])
	assert_true(reloaded.seen("tutorial-qc"))
	assert_true(FileAccess.file_exists(path))

func test_never_lowers_a_best_score():
	var store := SaveStore.new(case_path("best"))
	store.set_best(best(92))
	assert_false(store.set_best(best(75)))
	assert_false(store.set_best(best(92)))
	assert_eq(store.get_data()["best"]["overall"], 92.0)

func test_falls_back_quietly_on_corrupt_json():
	var path := case_path("corrupt")
	write_raw(path, "{not json")
	var store := SaveStore.new(path)
	assert_null(store.get_data()["best"])
	assert_eq_deep(store.journal(), [])

func test_survives_storage_denial_without_throwing():
	var store := SaveStore.new("user://no_such_dir_lr/save.json")
	assert_true(store.set_best(best(90)))
	store.unlock_journal(["qc"])
	assert_false(store.settings()["muted"])
	assert_eq_deep(store.journal(), ["qc"])

func test_clamps_quiz_best_between_0_and_4():
	var store := SaveStore.new(case_path("quiz"))
	store.set_quiz_best(9)
	assert_eq(store.quiz_best(), 4)
	store.set_quiz_best(-3)
	assert_eq(store.quiz_best(), 4)

func test_floors_fractional_quiz_scores_before_comparing():
	var store := SaveStore.new(case_path("fractional"))
	store.set_quiz_best(2.9)
	assert_eq(store.quiz_best(), 2)
	store.set_quiz_best(2.1)
	assert_eq(store.quiz_best(), 2)

func test_coerces_untrusted_save_fields_like_original():
	var path := case_path("coerce")
	write_raw(path, JSON.stringify({
		"best": {"overall": 88, "grade": "invalid", "accuracy": "bad", "tat": false, "integrity": {}, "at": 123},
		"journal": ["qc", 1, null, "qc"],
		"quizBest": 3.9,
		"settings": {"muted": 1, "volume": 2},
		"seen": {"yes": true, "no": false, "numeric": 1},
	}))
	var store := SaveStore.new(path)
	assert_eq_deep(store.get_data()["best"], {
		"overall": 88.0, "grade": "D", "accuracy": 0, "tat": 0, "integrity": 0, "at": "",
	})
	assert_eq_deep(store.journal(), ["qc", "qc"])
	assert_eq(store.quiz_best(), 3)
	assert_eq_deep(store.settings(), {"muted": false, "volume": 1.0})
	assert_true(store.seen("yes"))
	assert_false(store.seen("numeric"))
	assert_false(store.seen("no"))

func test_missing_or_nonrecord_best_and_nonrecord_root_use_defaults():
	var path := case_path("nonrecord")
	for raw in [{}, {"best": null}, {"best": []}, {"best": "invalid"}, [], null]:
		write_raw(path, JSON.stringify(raw))
		assert_eq_deep(SaveStore.new(path).get_data(), SaveStore.DEFAULTS)

func test_returns_independent_copies_and_merges_settings():
	var store := SaveStore.new(case_path("copies"))
	var score := best(90)
	store.set_best(score)
	score["overall"] = 1
	store.unlock_journal(["qc"])
	var data := store.get_data()
	data["best"]["overall"] = 2
	data["journal"].append("bmp")
	data["settings"]["volume"] = 0
	var journal := store.journal()
	journal.clear()
	var settings := store.settings()
	settings["muted"] = true
	assert_eq(store.get_data()["best"]["overall"], 90.0)
	assert_eq_deep(store.journal(), ["qc"])
	assert_eq_deep(store.settings(), {"muted": false, "volume": 0.6})
	store.set_settings({"muted": true})
	assert_eq_deep(store.settings(), {"muted": true, "volume": 0.6})
