extends RefCounted
class_name Scoring
## Ported from LabRush src/game/state/Scoring.ts.

const PENALTIES := {
	"wrong_order_of_draw": {"accuracy": 10, "integrity": 0, "message": "Wrong order of draw. CLSI order is citrate, then serum, then EDTA."},
	"unbalanced_rotor": {"accuracy": 10, "integrity": 0, "message": "Centrifuge rotor was unbalanced. Tubes must sit opposite each other."},
	"wrong_spin_preset": {"accuracy": 10, "integrity": 0, "message": "Wrong spin preset for the tube type."},
	"pipette_miss_small": {"accuracy": 5, "integrity": 0, "message": "Aliquot volume was off by 25–50 µL.", "maxPerOrder": 3},
	"pipette_miss_large": {"accuracy": 8, "integrity": 0, "message": "Aliquot was off by more than 50 µL and the cup was rejected.", "maxPerOrder": 3},
	"aliquot_contaminated": {"accuracy": 0, "integrity": 10, "message": "Contaminated aliquot: the tip touched the gel or was reused, and the cup was discarded.", "maxPerOrder": 3},
	"accept_failed_qc": {"accuracy": 25, "integrity": 0, "message": "Accepted a control that violated 1_3s. Patient results from that run are invalid."},
	"false_qc_flag": {"accuracy": 10, "integrity": 0, "message": "Flagged a control point that was within limits."},
	"wrong_callback_step": {"accuracy": 10, "integrity": 0, "message": "A critical-value callback step was incomplete.", "maxPerOrder": 3},
	"out_of_scope_diff": {"accuracy": 15, "integrity": 0, "message": "Attempted a manual WBC differential, which is outside California MLT scope."},
	"accept_label_mismatch": {"accuracy": 0, "integrity": 30, "message": "Accepted a specimen whose label did not match the requisition."},
	"reject_valid_specimen": {"accuracy": 0, "integrity": 15, "message": "Rejected a specimen that was correctly labeled and adequately filled."},
}

## 100 through good_sec, linear to zero at bad_sec.
static func tat_score(elapsed_sec: float, good_sec: float = 240.0, bad_sec: float = 480.0) -> int:
	if not is_finite(elapsed_sec):
		return 0
	if elapsed_sec <= good_sec:
		return 100
	if elapsed_sec >= bad_sec:
		return 0
	return int(floor(((bad_sec - elapsed_sec) / (bad_sec - good_sec)) * 100.0 + 0.5))

static func grade_for(overall: float) -> String:
	if overall >= 90:
		return "A"
	if overall >= 80:
		return "B"
	if overall >= 70:
		return "C"
	return "D"

static func stars_for(score: float) -> int:
	if score >= 90:
		return 3
	if score >= 75:
		return 2
	return 1

static func metrics_from(penalties: Array, closed_tat_scores: Array) -> Dictionary:
	var accuracy_penalty := 0.0
	var integrity_penalty := 0.0
	for penalty in penalties:
		accuracy_penalty += penalty["accuracy"]
		integrity_penalty += penalty["integrity"]
	var accuracy := clampf(100.0 - accuracy_penalty, 0.0, 100.0)
	var integrity := clampf(100.0 - integrity_penalty, 0.0, 100.0)
	var tat := 100.0
	if not closed_tat_scores.is_empty():
		var total := 0.0
		for score in closed_tat_scores:
			total += score
		tat = clampf(floor(total / closed_tat_scores.size() + 0.5), 0.0, 100.0)
	var overall: float = floor((0.5 * accuracy + 0.3 * tat + 0.2 * integrity) * 10.0 + 0.5) / 10.0
	return {"accuracy": accuracy, "integrity": integrity, "tat": tat, "overall": overall}
