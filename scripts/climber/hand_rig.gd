class_name HandRig
extends Node3D
## A bare cartoon hand (tools/blender/build_climber.py rigged_hand: one smooth mesh skinned to a
## bone per finger joint) whose fingers curl any amount, like Ferrymen's. `curl` 0 = flat,
## 1 = a fist; fingers follow at slightly different speeds (index first, little finger last), so
## a grab ripples closed instead of snapping. Fingers along +Z, back of the hand +Y.

const FINGERS := ["Index", "Middle", "Ring", "Little"]
const JOINT_MAX := [70.0, 90.0, 60.0]     ## degrees at curl 1, knuckle to tip
const THUMB_MAX := [30.0, 40.0, 45.0]
const SPEED := {"Index": 20.0, "Middle": 17.0, "Ring": 14.0, "Little": 12.0, "Thumb": 16.0}

var curl := 0.3          ## where the fingers are heading (0..1)
var thumb := 0.3
var _skel: Skeleton3D
var _now := {}           ## finger -> current curl
## bone index -> [rest rotation, curl axis (bone space), max radians]
var _bones := {}
var _finger_of := {}     ## bone index -> finger name


static func make(right: bool) -> HandRig:
	var h := HandRig.new()
	var m := Climber.model("hand_rig_r" if right else "hand_rig_l")
	if m:
		h.add_child(m)
	return h


func _ready() -> void:
	var found := find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	_skel = found[0] as Skeleton3D
	var palm := Vector3.DOWN    # the palm faces -Y in hand space
	for f in FINGERS + ["Thumb"]:
		_now[f] = curl
		for j in 3:
			var i := _skel.find_bone("%s%d" % [f, j + 1])
			if i < 0:
				continue
			var rest := _skel.get_bone_global_rest(i)
			# Which way this joint runs: towards its child, or (last joint) the way its parent ran.
			var next := _skel.find_bone("%s%d" % [f, j + 2])
			var dir: Vector3
			if next >= 0:
				dir = _skel.get_bone_global_rest(next).origin - rest.origin
			else:
				dir = rest.origin - _skel.get_bone_global_rest(_skel.get_bone_parent(i)).origin
			# Curl = turn the finger towards the palm: about dir x palm, in the bone's own space.
			var axis := (rest.basis.inverse() * dir.cross(palm)).normalized()
			var mx: float = (THUMB_MAX if f == "Thumb" else JOINT_MAX)[j]
			_bones[i] = [_skel.get_bone_rest(i).basis.get_rotation_quaternion(), axis, deg_to_rad(mx)]
			_finger_of[i] = f


## Where the hand is heading: fingers `c` (0 flat .. 1 fist), thumb `t` (defaults to follow).
func pose(c: float, t := -1.0) -> void:
	curl = clampf(c, 0.0, 1.0)
	thumb = clampf(t if t >= 0.0 else c * 0.8, 0.0, 1.0)


func _process(delta: float) -> void:
	if _skel == null:
		return
	for f in _now:
		var want := thumb if f == "Thumb" else curl
		_now[f] = lerpf(_now[f], want, 1.0 - exp(-float(SPEED[f]) * delta))
	for i in _bones:
		var b: Array = _bones[i]
		var c: float = _now[_finger_of[i]]
		_skel.set_bone_pose_rotation(i, (b[0] as Quaternion) * Quaternion(b[1], float(b[2]) * c))
