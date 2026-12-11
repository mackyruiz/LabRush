class_name Rules extends RefCounted
## Fresh port of LabRush src/game/rules.ts. Normal flags use "" instead of null.

const ANALYZER_BY_TEST := {"BMP": "CHEM", "CBC": "HEMA", "PT_INR": "COAG"}
const TUBE_ORDER := {"LIGHT_BLUE_CITRATE": 0, "GOLD_SST": 1, "LAVENDER_EDTA": 2}

static func ref_for(analyte: Dictionary, sex: String) -> Dictionary:
	var ref: Dictionary = analyte["ref"]
	if ref.has("female"):
		return ref["female"] if sex == "F" else ref["male"]
	return ref

static func flag_for(analyte: Dictionary, value: float, sex: String) -> String:
	if analyte.has("criticalLow"):
		var low: float = analyte["criticalLow"]
		var critical := value <= low if analyte.get("criticalLowInclusive", false) else value < low
		if critical:
			return "C"
	if analyte.has("criticalHigh"):
		var high: float = analyte["criticalHigh"]
		var critical := value >= high if analyte.get("criticalHighInclusive", false) else value > high
		if critical:
			return "C"
	var ref := ref_for(analyte, sex)
	if value < ref["low"]:
		return "L"
	if value > ref["high"]:
		return "H"
	return ""

static func tube_label(tube: String) -> String:
	match tube:
		"GOLD_SST": return "Gold SST (serum)"
		"LAVENDER_EDTA": return "Lavender EDTA (whole blood)"
		"LIGHT_BLUE_CITRATE": return "Light blue citrate (plasma)"
	return ""

static func tube_short(tube: String) -> String:
	match tube:
		"GOLD_SST": return "gold SST"
		"LAVENDER_EDTA": return "lavender EDTA"
		"LIGHT_BLUE_CITRATE": return "light blue citrate"
	return ""

static func tube_color(tube: String) -> Color:
	match tube:
		"GOLD_SST": return Color8(0xd9, 0xb4, 0x4a)
		"LAVENDER_EDTA": return Color8(0x9b, 0x7f, 0xd4)
		"LIGHT_BLUE_CITRATE": return Color8(0x5c, 0xc8, 0xe8)
	return Color.BLACK

static func tube_css_color(tube: String) -> String:
	return "#" + tube_color(tube).to_html(false)

static func analyzer_for(test: String) -> String:
	return ANALYZER_BY_TEST[test]

static func analyzer_label(id: String) -> String:
	return id

static func correct_order_of_draw(tubes: Array) -> Array:
	var ordered := tubes.duplicate()
	ordered.sort_custom(func(a, b): return TUBE_ORDER[a] < TUBE_ORDER[b])
	return ordered

static func fmt_num(v) -> String:
	return String.num(float(v)).trim_suffix(".0")

static func station_for_analyzer(id: String) -> String:
	match id:
		"CHEM": return "chem"
		"HEMA": return "hema"
		"COAG": return "coag"
	return ""
