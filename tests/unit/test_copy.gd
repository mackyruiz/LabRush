extends GutTest

const STATIONS := ["receiving", "accession", "qc", "centrifuge", "aliquot", "chem", "hema", "coag", "fridge", "biohazard", "eyewash", "microscope", "report", "printer", "cls"]
const KINDS := ["qc", "receive", "accession", "reject", "centrifuge", "aliquot", "load", "run", "review", "release", "close", "complete"]

func test_station_copy_and_labels_cover_all_stations():
	assert_eq(Copy.STATION_COPY.size(), 15, "copySize")
	assert_eq(Copy.STATION_LABELS.size(), 15, "labelSize")
	for s in STATIONS:
		assert_true(Copy.STATION_COPY.has(s), "copy " + s)
		assert_true(Copy.STATION_LABELS.has(s), "label " + s)

func test_cls_hints_cover_all_objective_kinds():
	assert_eq(Copy.CLS_HINTS.size(), KINDS.size(), "hintSize")
	for k in KINDS:
		assert_true(Copy.CLS_HINTS.has(k), "hint " + k)
		assert_ne(Copy.CLS_HINTS[k], "", "hintText " + k)

func test_help_entries_non_empty():
	for k in ["qc", "accession", "centrifuge", "pipette"]:
		assert_true(Copy.HELP.has(k), "help " + k)
		assert_ne(Copy.HELP[k], "", "helpText " + k)

func test_misc_constants():
	assert_eq(Copy.SOURCES.size(), 5, "sources")
	assert_eq(Copy.JOURNAL_TABS.size(), 6, "tabs")
	assert_eq(Copy.LEARNED.size(), 5, "learned")
	assert_eq(Copy.TEST_LABEL["PT_INR"], "PT/INR", "ptlabel")
	assert_ne(Copy.INTRO_CONTROLS, "", "intro")
