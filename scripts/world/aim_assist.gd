class_name AimAssist
extends RefCounted

## Aim assist for crowded slot rings (the centrifuge rotor): instead of demanding that the
## crosshair lands on a 9 cm collider, the slot the view ray is closest to is chosen.
##
## Two things can be aimed at in a slot:
##   - its marker: the distance, within the rotor plane, between the marker and the point
##     where the ray meets the plane (a vertical aim error is stretched by the shallow viewing
##     angle, exactly as it is on screen), allowed up to SNAP_RADIUS;
##   - the tube standing in it: the distance between the ray and the tube's axis, allowed up
##     to the narrower BODY_RADIUS.
## Each distance is divided by its own allowance, so 0 is dead on and 1 is the edge of what
## still selects the slot; the lowest score wins. None of it depends on which collider the
## ray happened to hit, so a tube in a front slot cannot hide the slots behind it.

## Largest distance (m) between the ray's point on the rotor plane and a marker that still selects it.
const SNAP_RADIUS := 0.085
## A tube is about 2.5 cm wide and 15 cm tall (cap included); its aim volume is a little wider.
const BODY_RADIUS := 0.045
const BODY_LENGTH := 0.15
## A ray scoring this low is a deliberate aim at the slot: preferences never override it.
const EXACT_SCORE := 0.5

## How well the view ray aims at `slot`: 0 dead on, 1 at the edge of the snap radius, more
## than 1 (or INF) when it does not select the slot. A slot behind the player or farther than
## `limit` along the ray never scores. `radius` scales both allowances.
static func score(origin: Vector3, direction: Vector3, slot: Slot, limit: float, radius: float = SNAP_RADIUS) -> float:
	var best := INF
	var normal := slot.global_basis.y.normalized()
	var facing := normal.dot(direction)
	if facing < -0.0001:
		var along := normal.dot(slot.global_position - origin) / facing
		if along > 0.0 and along <= limit:
			best = (origin + direction * along - slot.global_position).length() / radius
	if slot.item != null:
		var body_radius := radius * BODY_RADIUS / SNAP_RADIUS
		var body := _ray_segment_distance(origin, direction, limit, slot.global_position, slot.global_position + normal * BODY_LENGTH)
		best = minf(best, body / body_radius)
	return best

## The slot a ray from `origin` along `direction` selects, or null when none scores 1 or less.
## `limit` is how far the ray may reach (a nearer unrelated collider shortens it).
## While `holding`, the best empty slot that `accepts` the held item wins over a better one
## that does not; empty-handed, the best occupied slot wins over a better empty one. A ray
## aimed dead on a slot (EXACT_SCORE) always selects that slot.
static func snap(origin: Vector3, direction: Vector3, slots: Array, limit: float, holding: bool, accepts: Callable, radius: float = SNAP_RADIUS) -> Slot:
	var nearest: Slot = null
	var nearest_score := INF
	var preferred: Slot = null
	var preferred_score := INF
	for slot in slots:
		if not slot is Slot or not slot.is_inside_tree():
			continue
		var value := score(origin, direction, slot, limit, radius)
		if value > 1.0:
			continue
		if value < nearest_score:
			nearest = slot
			nearest_score = value
		if _preferred(slot, holding, accepts) and value < preferred_score:
			preferred = slot
			preferred_score = value
	if nearest == null or nearest_score <= EXACT_SCORE or preferred == null:
		return nearest
	return preferred

static func _preferred(slot: Slot, holding: bool, accepts: Callable) -> bool:
	if holding:
		return slot.item == null and accepts.is_valid() and accepts.call(slot)
	return slot.item != null

## Closest approach between the ray (origin + t * direction, 0 <= t <= limit) and the
## segment a-b; INF when the closest point lies beyond `limit`.
static func _ray_segment_distance(origin: Vector3, direction: Vector3, limit: float, a: Vector3, b: Vector3) -> float:
	var u := b - a
	var w := origin - a
	var uu := u.dot(u)
	var du := direction.dot(u)
	var dw := direction.dot(w)
	var uw := u.dot(w)
	var denominator := uu - du * du
	var s := 0.0
	if denominator > 0.000001:
		s = clampf((uw - du * dw) / denominator, 0.0, 1.0)
	var t := du * s - dw
	if t < 0.0:
		t = 0.0
		s = clampf(uw / uu, 0.0, 1.0)
	if t > limit:
		return INF
	return (origin + direction * t - (a + u * s)).length()
