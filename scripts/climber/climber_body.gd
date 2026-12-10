class_name ClimberBody
extends Node3D
## The body other people see: a chunky cartoon swimmer in their look (Cosmetics: swimwear or a
## costume, hat, face, armbands). One smooth skinned body (build_climber.py body_rig) whose
## arms and legs bend at the shoulders, elbows, hips and knees to reach where the hands and feet
## should be, posed from the climber's state flags. Feet at the origin, facing -Z. Player rotates this
## node to lie along the slope while hanging. Also used without a Player, as the changing-hut
## mannequin.

const SHOULDER := Vector3(0.21, 1.37, 0.0)
const HIP := Vector3(0.105, 0.88, 0.0)

var p: Player
var colour := Color.WHITE
var look := Cosmetics.DEFAULT_LOOK.duplicate()
var _torso: Node3D            ## torso, head and everything worn on them (moves as one)
var _skel: Skeleton3D
var _limbs: Array[Dictionary] = []   ## arms then legs: {upper, lower, parent, a, b, n0, y0, root}
var _hand_at: Array[Node3D] = []     ## where each hand sits (body space)
var _hands: Array[HandRig] = []
var _bands: Array[Node3D] = []       ## armbands, riding the upper arms
var _propeller: Node3D
var _pupils: Array[Node3D] = []
var _pupil_home: Array[Vector3] = []
var _pupil_v: Array[Vector3] = []
var _phase := 0.0
var _t := 0.0
var _last_pos := Vector3.INF
var _speed := 0.0
var _last_flags := 0
## Ragdoll: the body's own spin while it tumbles limp through the air (Player turns it by this),
## and the hands and feet as loose weights on springs, lagging and flopping.
var tumble := Quaternion.IDENTITY
var _vel := Vector3.ZERO
var _flop_p: Array[Vector3] = []   ## hands L R, feet L R (world)
var _flop_v: Array[Vector3] = []
var _flopping := false
const FLOP_ARMS := Vector3(0.6, 1.25, 0.05)   ## where limp arms drift (body space, x mirrored)
const FLOP_LEGS := Vector3(0.24, 0.1, 0.12)


func _init(player: Player = null, p_colour := Color.WHITE, p_look: Dictionary = {}) -> void:
	p = player
	colour = player.colour if player else p_colour
	look = Cosmetics.clean(player.look if player else p_look)


func _ready() -> void:
	_build()
	pose(0, 0.0)


## Change clothes (rebuilds the body).
func set_look(new_look: Dictionary) -> void:
	look = Cosmetics.clean(new_look)
	if is_inside_tree():
		_build()
		pose(_last_flags, 0.0)


func _build() -> void:
	for c in get_children():
		c.free()
	_limbs.clear()
	_hand_at.clear()
	_hands.clear()
	_bands.clear()
	_pupils.clear()
	_pupil_home.clear()
	_pupil_v.clear()
	_propeller = null
	_skel = null
	_torso = Node3D.new()
	add_child(_torso)
	var o := Cosmetics.item(look.outfit)
	var rig := Climber.model("body_rig")
	if rig == null:
		_torso.add_child(_fallback())
	else:
		_torso.add_child(rig)
		_skel = rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		# One clothing layer per outfit, skinned to the same skeleton: show yours.
		for mi in rig.find_children("outfit_*", "MeshInstance3D", true, false):
			(mi as Node3D).visible = mi.name == "outfit_" + look.outfit
	var head := Climber.model("head")
	if head:
		_torso.add_child(head)
		# The painted face (Ferrymen's FacePainter): eyes and mouth on plates shaped to the head.
		for plate in [["face_eyes", "eyes_" + look.eyes], ["face_mouth", "mouth_" + look.mouth]]:
			var mi := head.find_child(plate[0], true, false) as MeshInstance3D
			if mi:
				var mat := StandardMaterial3D.new()
				mat.albedo_texture = FacePainter.texture(plate[1])
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.4
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				mat.roughness = 0.6
				mi.material_override = mat
	# Hair: gone under a hood; under a hat, what's on top goes (it wouldn't fit), what hangs stays.
	var hair := Cosmetics.model("hair_" + look.hair) if look.hair != "" and not o.has("hood") else null
	if hair:
		_torso.add_child(hair)
		var hat := Cosmetics.item(look.hat)
		if look.hat != "" and (hat.get("covers", false) or Cosmetics.HAIR[look.hair].get("tall", false)):
			for mi in hair.find_children("*", "MeshInstance3D", true, false):
				if not String(mi.name).ends_with("_hang"):
					(mi as Node3D).visible = false
	for id in [look.outfit, o.get("hood", ""), look.hat if not o.has("hood") else "", look.face]:
		var part := Cosmetics.model(id)
		if part:
			_torso.add_child(part)
	_propeller = _torso.find_child("propeller", true, false) as Node3D
	for side in ["l", "r"]:
		var pupil := _torso.find_child("googly_pupil_" + side, true, false) as Node3D
		if pupil:
			_pupils.append(pupil)
			_pupil_home.append(pupil.position)
			_pupil_v.append(Vector3.ZERO)
	if _skel:
		for kind in ["Arm", "Leg"]:
			for tag in ["L", "R"]:
				var up := _skel.find_bone(("UpperArm." if kind == "Arm" else "Thigh.") + tag)
				var lo := _skel.find_bone(("ForeArm." if kind == "Arm" else "Shin.") + tag)
				var ru := _skel.get_bone_global_rest(up)
				var rl := _skel.get_bone_global_rest(lo)
				_limbs.append({"upper": up, "lower": lo, "parent": _skel.get_bone_parent(up),
					"a": ru.origin.distance_to(rl.origin), "b": 0.28 if kind == "Arm" else 0.42,
					"y0": (rl.origin - ru.origin).normalized(), "root": ru.origin,
					# The way the joint bends at rest: elbows forwards (+X axis), knees backwards (-X).
					"n0": Vector3.RIGHT if kind == "Arm" else Vector3.LEFT})
	for side: float in [-1.0, 1.0]:
		var at := Node3D.new()
		add_child(at)
		_hand_at.append(at)
		var h := HandRig.make(side > 0)
		at.add_child(h)
		_hands.append(h)
		var band := Cosmetics.model(look.arms)
		if band:
			var holder := Node3D.new()
			add_child(holder)
			holder.add_child(band)
			_bands.append(holder)
	Cosmetics.paint(self, colour, look)


## Two-joint reach from `r` towards `t`, bending towards `pole` (a direction): [joint, tip, bend axis].
static func _reach(r: Vector3, t: Vector3, a: float, b: float, pole: Vector3) -> Array:
	var to := t - r
	var d := clampf(to.length(), 0.05, a + b - 0.002)
	var dir := to.normalized() if to.length() > 0.001 else Vector3.DOWN
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var side := pole - dir * pole.dot(dir)
	if side.length() < 0.001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	return [r + (dir * cos_a + side * sin_a) * a, r + dir * d, side.cross(dir).normalized()]


## A frame from a bend axis and a bone direction.
static func _frame(n: Vector3, y: Vector3) -> Basis:
	var x := (n - y * n.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## Bend limb `i` (0, 1 arms L R; 2, 3 legs L R) to reach `target` (body space), joint towards
## `pole` (body space direction). Returns [tip, lower direction] in body space.
func _pose_limb(i: int, target: Vector3, pole: Vector3) -> Array:
	var L: Dictionary = _limbs[i]
	var to_skel := _skel.global_transform.affine_inverse() * global_transform
	var r: Vector3 = L.root
	var res := _reach(r, to_skel * target, L.a, L.b, (to_skel.basis * pole))
	var j: Vector3 = res[0]
	var tip: Vector3 = res[1]
	var n: Vector3 = res[2]
	var rest0 := _frame(L.n0, L.y0)
	var par := _skel.get_bone_global_rest(L.parent).basis
	var up_rest := _skel.get_bone_global_rest(L.upper).basis
	var lo_rest := _skel.get_bone_global_rest(L.lower).basis
	var up_g := (_frame(n, (j - r).normalized()) * rest0.inverse()) * up_rest
	var lo_g := (_frame(n, (tip - j).normalized()) * rest0.inverse()) * lo_rest
	_skel.set_bone_pose_rotation(L.upper, (par.inverse() * up_g).orthonormalized().get_rotation_quaternion())
	_skel.set_bone_pose_rotation(L.lower, (up_g.inverse() * lo_g).orthonormalized().get_rotation_quaternion())
	var from_skel := to_skel.affine_inverse()
	if i < 2 and i < _bands.size():
		# Armbands ride the upper arm: along it from the shoulder (limb space, +Z along the arm).
		_bands[i].transform = Transform3D(Limb._along(from_skel.basis * (j - r), from_skel.basis * n), from_skel * r)
	return [from_skel * tip, (from_skel.basis * (tip - j)).normalized()]


## Ragdoll. While FLOPPY the hands and feet are loose weights: pulled gently towards a limp
## spread, dragged down by gravity, and left behind when the body moves, so they flop and
## flail. In the air the whole body tumbles head over heels (faster the faster it's going);
## afterwards it eases back upright.
func _ragdoll(f: int, delta: float, hands: Array[Vector3], feet: Array[Vector3]) -> void:
	var floppy := f & Player.Flag.FLOPPY != 0
	if floppy and f & Player.Flag.AIRBORNE and delta > 0.0:
		var flat := Vector3(_vel.x, 0, _vel.z)
		var axis := flat.cross(Vector3.UP).normalized() * -1.0 if flat.length() > 0.5 else Vector3.RIGHT
		tumble = (Quaternion(axis, (3.0 + _vel.length() * 0.7) * delta) * tumble).normalized()
	else:
		tumble = tumble.slerp(Quaternion.IDENTITY, 1.0 - exp(-7.0 * delta))
	if not floppy or delta <= 0.0 or not is_inside_tree():
		_flopping = false
		return
	var ends: Array[Vector3] = [hands[0], hands[1], feet[0], feet[1]]
	if not _flopping:
		_flopping = true
		_flop_p.clear()
		_flop_v.clear()
		for e in ends:
			_flop_p.append(to_global(e))
			_flop_v.append(_vel)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var limp: Vector3 = FLOP_ARMS if i < 2 else FLOP_LEGS
		var target := to_global(Vector3(limp.x * side, limp.y, limp.z) + Vector3(sin(_t * 11.0 + i * 1.7), cos(_t * 9.0 + i), 0.0) * 0.12)
		var root := to_global(Vector3(SHOULDER.x * side, SHOULDER.y, 0) if i < 2 else Vector3(HIP.x * side, HIP.y, 0))
		var reach := 0.56 if i < 2 else 0.82
		_flop_v[i] += ((target - _flop_p[i]) * 28.0 + Vector3.DOWN * 9.8) * delta
		_flop_v[i] *= exp(-2.5 * delta)
		_flop_p[i] += _flop_v[i] * delta
		var off := _flop_p[i] - root
		if off.length() > reach:   # an arm or a leg only stretches so far: yanked along
			_flop_p[i] = root + off.normalized() * reach
			_flop_v[i] = _flop_v[i].lerp(_vel, 0.5)
		var local := to_local(_flop_p[i])
		if i < 2:
			hands[i] = local
		else:
			feet[i - 2] = local


## Silly bits move: the propeller spins (faster the faster you go), googly pupils rattle.
func _animate(delta: float) -> void:
	if _propeller:
		_propeller.rotate_y((6.0 + _speed * 4.0) * delta)
	for i in _pupils.size():
		# A loose spring: jolted by movement and by being thrown about, never quite still.
		var kick := Vector3(sin(_t * 23.0 + i * 2.0), cos(_t * 19.0 + i), 0.0) * (0.004 + _speed * 0.003)
		var off := _pupils[i].position - _pupil_home[i]
		_pupil_v[i] += (-off * 300.0 + kick * 400.0) * delta
		_pupil_v[i] *= exp(-4.0 * delta)
		var np := off + _pupil_v[i] * delta
		np.z = 0.0
		if np.length() > 0.022:
			np = np.normalized() * 0.022
			_pupil_v[i] *= -0.5
		_pupils[i].position = _pupil_home[i] + np


## Pose for this frame from the flags the whole team sees (so remote climbers look right).
func pose(f: int, delta: float) -> void:
	_t += delta
	_last_flags = f
	var pos := p.global_position if p else global_position
	if _last_pos != Vector3.INF and delta > 0.0:
		var v := (pos - _last_pos) / delta
		_vel = _vel.lerp(v, 1.0 - exp(-10.0 * delta))
		_speed = lerpf(_speed, Vector2(v.x, v.z).length(), 1.0 - exp(-8.0 * delta))
	_last_pos = pos
	_phase += delta * _speed * 2.4
	var drop := 0.0
	var hands: Array[Vector3] = []
	var feet: Array[Vector3] = []
	var palms_in := true   # relaxed: palms face your legs; gripping something: backs of the hands out
	var grip := false
	var ball := _holding_ball()
	for side: float in [-1.0, 1.0]:
		var swing := sin(_phase + (0.0 if side < 0 else PI))
		if f & Player.Flag.CARRYING:
			palms_in = false
			hands.append(Vector3(side * 0.14, 2.08, side * 0.3))   # arms up: one hand under their chest, one under their legs
			feet.append(Vector3(side * 0.16, 0.03 + maxf(0.0, swing) * 0.08, -0.2 * swing))
			grip = true
		elif f & Player.Flag.CARRIED:
			hands.append(Vector3(side * 0.3, 1.85 + 0.08 * sin(_t * 9.0 + side), -0.25))   # superman arms, flying!
			feet.append(Vector3(side * 0.12, 0.02 + 0.06 * sin(_t * 7.0 - side), 0.12))
		elif ball:
			hands.append(Vector3(side * (Props.RADIUS + 0.02), Props.HOLD_UP, -Props.HOLD_FWD + 0.05))   # round the ball
			feet.append(Vector3(side * 0.11, 0.03 + maxf(0.0, swing) * 0.1, -0.25 * swing * clampf(_speed / 4.0, 0.0, 1.0)))
			grip = true
		elif f & Player.Flag.HANGING:
			palms_in = false
			hands.append(Vector3(side * 0.2, 2.02, -0.22))
			feet.append(Vector3(side * 0.13, 0.04 + 0.05 * sin(_t * 3.0 + side), 0.08))
			grip = true
		elif f & Player.Flag.BRACING:
			palms_in = false
			drop = 0.28
			hands.append(Vector3(side * 0.2, 0.72, -0.3))
			feet.append(Vector3(side * 0.24, 0.02, 0.05))
			grip = true
		elif f & Player.Flag.SLIDING or f & Player.Flag.EXHAUSTED:
			drop = 0.45
			hands.append(Vector3(side * 0.42, 1.55 + 0.12 * sin(_t * 10.0 + side * 2.0), -0.15))
			feet.append(Vector3(side * 0.16, 0.25, -0.75))
		elif f & Player.Flag.SCRAMBLING:
			drop = 0.12
			hands.append(Vector3(side * 0.25, 1.05 + 0.2 * swing, -0.45 - 0.15 * swing))
			feet.append(Vector3(side * 0.12, 0.04 + maxf(0.0, -swing) * 0.15, 0.25 * swing))
		else:
			var amt := clampf(_speed / 4.0, 0.0, 1.0)
			hands.append(Vector3(side * 0.27, 0.86 + 0.05 * amt * absf(swing), -0.25 * amt * swing))
			feet.append(Vector3(side * 0.11, 0.03 + maxf(0.0, swing) * 0.12 * amt, -0.32 * amt * swing))
	_torso.position.y = -drop
	_animate(delta)
	_ragdoll(f, delta, hands, feet)
	if _skel == null:
		return
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var arm := _pose_limb(i, hands[i], Vector3(side * 0.6, -0.5, 0.6))
		var back := Vector3(side, 0.0, 0.25) if palms_in else Vector3(0, 0, 1)
		_hand_at[i].transform = Transform3D(Limb._along(arm[1], back), arm[0])
		_hands[i].pose(0.8 if grip else 0.3)
		_pose_limb(2 + i, feet[i], Vector3(side * 0.1, 0.0, -1.0))


func _holding_ball() -> bool:
	if p == null:
		return false
	var props := p.get_parent().get_node_or_null("Props") as Props if p.get_parent() else null
	return props != null and props.held.values().has(p.owner_peer)


## Before the Blender models are built: a capsule torso and a head.
func _fallback() -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.2
	cap.height = 0.8
	torso.mesh = cap
	torso.position.y = 1.15
	torso.material_override = mat
	n.add_child(torso)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	head.mesh = sm
	head.position.y = 1.62
	head.material_override = mat
	n.add_child(head)
	return n
