class_name SnapshotBuffer
extends RefCounted
## Smooth playback of another peer's actor.
##
## Each state packet carries the sender's clock. We estimate the clock offset from the
## fastest packet seen and play the actor back DELAY seconds in the past, interpolating
## between the two snapshots around that time. Late or lost packets then cost smoothness,
## not correctness. (Ferrymen lerps towards the latest packet instead, which stutters
## under jitter.)

const DELAY := 0.1          ## seconds behind real time we render
const MAX_EXTRAPOLATE := 0.2
const MAX_SNAPS := 32

var _snaps: Array = []       ## [remote_time, pos, vel, yaw, look]
var _offset := INF           ## local clock - remote clock (+ min latency)


static func now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func clear() -> void:
	_snaps.clear()


func is_empty() -> bool:
	return _snaps.is_empty()


func push(remote_time: float, pos: Vector3, vel: Vector3, yaw: float, look: Vector3) -> void:
	var local := now()
	# Take the fastest packet as the offset; let it relax slowly in case clocks drift.
	_offset = minf(_offset + 0.0005, local - remote_time)
	if not _snaps.is_empty() and remote_time <= _snaps[-1][0]:
		return  # out of order or duplicate
	_snaps.append([remote_time, pos, vel, yaw, look])
	if _snaps.size() > MAX_SNAPS:
		_snaps.pop_front()


## Returns [pos, vel, yaw, look] for now, or [] when there's nothing yet.
func sample() -> Array:
	if _snaps.is_empty():
		return []
	var rt := now() - _offset - DELAY
	while _snaps.size() > 2 and _snaps[1][0] <= rt:
		_snaps.pop_front()
	var a: Array = _snaps[0]
	if rt <= a[0] or _snaps.size() == 1:
		var ahead := clampf(rt - a[0], 0.0, MAX_EXTRAPOLATE)
		return [a[1] + a[2] * ahead, a[2], a[3], a[4]]
	var b: Array = _snaps[1]
	if rt >= b[0]:
		var ahead := clampf(rt - b[0], 0.0, MAX_EXTRAPOLATE)
		return [b[1] + b[2] * ahead, b[2], b[3], b[4]]
	var t: float = (rt - a[0]) / maxf(b[0] - a[0], 0.0001)
	return [a[1].lerp(b[1], t), a[2].lerp(b[2], t), lerp_angle(a[3], b[3], t), a[4].slerp(b[4], t) if a[4].length() > 0.1 and b[4].length() > 0.1 else b[4]]
