class_name Slot
extends Interactable

## Collider volumes relative to the slot anchor (a point on the visible surface). They are
## flat and sized to the visible marker plus a small margin: a tall or wide box would sit in
## the line of sight to its neighbours (rotor slots are only 0.1 m apart) and steal their aim.
## "bottom" reaches below the surface so a slightly low aim still hits the slot, not the bench.
const VOLUMES := {
	"rotor": {"radius": 0.045, "bottom": -0.12, "top": 0.01},
	"rack_slot": {"footprint": Vector2(0.06, 0.06), "bottom": -0.01, "top": 0.07},
	"reject_tray": {"footprint": Vector2(0.08, 0.11), "bottom": -0.05, "top": 0.03, "plate": Vector2(0.07, 0.09)},
	"analyzer_port": {"footprint": Vector2(0.26, 0.26), "bottom": -0.02, "top": 0.1, "plate": Vector2(0.16, 0.16)},
}
const DEFAULT_VOLUME := {"footprint": Vector2(0.16, 0.16), "bottom": -0.04, "top": 0.04}
## Kinds drawn by their own station geometry (no extra footprint plate).
const UNMARKED_KINDS := ["rotor", "rack_slot"]
## Kinds the aim assist snaps to (see AimAssist); they are members of SNAP_GROUP.
const SNAP_KINDS := ["rotor"]
const SNAP_GROUP := &"aim_snap_slots"
const NOUNS := {
	"receiving": "rack",
	"accession_rack": "rack",
	"rack_slot": "tube",
	"scanner": "tube",
	"rotor": "tube",
	"balance_home": "balance tube",
	"centrifuge_tray": "tube",
	"aliquot_holder": "spun tube",
	"aliquot_cup": "sample cup",
	"analyzer_port": "sample",
	"reject_tray": "rejected tube",
}
const TINTS := {
	"receiving": Color("2ec4b6"),
	"accession_rack": Color("ffb703"),
	"scanner": Color("ffb703"),
	"reject_tray": Color("ef476f"),
	"balance_home": Color("5eead4"),
	"centrifuge_tray": Color("5eead4"),
	"aliquot_holder": Color("06d6a0"),
	"aliquot_cup": Color("06d6a0"),
	"analyzer_port": Color("2ec4b6"),
}

var slot_kind: String = ""
var slot_arg: String = ""
var item: LabItem
var ctx_fn: Callable = func() -> Dictionary: return {}
var before_place: Callable = func(_it) -> Dictionary: return {"ok": true}
var on_placed: Callable
var on_removed: Callable
var _collision: CollisionShape3D
var _plate_material: StandardMaterial3D
var _tint := Color("2ec4b6")
var _aim_ring: MeshInstance3D

func _init() -> void:
	super._init()
	_collision = CollisionShape3D.new()
	add_child(_collision)

func _ready() -> void:
	var volume: Dictionary = VOLUMES.get(slot_kind, DEFAULT_VOLUME)
	if slot_kind in SNAP_KINDS:
		add_to_group(SNAP_GROUP)
		_build_aim_ring()
	var height: float = volume["top"] - volume["bottom"]
	var footprint: Vector2
	if volume.has("radius"):
		var cylinder := CylinderShape3D.new()
		cylinder.radius = volume["radius"]
		cylinder.height = height
		_collision.shape = cylinder
		footprint = Vector2.ONE * volume["radius"] * 2.0
	else:
		footprint = volume["footprint"]
		var box := BoxShape3D.new()
		box.size = Vector3(footprint.x, height, footprint.y)
		_collision.shape = box
	_collision.position.y = (volume["top"] + volume["bottom"]) / 2.0
	if slot_kind in UNMARKED_KINDS:
		return
	_tint = TINTS.get(slot_kind, Color("2ec4b6"))
	_plate_material = StandardMaterial3D.new()
	_plate_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_plate_material.emission_enabled = true
	_plate_material.emission_energy_multiplier = 0.5
	set_highlight(false)
	var plate := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var plate_size: Vector2 = volume.get("plate", footprint * 0.9)
	mesh.size = Vector3(plate_size.x, 0.01, plate_size.y)
	plate.mesh = mesh
	plate.material_override = _plate_material
	plate.position.y = 0.005
	add_child(plate)

func set_highlight(on: bool) -> void:
	if _aim_ring != null:
		_aim_ring.visible = on
	if _plate_material == null:
		return
	_plate_material.albedo_color = Color(_tint, 0.95 if on else 0.55)
	_plate_material.emission = _tint
	_plate_material.emission_energy_multiplier = 0.9 if on else 0.35

func interact(player: Node) -> void:
	var specimens = _specimens()
	if specimens == null:
		return
	if player.held != null and specimens.has_method("try_place"):
		specimens.try_place(player.held, self)
	elif item != null and specimens.has_method("try_pick"):
		specimens.try_pick(item)

func get_prompt(player: Node) -> String:
	if prompt_fn.is_valid():
		return prompt_fn.call()
	if player.held != null:
		if item != null and slot_kind in SNAP_KINDS:
			return "%s · occupied" % (label.substr(0, 1).to_upper() + label.substr(1))
		return "E  Place on %s" % label
	if item != null:
		return "E  Take %s%s" % [item.label, _where()]
	if slot_kind == "reject_tray":
		return "Reject tray · filled automatically"
	return "E  Place %s%s" % [NOUNS.get(slot_kind, "item"), _where()]

## Ring slots are named in their prompt, so a snapped aim says which slot E will act on.
func _where() -> String:
	return " · %s" % label if slot_kind in SNAP_KINDS else ""

## A bright ring around the slot marker, lit while the slot is the aim target. It sits on the
## rotor and ignores depth, so it stays visible around a tube standing in the slot.
func _build_aim_ring() -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.05
	mesh.outer_radius = 0.075
	mesh.rings = 24
	mesh.ring_segments = 8
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("fff1a8")
	material.no_depth_test = true
	material.render_priority = 5
	_aim_ring = MeshInstance3D.new()
	_aim_ring.mesh = mesh
	_aim_ring.material_override = material
	_aim_ring.scale.y = 0.35
	_aim_ring.position.y = 0.004
	_aim_ring.visible = false
	add_child(_aim_ring)

func _specimens():
	var g = Engine.get_main_loop().root.get_node_or_null("Game") if Engine.get_main_loop() is SceneTree else null
	if g == null or g.get("world") == null:
		return null
	return g.world.get("specimens")
