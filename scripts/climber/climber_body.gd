class_name ClimberBody
extends Node3D
## The body other people see: torso and head (Blender model, vest and cap in the player's
## colour) with arms and legs bent by Limb, posed from the climber's state flags. Feet at the
## origin, facing -Z. Player rotates this node to lie along the slope while hanging.

const SHOULDER := Vector3(0.2, 1.42, 0.0)
const HIP := Vector3(0.1, 0.9, 0.0)

var p: Player
var _torso: Node3D
var _arms: Array[Limb] = []
var _legs: Array[Limb] = []
var _hands: Array[HandRig] = []
var _phase := 0.0
var _t := 0.0
var _last_pos := Vector3.INF
var _speed := 0.0


func _init(player: Player) -> void:
	p = player


func _ready() -> void:
	_torso = Climber.model("body")
	if _torso == null:
		_torso = _fallback()
	add_child(_torso)
	for side: float in [-1.0, 1.0]:
		var arm := Limb.make("upper_arm", "forearm", 0.3, 0.28, 0.3, 0.27)
		arm.position = Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		add_child(arm)
		_arms.append(arm)
		var h := HandRig.make(side > 0)
		arm.end.add_child(h)
		_hands.append(h)
		var leg := Limb.make("thigh", "shin", 0.42, 0.42, 0.42, 0.42)
		leg.position = Vector3(HIP.x * side, HIP.y, HIP.z)
		add_child(leg)
		_legs.append(leg)
	Climber.tint(self, p.colour)
	pose(0, 0.0)


## Pose for this frame from the flags the whole team sees (so remote climbers look right).
func pose(f: int, delta: float) -> void:
	_t += delta
	var pos := p.global_position
	if _last_pos != Vector3.INF and delta > 0.0:
		var v := (pos - _last_pos) / delta
		_speed = lerpf(_speed, Vector2(v.x, v.z).length(), 1.0 - exp(-8.0 * delta))
	_last_pos = pos
	_phase += delta * _speed * 2.4
	var drop := 0.0
	var hands: Array[Vector3] = []
	var feet: Array[Vector3] = []
	var grip := false
	var ball := _holding_ball()
	for side: float in [-1.0, 1.0]:
		var swing := sin(_phase + (0.0 if side < 0 else PI))
		if f & Player.Flag.CARRYING:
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
			hands.append(Vector3(side * 0.2, 2.02, -0.22))
			feet.append(Vector3(side * 0.13, 0.04 + 0.05 * sin(_t * 3.0 + side), 0.08))
			grip = true
		elif f & Player.Flag.BRACING:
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
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_arms[i].position = Vector3(SHOULDER.x * side, SHOULDER.y - drop, SHOULDER.z)
		_legs[i].position = Vector3(HIP.x * side, HIP.y - drop, HIP.z)
		var hand_fwd := (hands[i] - _arms[i].position).normalized()
		_arms[i].solve(hands[i], Vector3(side * 0.6, -0.5, 0.6), Limb._along(hand_fwd, Vector3(0, 0, 1)))
		_legs[i].solve(feet[i], Vector3(side * 0.1, 0.0, -1.0), Basis.IDENTITY)
		_hands[i].pose(0.8 if grip else 0.3)


func _holding_ball() -> bool:
	var props := p.get_parent().get_node_or_null("Props") as Props if p.get_parent() else null
	return props != null and props.held.values().has(p.owner_peer)


## Before the Blender models are built: a capsule torso and a head.
func _fallback() -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = p.colour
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
