class_name Limb
extends Node3D
## An arm or a leg: two rigid segments from this node (shoulder / hip) to an end (hand / foot),
## bent at the middle joint (elbow / knee) towards a pole. Segment models run along their +Z
## from their origin (tools/blender/build_climber.py), so each is pointed at the next joint.
## All positions are in this node's parent's space.

var a := 0.3                 ## upper segment length
var b := 0.28                ## lower segment length
var upper: Node3D
var lower: Node3D
var end: Node3D              ## hand / foot holder, at the end of the lower segment

## Solved joints (parent space), for anyone who wants them.
var joint := Vector3.ZERO
var tip := Vector3.ZERO


static func make(upper_model: String, lower_model: String, len_a: float, len_b: float, model_len_a: float,
		model_len_b: float) -> Limb:
	var l := Limb.new()
	l.a = len_a
	l.b = len_b
	l.upper = _seg(upper_model, len_a / model_len_a)
	l.lower = _seg(lower_model, len_b / model_len_b)
	l.add_child(l.upper)
	l.add_child(l.lower)
	l.end = Node3D.new()
	l.add_child(l.end)
	return l


static func _seg(model: String, stretch: float) -> Node3D:
	var holder := Node3D.new()
	var m := Climber.model(model)
	if m:
		m.scale = Vector3(1, 1, stretch)
		holder.add_child(m)
	return holder


## Reach for `target` (parent space), bending towards `pole` (a direction, parent space).
## `end_basis`: how the hand / foot sits there (null: carry on along the lower segment).
func solve(target: Vector3, pole: Vector3, end_basis: Variant = null) -> void:
	var s := position
	var to := target - s
	var d := clampf(to.length(), 0.05, a + b - 0.002)
	var dir := to.normalized() if to.length() > 0.001 else Vector3.DOWN
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var side := pole - dir * pole.dot(dir)
	if side.length() < 0.001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	joint = s + (dir * cos_a + side * sin_a) * a
	tip = s + dir * d
	# Segments live in this node's space: subtract our own position.
	upper.transform = Transform3D(_along(joint - s, side), Vector3.ZERO)
	lower.transform = Transform3D(_along(tip - joint, side), joint - s)
	if end_basis is Basis:
		end.transform = Transform3D(end_basis, tip - s)
	else:
		end.transform = Transform3D(lower.basis, tip - s)


## A basis whose +Z runs along `v`, with +Y as close to `up` as it can be.
static func _along(v: Vector3, up: Vector3) -> Basis:
	var z := v.normalized()
	var x := up.cross(z)
	if x.length() < 0.001:
		x = Vector3.UP.cross(z)
		if x.length() < 0.001:
			x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, z.cross(x), z)
