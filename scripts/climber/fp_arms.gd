class_name FirstPersonArms
extends Node3D
## Your own arms and hands in first person (a child of the camera), like PEAK: they reach for
## what you're about to grab, hold on when you hang, paw at the slide when you scramble, flail
## when you slide, and drop to your knees when you brace. Looks only; Player does the climbing.

const SHOULDER := Vector3(0.21, -0.3, 0.12)   ## camera space; x is mirrored for the left
const REACH := 0.55                           ## how far a hand gets from its shoulder
const FOLLOW := 14.0                          ## how quickly hands move to their targets

var p: Player
var _arms: Array[Limb] = []
var _hands: Array = []          ## per side: [open, grip]
var _cur: Array[Vector3] = []   ## current hand targets (camera space)
var _rot: Array[Quaternion] = []
var _phase := 0.0
var _t := 0.0


func _init(player: Player) -> void:
	p = player


func _ready() -> void:
	for side: float in [-1.0, 1.0]:
		var l := Limb.make("upper_arm", "forearm", 0.3, 0.28, 0.3, 0.27)
		l.position = Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		add_child(l)
		_arms.append(l)
		_hands.append(Climber.hands(l.end, side > 0))
		_cur.append(_idle(side))
		_rot.append(Quaternion.IDENTITY)
	Climber.tint(self, p.colour)
	Climber.no_shadows(self)


func _process(delta: float) -> void:
	var cam := get_parent() as Node3D
	if cam == null:
		return
	_t += delta
	var to_cam := cam.global_transform.affine_inverse()
	var cam_rot := cam.global_basis.inverse()
	var horizontal := Vector2(p.velocity.x, p.velocity.z).length()
	_phase += delta * (2.0 + horizontal * 2.2)
	var k := 1.0 - exp(-FOLLOW * delta)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var want := _idle(side)
		var grip := false
		var fwd := Vector3.FORWARD          # where the fingers point (camera space)
		var up := Vector3.UP                # back of the hand
		var line := p.hanging
		var target := p.grab_target as GrabLine
		if line:
			# Hands on the line either side of you, fingers over it.
			want = _on_side(to_cam, line, p.hang_offset, side, line.normal * 0.04)
			fwd = cam_rot * (line.climb if line.kind == "lip" else -line.downhill)
			up = cam_rot * line.normal
			grip = true
		elif p.hanging_player and is_instance_valid(p.hanging_player):
			var mate := p.hanging_player
			want = to_cam * (mate.global_position + Vector3.UP * 0.25 + mate.global_basis.x * side * 0.12)
			grip = true
		elif p.grab_held and target and not p.exhausted:
			# Reaching for it: as far as an arm goes.
			want = _on_side(to_cam, target, target.offset_of(p.global_position), side, Vector3.ZERO)
			fwd = (want - _arms[i].position).normalized()
		elif p.bracing:
			want = Vector3(side * 0.18, -0.38, -0.42)
			grip = true
		elif p.sliding or p.diving or not p.is_on_floor():
			# Flailing.
			want = Vector3(side * 0.38, -0.02 + 0.09 * sin(_t * 11.0 + side * 1.7), -0.4 + 0.05 * cos(_t * 9.0 + side))
			fwd = Vector3(side * 0.3, 0.6, -1.0).normalized()
		elif p.scramble_held and p.input_dir.y > 0.1 and p.slope_deg > Player.STEEP_DEG:
			# Pawing at the slide, hand over hand.
			var s := _phase * 1.6 + (PI if side > 0 else 0.0)
			want = Vector3(side * 0.24, -0.3 + 0.1 * sin(s), -0.5 - 0.12 * cos(s))
			fwd = Vector3(0, -0.5, -1.0).normalized()
			grip = sin(s) < -0.2
		# Keep it within reach of the shoulder.
		var from := _arms[i].position
		if (want - from).length() > REACH:
			want = from + (want - from).normalized() * REACH
		_cur[i] = _cur[i].lerp(want, k)
		var q := Limb._along(fwd, up).get_rotation_quaternion()
		_rot[i] = _rot[i].slerp(q, k)
		var pole := Vector3(side * 1.0, -0.8, 0.2)
		_arms[i].solve(_cur[i], pole, Basis(_rot[i]))
		Climber.set_grip(_hands[i], grip)


## The point on `line` for this hand (camera space): of the two either side of `offset`, the one
## on this hand's side of the view (a line's axis can run either way, and crossed arms fill
## the screen).
func _on_side(to_cam: Transform3D, line: GrabLine, offset: float, side: float, lift: Vector3) -> Vector3:
	var a := to_cam * (line.point(offset - 0.22) + lift)
	var b := to_cam * (line.point(offset + 0.22) + lift)
	if a.x > b.x:
		var t := a
		a = b
		b = t
	return a if side < 0 else b


## Resting: low in the view, bobbing as you walk.
func _idle(side: float) -> Vector3:
	var bob := 0.018 * sin(_phase * 2.0 + (PI if side > 0 else 0.0))
	return Vector3(side * 0.26, -0.32 + bob, -0.5)
