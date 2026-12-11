class_name TestDefs extends RefCounted
## Generated directly from original LabRush src/game/content/tests.ts.

const TESTS := {
	"BMP": {
		"code": "BMP",
		"name": "Basic Metabolic Panel",
		"tube": "GOLD_SST",
		"analyzer": "CHEM",
		"centrifuge": true,
		"centrifugeMinutes": 10,
		"aliquot": true,
		"minFillMl": 3,
		"analytes": [
			{
				"key": "Na",
				"name": "Sodium",
				"unit": "mmol/L",
				"ref": {
					"low": 136,
					"high": 146
				},
				"criticalLow": 120,
				"criticalHigh": 160
			},
			{
				"key": "K",
				"name": "Potassium",
				"unit": "mmol/L",
				"ref": {
					"low": 3.5,
					"high": 5
				},
				"criticalLow": 3,
				"criticalHigh": 6.1
			},
			{
				"key": "Cl",
				"name": "Chloride",
				"unit": "mmol/L",
				"ref": {
					"low": 95,
					"high": 105
				}
			},
			{
				"key": "CO2",
				"name": "Carbon dioxide",
				"unit": "mmol/L",
				"ref": {
					"low": 22,
					"high": 28
				},
				"criticalLow": 10,
				"criticalHigh": 40
			},
			{
				"key": "BUN",
				"name": "Blood urea nitrogen",
				"unit": "mg/dL",
				"ref": {
					"low": 7,
					"high": 18
				}
			},
			{
				"key": "Creatinine",
				"name": "Creatinine",
				"unit": "mg/dL",
				"ref": {
					"low": 0.6,
					"high": 1.2
				}
			},
			{
				"key": "Glucose",
				"name": "Glucose, random",
				"unit": "mg/dL",
				"ref": {
					"low": 70,
					"high": 140
				},
				"criticalLow": 55,
				"criticalHigh": 450,
				"note": "Fasting reference is 70–100 mg/dL."
			}
		]
	},
	"CBC": {
		"code": "CBC",
		"name": "Complete Blood Count",
		"tube": "LAVENDER_EDTA",
		"analyzer": "HEMA",
		"centrifuge": false,
		"centrifugeMinutes": 0,
		"aliquot": false,
		"minFillMl": 2,
		"analytes": [
			{
				"key": "WBC",
				"name": "White blood cells",
				"unit": "×10⁹/L",
				"ref": {
					"low": 4.5,
					"high": 11
				},
				"criticalLow": 2,
				"criticalLowInclusive": true,
				"criticalHigh": 40,
				"criticalHighInclusive": true
			},
			{
				"key": "RBC",
				"name": "Red blood cells",
				"unit": "×10¹²/L",
				"ref": {
					"female": {
						"low": 3.5,
						"high": 5.5
					},
					"male": {
						"low": 4.3,
						"high": 5.9
					}
				}
			},
			{
				"key": "Hgb",
				"name": "Hemoglobin",
				"unit": "g/dL",
				"ref": {
					"female": {
						"low": 12,
						"high": 16
					},
					"male": {
						"low": 13.5,
						"high": 17.5
					}
				},
				"criticalLow": 7,
				"criticalHigh": 22
			},
			{
				"key": "Hct",
				"name": "Hematocrit",
				"unit": "%",
				"ref": {
					"female": {
						"low": 36,
						"high": 46
					},
					"male": {
						"low": 41,
						"high": 53
					}
				}
			},
			{
				"key": "MCV",
				"name": "Mean corpuscular volume",
				"unit": "fL",
				"ref": {
					"low": 80,
					"high": 100
				}
			},
			{
				"key": "PLT",
				"name": "Platelets",
				"unit": "×10⁹/L",
				"ref": {
					"low": 150,
					"high": 400
				},
				"criticalLow": 20,
				"criticalLowInclusive": true,
				"criticalHigh": 1000,
				"criticalHighInclusive": true
			}
		]
	},
	"PT_INR": {
		"code": "PT_INR",
		"name": "Prothrombin Time / INR",
		"tube": "LIGHT_BLUE_CITRATE",
		"analyzer": "COAG",
		"centrifuge": true,
		"centrifugeMinutes": 15,
		"aliquot": true,
		"minFillMl": 2.7,
		"analytes": [
			{
				"key": "PT",
				"name": "Prothrombin time",
				"unit": "s",
				"ref": {
					"low": 11,
					"high": 13.5
				},
				"criticalHigh": 44.2,
				"criticalHighInclusive": true
			},
			{
				"key": "INR",
				"name": "International normalized ratio",
				"unit": "ratio",
				"ref": {
					"low": 0.8,
					"high": 1.1
				},
				"criticalHigh": 5,
				"criticalHighInclusive": true,
				"note": "Warfarin therapeutic target is patient-specific, often 2.0–3.0."
			}
		]
	}
}
