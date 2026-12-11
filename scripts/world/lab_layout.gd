extends RefCounted
class_name LabLayout
## Constants only: room dimensions, station table, decor, lamps. Yaw 0 = front faces +Z.

const ROOM_W := 14.0
const ROOM_D := 10.0
const ROOM_H := 2.6
const WALL_T := 0.2
const DOOR_X0 := 6.5
const DOOR_X1 := 7.5
const SPAWN := Vector3(7, 0, 9)
const SPAWN_YAW := 0.0

const STATIONS := [
	{"id": "receiving", "label": "RECEIVING", "pos": Vector3(1.6, 0, 0.45), "yaw": 0, "footprint": Vector2(1.72, 0.9), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0.45, 1.45, 0.75), "look": Vector3(0.45, 1.05, -0.15)},
	{"id": "accession", "label": "ACCESSION", "pos": Vector3(3.8, 0, 0.45), "yaw": 0, "footprint": Vector2(1.72, 0.9), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0.6, 1.45, 0.75), "look": Vector3(0.6, 1.05, -0.15)},
	{"id": "centrifuge", "label": "CENTRIFUGE", "pos": Vector3(6.4, 0, 0.45), "yaw": 0, "footprint": Vector2(1.72, 0.9), "stand": Vector3(0, 0, 1.05), "cam": Vector3(0, 1.45, 0.75), "look": Vector3(0, 1.05, -0.15)},
	{"id": "aliquot", "label": "ALIQUOT", "pos": Vector3(8.6, 0, 0.45), "yaw": 0, "footprint": Vector2(1.72, 0.9), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0, 1.45, 0.75), "look": Vector3(0, 1.05, -0.15)},
	{"id": "qc", "label": "QC", "pos": Vector3(11.6, 0, 0.45), "yaw": 0, "footprint": Vector2(1.72, 0.9), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0, 1.45, 0.75), "look": Vector3(0, 1.05, -0.15)},
	{"id": "chem", "label": "CHEM", "pos": Vector3(13.6, 0, 2.6), "yaw": -PI / 2.0, "footprint": Vector2(1.2, 0.8), "stand": Vector3(0, 0, 1.1), "cam": Vector3(0, 1.3, 0.9), "look": Vector3(0, 0.95, 0)},
	{"id": "hema", "label": "HEMA", "pos": Vector3(13.6, 0, 4.6), "yaw": -PI / 2.0, "footprint": Vector2(1.2, 0.8), "stand": Vector3(0, 0, 1.1), "cam": Vector3(0, 1.3, 0.9), "look": Vector3(0, 0.95, 0)},
	{"id": "coag", "label": "COAG", "pos": Vector3(13.6, 0, 6.6), "yaw": -PI / 2.0, "footprint": Vector2(1.2, 0.8), "stand": Vector3(0, 0, 1.1), "cam": Vector3(0, 1.3, 0.9), "look": Vector3(0, 0.95, 0)},
	{"id": "fridge", "label": "FRIDGE", "pos": Vector3(0.4, 0, 2.6), "yaw": PI / 2.0, "footprint": Vector2(1.6, 0.8), "stand": Vector3(0, 0, 1.1), "cam": Vector3(0, 1.4, 0.9), "look": Vector3(0, 0.9, 0)},
	{"id": "biohazard", "label": "BIOHAZARD", "pos": Vector3(0.25, 0, 4.4), "yaw": PI / 2.0, "footprint": Vector2(0.5, 0.45), "stand": Vector3(0, 0, 1.1), "cam": Vector3(0, 1.4, 0.9), "look": Vector3(0, 0.6, 0)},
	{"id": "eyewash", "label": "EYEWASH", "pos": Vector3(0.45, 0, 5.8), "yaw": PI / 2.0, "footprint": Vector2(0.86, 0.9), "stand": Vector3(0, 0, 1.1), "cam": Vector3(0, 1.4, 0.9), "look": Vector3(0, 1.0, 0)},
	{"id": "microscope", "label": "MICROSCOPE", "pos": Vector3(4.6, 0, 5.0), "yaw": 0, "footprint": Vector2(1.47, 1.11), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0, 1.25, 0.35), "look": Vector3(0, 1.05, 0)},
	{"id": "report", "label": "REPORT", "pos": Vector3(7.4, 0, 5.0), "yaw": 0, "footprint": Vector2(1.47, 1.11), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0, 1.35, 0.7), "look": Vector3(0, 1.0, -0.15)},
	{"id": "printer", "label": "PRINTER", "pos": Vector3(8.9, 0, 5.0), "yaw": 0, "footprint": Vector2(1.07, 0.77), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0, 1.4, 0.9), "look": Vector3(0, 0.9, 0)},
	{"id": "cls", "label": "CLS DESK", "pos": Vector3(11.0, 0, 8.2), "yaw": PI, "footprint": Vector2(1.47, 1.11), "stand": Vector3(0, 0, 1.2), "cam": Vector3(0, 1.6, 1.1), "look": Vector3(0, 1.5, -0.75)},
]

## Non-interactive decor: kit model name, position, yaw.
const DECOR := [
	{"name": "pottedPlant", "pos": Vector3(13.3, 0, 9.3), "yaw": 0.0},
	{"name": "bookcaseClosed", "pos": Vector3(2.0, 0, 9.6), "yaw": PI},
	{"name": "cardboardBoxClosed", "pos": Vector3(1.8, 1.7, 9.6), "yaw": PI},
	{"name": "books", "pos": Vector3(2.2, 1.7, 9.6), "yaw": PI},
	{"name": "coatRackStanding", "pos": Vector3(5.2, 0, 9.5), "yaw": 0.0},
	{"name": "doorway", "pos": Vector3(7.0, 0, 10.0), "yaw": PI},
]

const LAMP_BOTTOM_Y := 2.14
const LAMPS := [
	Vector3(3.5, 2.14, 2.5), Vector3(7, 2.14, 2.5), Vector3(10.5, 2.14, 2.5),
	Vector3(3.5, 2.14, 7.5), Vector3(7, 2.14, 7.5), Vector3(10.5, 2.14, 7.5),
]
