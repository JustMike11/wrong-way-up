class_name FirstPersonArms
extends Node3D
## Your own arms and hands in first person, like PEAK. Looks only; Player does the climbing.
##
## The arms hang off your body, not the lens: this node follows the camera's position but its
## rotation trails behind (so turning your head swings your arms in after it), and the hands
## carry weight: they lag behind when you move, dip when you land, sway as you walk and
## breathe when you stand. Hands reach for what you're about to grab, grip the line you hang
## on (where it really is), come up open whenever you hold E, paw at the slide when you
## scramble, flail when you slide, and rest on your knees when you brace.

const SHOULDER := Vector3(0.3, -0.36, 0.16)   ## rig space; x mirrored for the left
const ARM_A := 0.3
const ARM_B := 0.28
const REACH := 0.56                           ## furthest a hand gets from its shoulder
const TURN_LAG := 16.0                        ## how quickly the arms swing round after the view
const HAND_SPEED := 10.0                      ## how quickly hands move to where they're going
const WEIGHT := 0.012                         ## how far hands trail per m/s of movement

var p: Player
var _arms: Array[Limb] = []
var _hands: Array[HandRig] = []
var _cur: Array[Vector3] = []   ## current hand positions (rig space)
var _rot: Array[Quaternion] = []
var _rig := Quaternion.IDENTITY
var _phase := 0.0
var _t := 0.0
var _dip := 0.0                 ## landing / jumping bounce, eased back to 0
var _dip_v := 0.0
var _was_on_floor := true
var _vel := Vector3.ZERO        ## smoothed body velocity


func _init(player: Player) -> void:
	p = player


func _ready() -> void:
	top_level = true
	_build()
	if p.camera:
		_rig = p.camera.global_basis.get_rotation_quaternion()


## Sleeves (or bare arms, or costume sleeves) and armbands to match your look.
func set_look(_look: Dictionary) -> void:
	if is_inside_tree():
		_build()


func _build() -> void:
	for l in _arms:
		l.free()
	_arms.clear()
	_hands.clear()
	var keep := _cur.duplicate()
	_cur.clear()
	_rot.clear()
	var segs := Cosmetics.limb_models(p.look)
	for side: float in [-1.0, 1.0]:
		var l := Limb.make(segs[0], segs[1], ARM_A, ARM_B, 0.3, 0.27)
		l.position = Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		add_child(l)
		_arms.append(l)
		var band := Cosmetics.model(p.look.arms)
		if band:
			l.upper.add_child(band)
		var h := HandRig.make(side > 0)
		l.end.add_child(h)
		_hands.append(h)
		_cur.append(keep[_arms.size() - 1] if keep.size() >= _arms.size() else _rest(side))
		_rot.append(Quaternion.IDENTITY)
	Cosmetics.paint(self, p.colour, p.look)
	Climber.no_shadows(self)


func _process(delta: float) -> void:
	var cam := p.camera
	if cam == null:
		return
	_t += delta
	# Follow the eye exactly; swing round after it.
	_rig = _rig.slerp(cam.global_basis.get_rotation_quaternion(), 1.0 - exp(-TURN_LAG * delta))
	global_transform = Transform3D(Basis(_rig), cam.global_position)
	var to_rig := global_transform.affine_inverse()
	var rig_rot := global_basis.inverse()

	# Weight: hands trail your movement and bounce on landing.
	_vel = _vel.lerp(p.velocity, 1.0 - exp(-6.0 * delta))
	var trail := (rig_rot * -_vel * WEIGHT).limit_length(0.07)
	var on_floor := p.is_on_floor()
	if on_floor and not _was_on_floor:
		_dip_v -= clampf(-p.velocity.y, 1.0, 8.0) * 0.06
	_was_on_floor = on_floor
	# A springy bounce, stepped finely so a slow frame can't blow it up.
	var left := minf(delta, 0.25)
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		_dip_v += (-_dip * 120.0 - _dip_v * 14.0) * h
		_dip = clampf(_dip + _dip_v * h, -0.12, 0.12)
		left -= h
	var horizontal := Vector2(p.velocity.x, p.velocity.z).length()
	_phase += delta * (1.2 + horizontal * 1.6)

	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var want := _rest(side)
		var curl := 0.35                               # relaxed
		var thumb := -1.0
		var fwd := Vector3(-side * 0.04, -0.2, -1.0)   # fingers ahead
		var up := Vector3(side * 0.12, 1.0, 0.0)       # back of the hand up, rolled out a touch
		var world := false                             # target is a place in the world (no trail)
		var speed := HAND_SPEED
		var line := p.hanging
		var target := p.grab_target as GrabLine
		if line:
			want = _on_side(to_rig, line, p.hang_offset, side, line.normal * 0.04)
			fwd = rig_rot * (line.climb if line.kind == "lip" else -line.downhill)
			up = rig_rot * line.normal
			curl = 0.78                                # wrapped round the ridge / over the lip
			thumb = 0.55
			world = true
			speed = 18.0
		elif p.hanging_player and is_instance_valid(p.hanging_player):
			var mate := p.hanging_player
			want = to_rig * (mate.global_position + Vector3.UP * 0.25 + mate.global_basis.x * side * 0.12)
			curl = 0.85
			world = true
		elif p.carrying:
			# A mate overhead: arms straight up, hands flat under them.
			want = Vector3(side * 0.28, 0.32, -0.12)
			fwd = Vector3(-side * 0.3, 0.2, -1.0)
			up = Vector3(0, -1.0, 0.1)                 # palms up
			curl = 0.55
			speed = 12.0
		elif p.held_ball >= 0:
			# Hugging a beach ball out in front.
			want = Vector3(side * (Props.RADIUS + 0.02), -0.47, -0.66)
			fwd = Vector3(-side * 0.25, 0.1, -1.0)
			up = Vector3(side, 0.2, 0.0)               # palms in, on the ball
			curl = 0.3
			thumb = 0.2
		elif p.grab_held and not p.exhausted:
			if target:
				# Reaching for it.
				want = _on_side(to_rig, target, target.offset_of(p.global_position), side, Vector3.ZERO)
				world = true
			else:
				# Grabby hands: up and open, ready.
				want = Vector3(side * 0.3, -0.12, -0.5)
			fwd = Vector3(side * 0.04, 0.35, -1.0)
			up = Vector3(side * 0.12, 0.45, 0.9)      # palms forward, square on, to grab
			curl = 0.08                               # fingers spread, ready
			thumb = 0.0
			speed = 14.0
		elif p.bracing:
			want = Vector3(side * 0.26, -0.5, -0.36)
			fwd = Vector3(-side * 0.2, -1.0, -0.4)
			curl = 0.6
		elif p.sliding or p.diving or not on_floor:
			# Flailing: hands thrown up and out, waving.
			var w := _t * (9.0 + side)
			want = Vector3(side * (0.36 + 0.05 * sin(w * 0.7)), 0.0 + 0.09 * sin(w + side * 1.7), -0.42 + 0.06 * cos(w * 1.3))
			fwd = Vector3(side * 0.4, 0.7, -0.8)
			up = Vector3(-side * 0.3, 0.2, 1.0)      # palms out
			curl = 0.05 + 0.1 * (0.5 + 0.5 * sin(w * 1.9))
			thumb = 0.05
			speed = 12.0
		elif p.scramble_held and p.input_dir.y > 0.1 and p.slope_deg > Player.STEEP_DEG:
			# Hand over hand up the slide: reach high, slap down, drag back.
			var s := _phase * 1.3 + (PI if side > 0 else 0.0)
			want = Vector3(side * 0.3, -0.3 + 0.12 * sin(s), -0.48 - 0.14 * cos(s))
			fwd = Vector3(-side * 0.03, -0.6, -1.0)
			curl = 0.15 + 0.5 * clampf(-sin(s), 0.0, 1.0)   # clutch as the hand drags back
			speed = 16.0
		# Weight and bounce (not for hands holding something in the world).
		if not world:
			want += trail + Vector3(0, _dip, 0)
		# Keep it within an arm's length of the shoulder.
		var from := _arms[i].position
		if (want - from).length() > REACH:
			want = from + (want - from).normalized() * REACH
		var k := 1.0 - exp(-speed * delta)
		_cur[i] = _cur[i].lerp(want, k)
		_rot[i] = _rot[i].slerp(Limb._along(fwd, up).get_rotation_quaternion(), k)
		# Elbows out and down.
		_arms[i].solve(_cur[i], Vector3(side * 1.0, -1.2, 0.3), Basis(_rot[i]))
		_hands[i].pose(curl, thumb)


## The point on `line` for this hand (rig space): of the two either side of `offset`, the one
## on this hand's side (a line's axis can run either way; crossed arms fill the screen).
func _on_side(to_rig: Transform3D, line: GrabLine, offset: float, side: float, lift: Vector3) -> Vector3:
	var a := to_rig * (line.point(offset - 0.3) + lift)
	var b := to_rig * (line.point(offset + 0.3) + lift)
	if a.x > b.x:
		var t := a
		a = b
		b = t
	return a if side < 0 else b


## Hands at rest, low in the view: they sway as you walk (opposite to each other) and breathe
## when you stand.
func _rest(side: float) -> Vector3:
	var step := _phase * 2.0 + (PI if side > 0 else 0.0)
	var walk := clampf(Vector2(p.velocity.x, p.velocity.z).length() / Player.WALK_SPEED, 0.0, 1.0)
	var breathe := 0.006 * sin(_t * 1.7)
	return Vector3(side * (0.33 + 0.01 * walk * sin(step)),
		-0.31 + breathe + 0.025 * walk * absf(sin(step)),
		-0.46 - 0.04 * walk * cos(step))
