class_name Copy extends RefCounted
## Ported verbatim from LabRush UIRoot.ts / map.ts / QcScene.ts.

const STATION_COPY := {
	"receiving": "Samples arrive from the floors and clinics. Receive the next order to start the shift timer.",
	"accession": "Two identifiers, tube type, fill volume, order of draw. No relabeling — ever.",
	"qc": "Morning QC unlocks patient testing. Three analyzers, one shift.",
	"centrifuge": "Balance the rotor, pick the right preset, and let it finish.",
	"aliquot": "Pipette 500 µL into a sample cup for the analyzer.",
	"chem": "CHEM runs the BMP from a serum cup.",
	"hema": "HEMA runs the CBC from a lavender EDTA tube.",
	"coag": "COAG runs PT/INR from a citrate plasma cup.",
	"microscope": "RBC morphology review. The manual WBC differential is out of MLT scope.",
	"report": "Review flags, call criticals with read-back, release, close.",
	"cls": "Ask Maya Nguyen, CLS, for a hint or a scope call. No penalty.",
	"fridge": "Reagents: 2–8 °C. Do not store lunch next to the calibrators.",
	"biohazard": "Red bag, rigid sharps, and a lid that actually clicks.",
	"eyewash": "Fifteen minutes of irrigation, then report it. Always report it.",
	"printer": "The printer jams on Tuesdays. Today is Tuesday.",
}

const CLS_HINTS := {
	"qc": "CHEM and HEMA are in range. COAG will throw a 1_3s — flag it, repeat the control, then accept.",
	"receive": "Sign for the rack at receiving. The shift clock starts with the first order.",
	"accession": "Compare two identifiers. A DOB that does not match is a rejected tube, not a relabel.",
	"reject": "You can still recover: reject the mislabeled tube at report and request a recollect.",
	"centrifuge": "Balance the tube opposite its pair. Serum needs 3,000 rpm for 10 minutes; citrate needs 15.",
	"aliquot": "Fresh tip, first stop before you dip, tip just under the serum and clear of the gel, slow release. Dispense against the cup wall and blow out.",
	"load": "Load the cup or tube on the analyzer that matches the order, then run it.",
	"run": "QC must be green before any patient run. Press Run and let the analyzer finish.",
	"review": "Review every flag. A critical value is called before release, with read-back.",
	"release": "Release only after the critical is reported. If the specimen was rejected, request a recollect.",
	"close": "Close the order when every test is released or a recollect is requested.",
	"complete": "Shift done. Check the scorecard, then replay if you want the A.",
}

const SOURCES := [
	{"label": "NBME Laboratory Reference Values", "href": "https://www.nbme.org/sites/default/files/2025-03/NBME_Laboratory_Reference_Values.pdf"},
	{"label": "MedlinePlus — PT/INR", "href": "https://medlineplus.gov/ency/article/003652.htm"},
	{"label": "ARUP Critical Values List", "href": "https://www.aruplab.com/files/resources/testing/ARUP_Critical_Values.pdf"},
	{"label": "CLSI order of blood draw", "href": "https://clsi.org/resources/insights/order-of-blood-draw-tubes-and-additives"},
	{"label": "17 CCR §1030.6 — California MLT scope", "href": "https://www.law.cornell.edu/regulations/california/17-CCR-1030.6"},
]

const JOURNAL_TABS := [
	{"id": "tests", "label": "Tests", "entries": ["bmp", "cbc", "pt-inr"]},
	{"id": "order", "label": "Order of Draw", "entries": ["order-of-draw"]},
	{"id": "crit", "label": "Critical Values", "entries": ["critical-values"]},
	{"id": "law", "label": "CA Law", "entries": ["ca-law"]},
	{"id": "qc", "label": "QC & Errors", "entries": ["qc", "preanalytical", "pipetting"]},
	{"id": "sources", "label": "Sources", "entries": []},
]

const STATION_LABELS := {
	"receiving": "RECEIVING",
	"accession": "ACCESSION",
	"qc": "QC",
	"centrifuge": "CENTRIFUGE",
	"aliquot": "ALIQUOT",
	"chem": "CHEM",
	"hema": "HEMA",
	"coag": "COAG",
	"cls": "CLS DESK",
	"report": "REPORT",
	"microscope": "MICROSCOPE",
	"fridge": "FRIDGE",
	"biohazard": "BIOHAZARD",
	"eyewash": "EYEWASH",
	"printer": "PRINTER",
}

const TEST_LABEL := {"BMP": "BMP", "CBC": "CBC", "PT_INR": "PT/INR"}

const LEARNED := [
	"Preanalytical errors — a mismatched label, a short draw, a wrong tube — cannot be fixed at the analyzer.",
	"Critical potassium 6.4 mmol/L is called with two identifiers, value, limit, repeat, and read-back before release.",
	"A 1_3s QC violation rejects the run; repeat the control before any patient sample.",
	"The manual WBC differential is outside California MLT scope: escalate it to the CLS.",
	"A partial order can be released while the rejected test is recollected.",
]

const HELP := {
	"qc": "Tap a control point, then choose Accept or the rule it violates. COAG level 1 sits beyond 3 SD: flag 1_3s, repeat the control, then accept the repeat.",
	"accession": "Take a tube from the rack and set it on the scanner. Check identifiers, then accept or reject. Answer the order-of-draw question when it appears.",
	"centrifuge": "Place the sample tube and the balance tube in opposite rotor slots, pick the preset on the panel, then press START.",
	"pipette": "Dial 500 µL. Lower the pipette onto the tip box for a fresh tip. Hold the left button and drag down to the first stop above the serum, dip 1–2 cm under it, then ease the plunger up slowly. Touch the tip to the cup wall (Q/E tilt), press to the first stop, then hold Shift for the second stop. Right click over the tip waste ejects the tip.",
}

const INTRO_CONTROLS := "WASD to move, mouse to look. Click or E to pick up, place, and use. Q puts the held item back. J opens the journal, Esc pauses."

const PIPETTE_FLAGS := {
	"dial": "dial not at 500 µL", "second_stop": "aspirated from the second stop",
	"bubbles": "plunger released too fast", "snapped": "plunger snapped back",
	"tilted": "tilted while aspirating", "air": "tip left the serum and drew air",
	"deep": "tip too deep", "no_wall": "not touched off on the cup wall",
	"no_blowout": "no blow-out", "spilled": "dispensed outside the cup",
	"gel": "tip touched the gel", "reused": "used tip",
}
