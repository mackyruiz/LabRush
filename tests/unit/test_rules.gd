extends GutTest
## Consumer assertions freshly ported from original tests/rules.test.ts.

func analyte(test: String, key: String) -> Dictionary:
	for item in TestDefs.TESTS[test]["analytes"]:
		if item["key"] == key:
			return item
	assert_true(false, "Missing analyte " + test + "." + key)
	return {}

func test_critical_potassium():
	assert_eq(Rules.flag_for(analyte("BMP", "K"), 6.4, "F"), "C")

func test_potassium_exclusive_boundary():
	assert_eq(Rules.flag_for(analyte("BMP", "K"), 6.1, "F"), "H")
	assert_eq(Rules.flag_for(analyte("BMP", "K"), 6.2, "F"), "C")

func test_inr_inclusive_boundary():
	assert_eq(Rules.flag_for(analyte("PT_INR", "INR"), 5.0, "M"), "C")
	assert_eq(Rules.flag_for(analyte("PT_INR", "INR"), 4.99, "M"), "H")

func test_hemoglobin_exclusive_boundary():
	assert_eq(Rules.flag_for(analyte("CBC", "Hgb"), 7.0, "F"), "L")
	assert_eq(Rules.flag_for(analyte("CBC", "Hgb"), 6.9, "F"), "C")

func test_platelets_and_wbc_inclusive_boundaries():
	assert_eq(Rules.flag_for(analyte("CBC", "PLT"), 20, "M"), "C")
	assert_eq(Rules.flag_for(analyte("CBC", "PLT"), 1000, "M"), "C")
	assert_eq(Rules.flag_for(analyte("CBC", "WBC"), 2.0, "M"), "C")
	assert_eq(Rules.flag_for(analyte("CBC", "WBC"), 40, "M"), "C")
	assert_eq(Rules.flag_for(analyte("CBC", "WBC"), 40.1, "M"), "C")

func test_normal_and_high_flags():
	assert_eq(Rules.flag_for(analyte("BMP", "Na"), 140, "F"), "")
	assert_eq(Rules.flag_for(analyte("BMP", "Glucose"), 238, "F"), "H")

func test_sex_specific_ranges():
	var hgb := analyte("CBC", "Hgb")
	assert_eq_deep(Rules.ref_for(hgb, "F"), {"low": 12, "high": 16})
	assert_eq_deep(Rules.ref_for(hgb, "M"), {"low": 13.5, "high": 17.5})

func test_shared_range():
	assert_eq_deep(Rules.ref_for(analyte("BMP", "K"), "F"), Rules.ref_for(analyte("BMP", "K"), "M"))

func test_tube_labels_and_colors():
	assert_eq(Rules.tube_label("GOLD_SST"), "Gold SST (serum)")
	assert_eq(Rules.tube_label("LAVENDER_EDTA"), "Lavender EDTA (whole blood)")
	assert_eq(Rules.tube_label("LIGHT_BLUE_CITRATE"), "Light blue citrate (plasma)")
	assert_eq(Rules.tube_color("GOLD_SST").to_html(false), "d9b44a")
	assert_eq(Rules.tube_color("LAVENDER_EDTA").to_html(false), "9b7fd4")
	assert_eq(Rules.tube_color("LIGHT_BLUE_CITRATE").to_html(false), "5cc8e8")

func test_analyzer_mapping():
	assert_eq(Rules.analyzer_for("BMP"), "CHEM")
	assert_eq(Rules.analyzer_for("CBC"), "HEMA")
	assert_eq(Rules.analyzer_for("PT_INR"), "COAG")

func test_order_of_draw():
	assert_eq_deep(Rules.correct_order_of_draw(["LAVENDER_EDTA", "GOLD_SST"]), ["GOLD_SST", "LAVENDER_EDTA"])
	assert_eq_deep(Rules.correct_order_of_draw(["LAVENDER_EDTA", "GOLD_SST", "LIGHT_BLUE_CITRATE"]), ["LIGHT_BLUE_CITRATE", "GOLD_SST", "LAVENDER_EDTA"])

func test_fmt_num():
	for pair in [[5.0, "5"], [140.0, "140"], [6.4, "6.4"], [-5.0, "-5"], [-6.4, "-6.4"]]:
		assert_eq(Rules.fmt_num(pair[0]), pair[1])

func test_station_for_analyzer():
	for pair in [["CHEM", "chem"], ["HEMA", "hema"], ["COAG", "coag"], ["unknown", ""]]:
		assert_eq(Rules.station_for_analyzer(pair[0]), pair[1])
