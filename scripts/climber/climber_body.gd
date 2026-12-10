class_name ClimberBody
extends Node3D
## The body other people see: a chunky cartoon swimmer (torso, head with a face) in their look
## (Cosmetics: swimwear or a costume, hat, face, armbands), with arms and legs bent by Limb,
## posed from the climber's state flags. Feet at the origin, facing -Z. Player rotates this
## node to lie along the slope while hanging. Also used without a Player, as the changing-hut
## mannequin.

const SHOULDER := Vector3(0.21, 1.37, 0.0)
const HIP := Vector3(0.105, 0.88, 0.0)

var p: Player
var colour := Color.WHITE
var look := Cosmetics.DEFAULT_LOOK.duplicate()
var _torso: Node3D            ## torso, head and everything worn on them (moves as one)
var _arms: Array[Limb] = []
var _legs: Array[Limb] = []
var _hands: Array[HandRig] = []
var _propeller: Node3D
var _pupils: Array[Node3D] = []
var _pupil_home: Array[Vector3] = []
var _pupil_v: Array[Vector3] = []
var _phase := 0.0
var _t := 0.0
var _last_pos := Vector3.INF
var _speed := 0.0
var _last_flags := 0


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
	_arms.clear()
	_legs.clear()
	_hands.clear()
	_pupils.clear()
	_pupil_home.clear()
	_pupil_v.clear()
	_propeller = null
	_torso = Node3D.new()
	add_child(_torso)
	var o := Cosmetics.item(look.outfit)
	var parts: Array[Node3D] = [Climber.model("torso"), Climber.model("head")]
	if parts[0] == null:
		parts = [_fallback()]
	for id in [look.outfit, o.get("hood", ""), look.hat if not o.has("hood") else "", look.face]:
		parts.append(Cosmetics.model(id))
	for part in parts:
		if part:
			_torso.add_child(part)
	_propeller = _torso.find_child("propeller", true, false) as Node3D
	for side in ["l", "r"]:
		var pupil := _torso.find_child("googly_pupil_" + side, true, false) as Node3D
		if pupil:
			_pupils.append(pupil)
			_pupil_home.append(pupil.position)
			_pupil_v.append(Vector3.ZERO)
	var segs := Cosmetics.limb_models(look)
	for side: float in [-1.0, 1.0]:
		var arm := Limb.make(segs[0], segs[1], 0.3, 0.28, 0.3, 0.27)
		arm.position = Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		add_child(arm)
		_arms.append(arm)
		var band := Cosmetics.model(look.arms)
		if band:
			arm.upper.add_child(band)
		var h := HandRig.make(side > 0)
		arm.end.add_child(h)
		_hands.append(h)
		var leg := Limb.make(segs[2], "shin", 0.42, 0.42, 0.42, 0.42)
		leg.position = Vector3(HIP.x * side, HIP.y, HIP.z)
		add_child(leg)
		_legs.append(leg)
	Cosmetics.paint(self, colour, look)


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
	var pos := global_position
	if _last_pos != Vector3.INF and delta > 0.0:
		var v := (pos - _last_pos) / delta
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
			hands.append(Vector3(side * 0.2, 2.1, -0.05))       # arms up, holding a mate overhead
			feet.append(Vector3(side * 0.16, 0.03 + maxf(0.0, swing) * 0.08, -0.2 * swing))
			grip = true
		elif f & Player.Flag.CARRIED:
			hands.append(Vector3(side * 0.3, 1.95 + 0.1 * sin(_t * 9.0 + side), -0.2))   # flying!
			feet.append(Vector3(side * 0.14, 0.0, 0.15))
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
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_arms[i].position = Vector3(SHOULDER.x * side, SHOULDER.y - drop, SHOULDER.z)
		_legs[i].position = Vector3(HIP.x * side, HIP.y - drop, HIP.z)
		var hand_fwd := (hands[i] - _arms[i].position).normalized()
		var back := Vector3(side, 0.0, 0.25) if palms_in else Vector3(0, 0, 1)
		_arms[i].solve(hands[i], Vector3(side * 0.6, -0.5, 0.6), Limb._along(hand_fwd, back))
		_legs[i].solve(feet[i], Vector3(side * 0.1, 0.0, -1.0), Basis.IDENTITY)
		_hands[i].pose(0.8 if grip else 0.3)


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
