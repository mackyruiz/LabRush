extends GutTest
## Ported directly from tests/content.test.ts.

func shift_copy() -> Dictionary:
	return Shift01.SHIFT.duplicate(true)

func test_passes_validation():
	assert_eq(ContentValidator.validate_shift(Shift01.SHIFT, TestDefs.TESTS), "")

func test_has_three_orders_with_the_required_cases():
	var orders: Array = Shift01.SHIFT["orders"]
	var names := []
	for order: Dictionary in orders:
		names.append(order["patient"]["name"])
	assert_eq_deep(names, ["Rosa Delgado", "Marcus Lee", "Aisha Patel"])
	var third: Dictionary = orders[2]
	var mismatch: Dictionary = {}
	for specimen: Dictionary in third["specimens"]:
		if specimen["test"] == "BMP":
			mismatch = specimen
			break
	assert_false(mismatch.is_empty())
	assert_eq(mismatch["label"]["dob"], "1998-04-12")
	assert_eq(third["patient"]["dob"], "1997-04-12")
	assert_eq(mismatch["labelMismatch"], true)

func test_rejects_an_unknown_test():
	var shift := shift_copy()
	shift["orders"][0]["tests"].append("LIPID")
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("no definition"))

func test_rejects_a_specimen_tube_that_does_not_match_its_test():
	var shift := shift_copy()
	shift["orders"][0]["specimens"][0]["tube"] = "LAVENDER_EDTA"
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("tube does not match"))

func test_rejects_missing_results_when_the_specimen_is_not_an_expected_rejection():
	var shift := shift_copy()
	shift["orders"][0]["results"].erase("BMP")
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("has no results"))

func test_rejects_an_unknown_analyte():
	var shift := shift_copy()
	shift["orders"][0]["results"]["BMP"] = {"K": 6.4, "Mystery": 1}
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("unknown analyte"))

func test_rejects_a_non_finite_result():
	var shift := shift_copy()
	shift["orders"][0]["results"]["BMP"] = {"K": NAN}
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("not finite"))

func test_rejects_a_mismatch_flag_on_an_identical_label():
	var shift := shift_copy()
	shift["orders"][0]["specimens"][0]["labelMismatch"] = true
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("flagged as a mismatch but the label matches"))

func test_rejects_a_differing_label_that_is_not_flagged():
	var shift := shift_copy()
	shift["orders"][2]["specimens"][1]["labelMismatch"] = false
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("not flagged"))

func test_rejects_inverted_reference_ranges():
	var shift := shift_copy()
	shift["orders"][0]["results"]["BMP"] = Shift01.SHIFT["orders"][0]["results"]["BMP"].duplicate()
	var tests: Dictionary = TestDefs.TESTS.duplicate(true)
	tests["BMP"]["analytes"][0]["ref"] = {"low": 150, "high": 100}
	assert_true(ContentValidator.validate_shift(shift, tests).contains("reference low must be below high"))

func test_rejects_a_qc_failure_without_a_repeat():
	var shift := shift_copy()
	shift["qc"][2].erase("repeat")
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("no repeat"))

func test_rejects_duplicate_qc_analyzers():
	var shift := shift_copy()
	shift["qc"].append({"analyzer": "CHEM", "levels": [{"level": 1, "sd": 0}]})
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("duplicated"))

func test_rejects_a_quiz_question_without_exactly_one_correct_option():
	var shift := shift_copy()
	shift["quiz"][0]["options"][1]["correct"] = true
	assert_true(ContentValidator.validate_shift(shift, TestDefs.TESTS).contains("exactly one correct"))
