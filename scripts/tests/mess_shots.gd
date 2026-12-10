class_name MessShots
extends Node
## `godot -- --map=big_slide --seed=42 --messshots=DIR` (needs a display), ~30 s: messing about
## in the start pool with a stand-in mate. Lifting them, throwing them, holding and throwing a
## beach ball, from behind and in first person.

var out_dir := "/tmp/mess"
var run: Run
var me: Player
var mate: Player
var cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	run = get_parent().get_node("Run") as Run
	me = run.local
	me.use_input = false
	mate = _stand_in(2, "Alex")
	cam = Camera3D.new()
	cam.fov = 65
	run.add_child(cam)

	var sam := _stand_in(3, "Sam")
	var base := run.slide.spawn

	# Third person: Sam lifts the mate, then throws them.
	me.teleport(base + Vector3(-4, 0, 0))
	sam.teleport(base + Vector3(2, 0, 0))
	sam.yaw = PI
	await _frames(40)
	var fwd := -sam.global_basis.z
	mate.teleport(sam.global_position + fwd * 1.0)
	mate.yaw = 0.0
	await _frames(30)
	sam.grab_pressed = true
	await _frames(40)
	await _shot("lift_side", sam.global_position + Vector3(4.5, 1.8, 2.0), sam.global_position + Vector3.UP * 1.5)
	sam.pitch = 0.25
	sam.throw_requested = true
	await _frames(14)
	await _shot("throw_mate", sam.global_position + Vector3(6, 3, 3), mate.global_position)
	await _frames(60)

	# First person: you lift the mate.
	me.teleport(base)
	me.yaw = PI
	await _frames(40)
	fwd = -me.global_basis.z
	mate.teleport(me.global_position + fwd * 1.0)
	mate.yaw = PI
	await _frames(30)
	me.grab_pressed = true
	await _frames(40)
	me.pitch = 0.35
	await _fp("lift_fp")
	me.pitch = 0.0
	me.grab_pressed = true   # put them down
	await _frames(30)

	# Beach ball: Sam holds one (third person), you hold one (first person), you throw it at the mate.
	mate.teleport(base + Vector3(-6, 0, -3))   # out of the way
	var ball := run.props.balls[0]
	var bp := ball.global_position
	me.teleport(Vector3(bp.x, bp.y - Props.RADIUS + 0.05, bp.z - 0.9))
	me.yaw = PI
	var b2 := run.props.balls[1].global_position
	sam.teleport(Vector3(b2.x, b2.y - Props.RADIUS + 0.05, b2.z - 0.9))
	sam.yaw = PI
	await _frames(30)
	for i in 4:
		if me.held_ball < 0: me.grab_pressed = true
		if sam.held_ball < 0: sam.grab_pressed = true
		await _frames(15)
	print("  holding: me %d sam %d · sam floor %s sliding %s carrying %s hanging %s slope %.1f held %s" % [me.held_ball, sam.held_ball, sam.is_on_floor(), sam.sliding, sam.carrying, sam.is_hanging(), sam.slope_deg, run.props.held])
	await _fp("ball_fp")
	sam.yaw = PI * 0.5
	await _frames(10)
	await _shot("ball_sam", sam.global_position + Vector3(-3.2, 1.8, 1.5), sam.global_position + Vector3.UP * 1.0)
	fwd = -me.global_basis.z
	mate.teleport(me.global_position + fwd * 6.0)
	mate.yaw = 0.0
	await _frames(30)
	me.throw_requested = true
	await _frames(12)
	var mid := me.global_position.lerp(mate.global_position, 0.5)
	await _shot("ball_flying", mid + Vector3(6, 2.5, 0), mid + Vector3.UP * 1.0)
	await _frames(10)
	await _shot("bonk", mid + Vector3(6, 2.5, 0), mate.global_position + Vector3.UP * 0.8)
	print("MESSSHOTS done · bonks %d" % run.props.bonks)
	get_tree().quit()


func _stand_in(peer: int, nm: String) -> Player:
	var c := Player.new()
	c.name = "P%d" % peer
	c.owner_peer = peer
	c.is_local = true
	c.has_camera = false
	c.use_input = false
	c.display_name = nm
	c.colour = Net.COLOURS[peer - 1]
	c.slide = run.slide
	run.add_child(c)
	run.climbers[peer] = c
	return c


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String, from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at)
	cam.current = true
	await _save(name)


func _fp(name: String) -> void:
	me.camera.current = true
	await _frames(10)
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("MESSSHOT %s" % name)
