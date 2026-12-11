extends GutTest
## Consumer cases ported from tests/scoring.test.ts.

func test_scores_fast_orders_at_100_and_the_limit_at_0():
	assert_eq(Scoring.tat_score(240, 240, 480), 100)
	assert_eq(Scoring.tat_score(300, 240, 480), 75)
	assert_eq(Scoring.tat_score(480, 240, 480), 0)
	assert_eq(Scoring.tat_score(0, 240, 480), 100)
	assert_eq(Scoring.tat_score(600, 240, 480), 0)

func test_maps_overall_scores_to_grades():
	assert_eq(Scoring.grade_for(95), "A")
	assert_eq(Scoring.grade_for(90), "A")
	assert_eq(Scoring.grade_for(89.9), "B")
	assert_eq(Scoring.grade_for(80), "B")
	assert_eq(Scoring.grade_for(70), "C")
	assert_eq(Scoring.grade_for(69.9), "D")

func test_maps_metric_scores_to_stars():
	assert_eq(Scoring.stars_for(90), 3)
	assert_eq(Scoring.stars_for(89), 2)
	assert_eq(Scoring.stars_for(75), 2)
	assert_eq(Scoring.stars_for(74), 1)

func test_weights_accuracy_tat_and_integrity():
	assert_eq_deep(
		Scoring.metrics_from([{"accuracy": 10, "integrity": 0}], [100]),
		{"accuracy": 90.0, "integrity": 100.0, "tat": 100.0, "overall": 95.0}
	)

func test_clamps_penalties_and_defaults_tat_before_any_close():
	var metrics := Scoring.metrics_from([
		{"accuracy": 80, "integrity": 30},
		{"accuracy": 80, "integrity": 30},
	], [])
	assert_eq(metrics["accuracy"], 0.0)
	assert_eq(metrics["integrity"], 40.0)
	assert_eq(metrics["tat"], 100.0)
	assert_eq(metrics["overall"], 38.0)

func test_averages_closed_order_tat_scores():
	assert_eq(Scoring.metrics_from([], [100, 50])["tat"], 75.0)

func test_nonfinite_elapsed_time_scores_zero():
	assert_eq(Scoring.tat_score(INF), 0)
	assert_eq(Scoring.tat_score(-INF), 0)
	assert_eq(Scoring.tat_score(NAN), 0)

func test_rounds_tat_like_javascript_and_clamps_metrics():
	assert_eq(Scoring.tat_score(1, 0, 200), 100)
	assert_eq(Scoring.metrics_from([], [74, 75])["tat"], 75.0)
	assert_eq(Scoring.metrics_from([], [-10])["tat"], 0.0)
	assert_eq(Scoring.metrics_from([], [110])["tat"], 100.0)
