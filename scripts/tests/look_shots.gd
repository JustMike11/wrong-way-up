class_name LookShots
extends Node
## `godot -- --map=big_slide --seed=42 --lookshots=DIR` (needs a display), ~1 min: a line-up
## of climbers in silly looks at the start pool, the changing hut, a present, the wardrobe
## screen, and your own arms in costume.

const LINEUP := [
	{"outfit": "banana_suit", "hat": "", "face": "googly_goggles", "arms": "armbands", "skin": Color("7a4a2c"), "eyes": "wide", "mouth": "grin"},
	{"outfit": "shark_suit", "hat": "", "face": "heart_shades", "arms": "giant_armbands", "skin": Color("f2c4a2"), "mouth": "open"},
	{"outfit": "bikini", "hat": "crown", "face": "heart_shades", "arms": "duck_armbands", "skin": Color("4f2e1d"), "hair": "braids", "hair_colour": Color("1e1a17"), "mouth": "smile"},
	{"outfit": "budgie_smugglers", "hat": "traffic_cone", "face": "disguise_glasses", "arms": "", "skin": Color("e2a57c"), "hair": "pigtails", "hair_colour": Color("a6402a"), "eyes": "happy"},
	{"outfit": "stripy_swimsuit", "hat": "", "face": "snorkel_mask", "arms": "", "skin": Color("95603d"), "hair": "afro", "hair_colour": Color("3b2a1e"), "eyes": "ovals"},
	{"outfit": "flamingo_float", "hat": "", "face": "", "arms": "armbands", "skin": Color("c58a5c"), "hair": "locs", "hair_colour": Color("1e1a17"), "eyes": "sleepy", "mouth": "smirk"},
	{"outfit": "board_shorts", "hat": "rubber_chicken", "face": "", "arms": "", "skin": Color("f6d3b8"), "hair": "bun", "hair_colour": Color("d8b06a"), "mouth": "grin"},
	{"outfit": "rash_vest", "hat": "", "face": "", "arms": "duck_armbands", "skin": Color("6e4229"), "hair": "puffs", "hair_colour": Color("c0508a"), "eyes": "dots", "mouth": "grin", "colours": {"outfit:Vest": Color("e8c84a")}},
]

var out_dir := "/tmp/looks"
var run: Run
var cam: Camera3D


func _ready() -> void:
	Cosmetics.save_path = "user://lookshots_wardrobe.cfg"
	DirAccess.make_dir_recursive_absolute(out_dir)
	for i in 4:
		await get_tree().process_frame
	run = get_parent().get_node("Run") as Run
	var me := run.local
	me.use_input = false
	cam = Camera3D.new()
	cam.fov = 50
	run.add_child(cam)
	var base := run.slide.spawn - Vector3.UP * 1.2
	var mates: Array[Player] = []
	for i in LINEUP.size():
		var c := Player.new()
		c.name = "P%d" % (i + 2)
		c.owner_peer = i + 2
		c.is_local = true
		c.has_camera = false
		c.use_input = false
		c.display_name = ["Sam", "Alex", "Jo", "Kit", "Mo", "Ash", "Lou", "Raf"][i]
		c.colour = Net.COLOURS[i % Net.COLOURS.size()]
		c.slide = run.slide
		c.look = LINEUP[i]
		run.add_child(c)
		run.climbers[c.owner_peer] = c
		mates.append(c)
	me.teleport(base + Vector3(-12, 1, -12))
	for i in mates.size():
		mates[i].teleport(base + Vector3((i - 3.5) * 1.3 - 1.0, 0.2, -4.0))
		mates[i].yaw = 0.0   # facing -Z... turn them to face the camera (+Z is up the slide)
	await _frames(40)
	for c in mates:
		c.yaw = PI
	await _frames(10)
	var mid := base + Vector3(-1.0, 1.0, -4.0)
	await _shot("lineup", mid + Vector3(0, 0.6, 7.5), mid)
	await _shot("lineup_left", mid + Vector3(-2.6, 0.4, 3.2), mid + Vector3(-3.0, 0.1, 0))
	for k in [2, 5, 7]:
		var head: Vector3 = mates[k].global_position + Vector3.UP * 1.65
		await _shot("face_%d" % k, head + Vector3(0.25, 0.05, 1.0), head)
	await _shot("lineup_back", mid + Vector3(0, 0.8, -6.5), mid)
	await _shot("lineup_side", mid + Vector3(-9.5, 0.3, 1.5), mid + Vector3(-3.5, 0, 0))
	await _shot("lineup_right", mid + Vector3(2.6, 0.4, 3.2), mid + Vector3(3.0, 0.1, 0))
	# The changing hut and a present.
	var hut_front: Vector3 = run.hut.to_global(Vector3(0, 1.3, -4.0))
	await _shot("changing_hut", hut_front + Vector3(1.5, 0.6, 0), run.hut.to_global(Vector3(0, 1.1, 0)))
	var spot: Vector3 = run.prizes.spots[0]
	await _shot("present", spot + Vector3(2.0, 0.8, -2.5), spot)
	# The wardrobe screen.
	me.teleport(run.hut.to_global(Vector3(0, 0.3, 0)))
	await _frames(10)
	me.set_look(LINEUP[0])
	run.open_wardrobe()
	await _frames(30)
	await _save("wardrobe")
	run.wardrobe.close()
	await _frames(5)
	# First person in the shark suit with giant armbands.
	me.set_look(LINEUP[1])
	me.teleport(base + Vector3(0, 1, -4))
	me.yaw = PI
	me.pitch = -0.2
	me.camera.current = true
	await _frames(30)
	await _save("fp_shark")
	print("LOOKSHOTS done")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(name: String, from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at)
	cam.current = true
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
	print("LOOKSHOT %s" % name)
