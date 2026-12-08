extends Node3D
## Sets up a run: picks the map and seed, builds the slide, spawns the player.
## Command line (after --):  --map=<id>  --seed=<n>  --selftest  --maptest

const Hud := preload("res://scripts/hud.gd")

var args := {}
var map: MapDef
var seed_value := 0
var slide: SlideBuilder
var player: Player
var checkpoint := Vector3.ZERO
var current_zone := 0
var finished := false


func _ready() -> void:
	_parse_args()
	_setup_input()
	if args.has("maptest"):
		_maptest()
		return
	var map_id: String = args.get("map", Maps.DEFAULT)
	map = Maps.by_id(map_id)
	seed_value = int(args["seed"]) if args.has("seed") else Maps.daily_seed(map.id)
	_build_world()
	if args.has("selftest"):
		_selftest()


func zone_title() -> String:
	if finished:
		return "Summit!"
	return map.zones[current_zone].title


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = map.sky_top
	sky_mat.sky_horizon_color = map.sky_horizon
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	sun.shadow_enabled = true
	add_child(sun)

	slide = SlideBuilder.new()
	add_child(slide)
	slide.build(map, seed_value)
	slide.camp_reached.connect(_on_camp)
	slide.summit_reached.connect(_on_summit)

	player = Player.new()
	player.gravity = map.gravity
	add_child(player)
	checkpoint = slide.spawn
	player.teleport(slide.spawn)

	var hud := Hud.new()
	hud.player = player
	hud.main = self
	add_child(hud)
	print("Wrong Way Up · %s · seed %d · %d segments · %d m tall" % [
		map.title, seed_value, slide.segments.size(), int(slide.height())])


func _physics_process(_delta: float) -> void:
	if player and player.global_position.y < checkpoint.y - 30.0:
		# Fell off the course: back to the team's last camp.
		player.teleport(checkpoint)


func _on_camp(zone_index: int, respawn: Vector3) -> void:
	if zone_index + 1 > current_zone:
		current_zone = zone_index + 1
		checkpoint = respawn
		print("Camp reached: entering %s" % map.zones[current_zone].title)


func _on_summit() -> void:
	if not finished:
		finished = true
		print("Summit reached!")


# --- setup ---------------------------------------------------------------

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--")
		if "=" in s:
			var kv := s.split("=", true, 1)
			args[kv[0]] = kv[1]
		else:
			args[s] = true


func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


# --- tests ---------------------------------------------------------------

## Build every map with several seeds and check the courses make sense.
func _maptest() -> void:
	var ok := true
	for m in Maps.all():
		for s in [1, 2, 3, 42, 777]:
			var b := SlideBuilder.new()
			add_child(b)
			b.build(m, s)
			var expected_segments := 0
			for z in m.zones:
				expected_segments += z.segments
			var checks := {
				"has zones": m.zones.size() > 0,
				"segment count": b.segments.size() == expected_segments,
				"one camp per zone gap": b.camps.size() == m.zones.size() - 1,
				"goes up": b.height() > 50.0,
				"camps climb": _camps_climb(b),
			}
			for name in checks:
				if not checks[name]:
					ok = false
					print("FAIL %s seed %d: %s" % [m.id, s, name])
			b.free()
		print("map %-14s ok  (%d zones)" % [m.id, m.zones.size()])
	print("MAPTEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


func _camps_climb(b: SlideBuilder) -> bool:
	var last := b.spawn.y
	for c in b.camps:
		if c.respawn.y <= last:
			return false
		last = c.respawn.y
	return b.summit.y > last


## Scripted checks of the grip / slide rules on the real course.
func _selftest() -> void:
	player.use_input = false
	var results := {}
	var seg := _find_segment("wet")

	# 1. Holding on and climbing drains grip.
	_place(seg, 0.5)
	player.input_dir = Vector2(0, 1)
	await _frames(120)
	results["climbing drains grip"] = player.grip < 95.0

	# 2. With no grip on a wet slope you slide down.
	_place(seg, 0.8)
	player.input_dir = Vector2.ZERO
	player.grip = 0.0
	player.wetness = 1.0
	var y0 := player.global_position.y
	await _frames(240)
	results["no grip = slide down"] = player.global_position.y < y0 - 2.0

	# 3. The slide eventually stops (a ridge, ledge, camp or the pool).
	await _frames(900)
	results["slide comes to rest"] = player.velocity.length() < 1.0
	results["never below the pool"] = player.global_position.y > slide.spawn.y - 2.0

	# 4. Resting on flat ground restores grip.
	player.teleport(slide.spawn)
	player.grip = 10.0
	await _frames(120)
	results["flat ground restores grip"] = player.grip > 30.0

	# 5. Reaching a camp sets the checkpoint.
	if slide.camps.size() > 0:
		player.teleport(slide.camps[0].respawn)
		await _frames(30)
		results["camp sets checkpoint"] = current_zone == 1 and checkpoint == slide.camps[0].respawn

	var ok := true
	for name in results:
		print("%s  %s" % ["PASS" if results[name] else "FAIL", name])
		ok = ok and results[name]
	print("SELFTEST %s" % ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)


func _find_segment(surface: String) -> Dictionary:
	for s in slide.segments:
		if s.surface == surface:
			return s
	return slide.segments[slide.segments.size() / 2]


func _place(seg: Dictionary, t: float) -> void:
	var a: Vector3 = seg.a
	var b: Vector3 = seg.b
	player.teleport(a.lerp(b, t) + seg.normal * 0.3)
	player.grip = Player.MAX_GRIP
	player.wetness = 0.0


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
