class_name Player
extends CharacterBody3D
## A climber. Grip is stamina; wetness lowers max grip.
## On a slope you hold on while you have grip; at zero grip (or on slime) you slide.
## Grab (hold) catches ridges and ledge lips: hang, shimmy, pull up, or catch yourself mid-slide.
##
## Controllers (keyboard, tests, later bots) set the intent fields: input_dir, jump_requested,
## grab_held, scramble_held, slide_held, dive_requested.
##
## Networking (from Exhibit A's Actor): every climber has an owner peer. The owner simulates
## it and sends its state ~20x a second; everyone else plays it back through a SnapshotBuffer.
## Run progress (camps, summit) is decided by the host's Run, never by a climber.

# --- Movement
const WALK_SPEED := 4.5
const SCRAMBLE_MULT := 1.6           ## Shift: faster uphill, burns grip
const JUMP_VELOCITY := 4.8
const STEEP_DEG := 8.0               ## below this counts as flat (ledge, camp)
const MAX_SLIDE_SPEED := 18.0
const FLAT_SLIDE_DECEL := 25.0       ## how fast a slide stops on flat ground
const BRAKE_DECEL := 9.0             ## digging in while sliding (needs grip)
const BRAKE_DRAIN := 22.0
# --- Grip
const MAX_GRIP := 100.0
const GRIP_DRAIN := 6.0              ## per second on a 30° slope, dry, standing still
const GRIP_CLIMB_MULT := 1.8         ## extra drain while moving uphill
const SCRAMBLE_DRAIN_MULT := 2.5
const GRIP_REGEN_FLAT := 25.0
const GRIP_REGEN_STUCK := 4.0        ## jammed against a ridge with no grip left
const GRIP_RECOVER := 15.0           ## grip needed to stop sliding and hold again
const JUMP_GRIP_COST := 10.0
# --- Grabbing
const REACH := 1.5                   ## from your middle to a ridge, normal grab
const CATCH_REACH := 1.8             ## while sliding / diving / in the air
const HANG_DRAIN := 4.0
const SHIMMY_SPEED := 1.5
const PULL_UP_COST := 12.0
const CATCH_COST_PER_MS := 2.5       ## grip per m/s of speed when you catch yourself
const REGRAB_DELAY := 0.3
# --- Dive
const DIVE_SPEED := 8.0
const DIVE_LIFT := 3.0
const DIVE_COST := 15.0

const MOUSE_SENS := 0.0025
const SEND_INTERVAL := 0.05          ## 20 state packets a second
enum Flag { SLIDING = 1, HANGING = 2, DIVING = 4, EXHAUSTED = 8, SCRAMBLING = 16 }

var gravity := 9.8
var grip := MAX_GRIP
var wetness := 0.0                   ## 0..1
var surface := "dry"
var slope_deg := 0.0
var sliding := false
var diving := false
var exhausted := false               ## let go with no grip: no grabbing until GRIP_RECOVER
var hanging: GrabLine = null
var hang_offset := 0.0
var grab_target: GrabLine = null     ## what a grab would catch right now (for the HUD)

## Intent: x = strafe right, y = forward. Set from input, or by tests / bots.
var input_dir := Vector2.ZERO
var jump_requested := false
var grab_held := false
var scramble_held := false
var slide_held := false
var dive_requested := false
var use_input := true

var yaw := PI                        ## face +Z, up the slide
var pitch := 0.0
var camera: Camera3D

# Network
var owner_peer := 1
var is_local := true                 ## this machine simulates (and controls) this climber
var networked := false
var display_name := "Player"
var colour := Color(1.0, 0.35, 0.3)
var tp_epoch := 0                    ## bumped by every teleport; older packets are dropped
var net_flags := 0                   ## remote climbers: the owner's state flags
var net_pos := Vector3.INF           ## remote climbers: the newest position the owner sent
var _snaps := SnapshotBuffer.new()
var _send_timer := 0.0

var _regrab_timer := 0.0
var _dive_time := 0.0


func _ready() -> void:
	floor_max_angle = deg_to_rad(70)
	floor_snap_length = 0.4
	floor_constant_speed = true
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	collision_layer = 2   # players
	collision_mask = 1    # world only, for now (player-player contact comes with co-op moves)
	if is_local:
		camera = Camera3D.new()
		camera.position.y = 1.6
		camera.fov = 80
		add_child(camera)
		camera.current = true
	else:
		use_input = false
		_make_body()


## A simple stand-in body for other players: coloured capsule, goggles, name tag.
func _make_body() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.8
	body.mesh = cap
	body.position.y = 0.9
	body.material_override = mat
	add_child(body)
	var goggles := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.5, 0.14, 0.12)
	goggles.mesh = gm
	goggles.position = Vector3(0, 1.55, -0.32)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.1, 0.1, 0.15)
	goggles.material_override = gmat
	add_child(goggles)
	var tag := Label3D.new()
	tag.text = display_name
	tag.position.y = 2.2
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 48
	tag.outline_size = 10
	tag.modulate = colour.lightened(0.3)
	add_child(tag)


func max_grip() -> float:
	return MAX_GRIP * (1.0 - 0.5 * wetness)


## Where this climber really is as far as this machine knows: its own position for the
## local climber, the newest packet for others (playback runs ~0.1 s behind that).
func latest_position() -> Vector3:
	return global_position if is_local or net_pos == Vector3.INF else net_pos


func flags() -> int:
	if not is_local:
		return net_flags
	var f := 0
	if sliding: f |= Flag.SLIDING
	if hanging: f |= Flag.HANGING
	if diving: f |= Flag.DIVING
	if exhausted: f |= Flag.EXHAUSTED
	if scramble_held and slope_deg > STEEP_DEG and input_dir.y > 0.1: f |= Flag.SCRAMBLING
	return f


func state_name() -> String:
	if not is_local:
		for pair in [[Flag.HANGING, "HANGING"], [Flag.EXHAUSTED, "EXHAUSTED"], [Flag.DIVING, "DIVING"],
				[Flag.SLIDING, "SLIDING"], [Flag.SCRAMBLING, "SCRAMBLING"]]:
			if net_flags & pair[0]:
				return pair[1]
		return ""
	if hanging:
		return "HANGING"
	if exhausted:
		return "EXHAUSTED"
	if diving:
		return "DIVING"
	if sliding:
		return "SLIDING"
	if scramble_held and slope_deg > STEEP_DEG and input_dir.y > 0.1:
		return "SCRAMBLING"
	return ""


func teleport(pos: Vector3) -> void:
	tp_epoch += 1
	_send_timer = 0.0
	global_position = pos
	velocity = Vector3.ZERO
	sliding = false
	diving = false
	exhausted = false
	hanging = null


func reset_intent() -> void:
	input_dir = Vector2.ZERO
	jump_requested = false
	grab_held = false
	scramble_held = false
	slide_held = false
	dive_requested = false


func _unhandled_input(event: InputEvent) -> void:
	if not use_input:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -1.45, 1.45)


func _read_input() -> void:
	input_dir = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	jump_requested = jump_requested or Input.is_action_just_pressed("jump")
	dive_requested = dive_requested or Input.is_action_just_pressed("dive")
	grab_held = Input.is_action_pressed("grab")
	scramble_held = Input.is_action_pressed("scramble")
	slide_held = Input.is_action_pressed("slide")


func _physics_process(delta: float) -> void:
	if not is_local:
		_play_back()
		return
	if use_input:
		_read_input()
	rotation.y = yaw
	camera.rotation.x = pitch
	_regrab_timer = maxf(0.0, _regrab_timer - delta)

	if hanging:
		_hang(delta)
		jump_requested = false
		dive_requested = false
		_send_state(delta)
		return

	var on_floor := is_on_floor()
	var n := get_floor_normal() if on_floor else Vector3.UP
	slope_deg = rad_to_deg(n.angle_to(Vector3.UP)) if on_floor else 0.0
	if on_floor:
		surface = _floor_surface()
		wetness = clampf(wetness + Surfaces.WET_RATE.get(surface, 0.0) * delta, 0.0, 1.0)
	if diving:
		_dive_time += delta
		if on_floor and _dive_time > 0.2:
			diving = false

	var flat_basis := Basis(Vector3.UP, yaw)
	var wish := flat_basis * Vector3(input_dir.x, 0, -input_dir.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	wish *= WALK_SPEED

	if not on_floor or (diving and _dive_time < 0.2):
		velocity.y -= gravity * delta
		var air_control := 1.0 if diving else 3.0
		velocity.x = move_toward(velocity.x, wish.x, air_control * delta)
		velocity.z = move_toward(velocity.z, wish.z, air_control * delta)
	elif slope_deg > STEEP_DEG:
		_on_slope(n, wish, delta)
	else:
		_on_flat(wish, delta)

	if dive_requested and on_floor and not sliding and grip >= DIVE_COST:
		_dive(n if slope_deg > STEEP_DEG else Vector3.UP, flat_basis)
	elif jump_requested and on_floor and not sliding:
		velocity.y = JUMP_VELOCITY
		if slope_deg > STEEP_DEG:
			grip = maxf(0.0, grip - JUMP_GRIP_COST)
	jump_requested = false
	dive_requested = false

	grip = minf(grip, max_grip())
	move_and_slide()

	if exhausted and grip >= GRIP_RECOVER:
		exhausted = false
	grab_target = null if exhausted else _find_grab()
	if grab_held and grab_target and grip > 0.0 and _regrab_timer <= 0.0:
		_catch(grab_target)
	_send_state(delta)


# --- On the ground ---------------------------------------------------------

func _on_slope(n: Vector3, wish: Vector3, delta: float) -> void:
	var downhill := Vector3.DOWN.slide(n).normalized()
	var slip: float = Surfaces.SLIP.get(surface, 1.0) * sin(deg_to_rad(slope_deg))
	var can_hold := not (surface in Surfaces.NO_HOLD)
	var climbing := wish.dot(downhill) < -0.1
	var scrambling := scramble_held and climbing and not sliding

	if surface != "pad":
		var drain := GRIP_DRAIN * (1.0 + wetness) * (slope_deg / 30.0)
		if climbing:
			drain *= GRIP_CLIMB_MULT
		if scrambling:
			drain *= SCRAMBLE_DRAIN_MULT
		grip = maxf(0.0, grip - drain * delta)
	else:
		grip = minf(max_grip(), grip + GRIP_REGEN_FLAT * 0.5 * delta)

	if grip <= 0.0 or not can_hold or slide_held:
		sliding = true
	elif sliding and grip >= GRIP_RECOVER and velocity.length() < 1.0:
		sliding = false

	if sliding:
		velocity += downhill * gravity * maxf(slip, 0.3) * delta
		velocity += wish * 0.3 * delta    # a little steering
		# Let go of Slide (or slid by accident) with grip left: dig in to stop.
		if not slide_held and can_hold and grip >= GRIP_RECOVER:
			velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * delta)
			grip = maxf(0.0, grip - BRAKE_DRAIN * delta)
		if velocity.length() > MAX_SLIDE_SPEED:
			velocity = velocity.normalized() * MAX_SLIDE_SPEED
		# Jammed against a ridge: catch your breath slowly.
		if velocity.length() < 0.5 and can_hold:
			grip = minf(max_grip(), grip + GRIP_REGEN_STUCK * delta)
	else:
		# Holding on: you can move, but wet surfaces slow you and pull you down.
		var move := wish * (1.0 - 0.4 * minf(slip, 1.0))
		if scrambling:
			move *= SCRAMBLE_MULT
		velocity = move + downhill * slip * 1.5


func _on_flat(wish: Vector3, delta: float) -> void:
	grip = minf(max_grip(), grip + GRIP_REGEN_FLAT * delta)
	var horizontal := Vector3(velocity.x, 0, velocity.z)
	if sliding:
		horizontal = horizontal.move_toward(Vector3.ZERO, FLAT_SLIDE_DECEL * delta)
		if horizontal.length() < 1.0:
			sliding = false
	else:
		horizontal = horizontal.move_toward(wish, 40.0 * delta)
	velocity = Vector3(horizontal.x, 0, horizontal.z)


func _dive(n: Vector3, flat_basis: Basis) -> void:
	var forward := (flat_basis * Vector3.FORWARD).slide(n).normalized()
	velocity = forward * DIVE_SPEED + Vector3.UP * DIVE_LIFT
	grip -= DIVE_COST
	diving = true
	_dive_time = 0.0


# --- Grabbing ------------------------------------------------------------

func _middle() -> Vector3:
	return global_position + Vector3.UP * 0.9


## The best line to grab right now, or null. Normal grabs only reach lines above your
## feet; while sliding, diving or airborne you can also catch one you're passing.
func _find_grab() -> GrabLine:
	var catching := sliding or diving or not is_on_floor()
	var reach := CATCH_REACH if catching else REACH
	var min_uphill := -1.0 if catching else 0.2
	var best: GrabLine = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(GrabLine.GROUP):
		var line := node as GrabLine
		if line.uphill_of(global_position) < min_uphill:
			continue
		var d := line.distance_to(_middle())
		if d <= reach and d < best_d:
			best = line
			best_d = d
	return best


func _catch(line: GrabLine) -> void:
	var speed := velocity.length()
	if speed > 2.0:
		var cost := speed * CATCH_COST_PER_MS
		if grip < cost:
			grip = 0.0      # slipped through your fingers
			_regrab_timer = REGRAB_DELAY
			return
		grip -= cost
	hanging = line
	hang_offset = line.offset_of(global_position)
	velocity = Vector3.ZERO
	sliding = false
	diving = false


func _hang(delta: float) -> void:
	var line := hanging
	grip = maxf(0.0, grip - HANG_DRAIN * (1.0 + 0.5 * wetness) * delta)
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	hang_offset += input_dir.x * right.dot(line.axis) * SHIMMY_SPEED * delta
	hang_offset = clampf(hang_offset, -line.half_width + 0.3, line.half_width - 0.3)
	global_position = line.hang_point(hang_offset)
	velocity = Vector3.ZERO
	grab_target = line

	if grip <= 0.0:
		exhausted = true    # can't grab again until grip recovers
		_let_go(true)
	elif jump_requested and grip >= PULL_UP_COST:
		grip -= PULL_UP_COST
		global_position = line.top_point(hang_offset)
		velocity = -line.downhill * 1.5
		hanging = null
		_regrab_timer = REGRAB_DELAY
	elif slide_held:
		_let_go(true)
	elif not grab_held:
		_let_go(false)


func _let_go(slide: bool) -> void:
	hanging = null
	sliding = slide
	_regrab_timer = REGRAB_DELAY


func _floor_surface() -> String:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.3:
			var body := c.get_collider() as Node
			if body and body.has_meta("surface"):
				return body.get_meta("surface")
	return surface


# --- Network sync --------------------------------------------------------

func _send_state(delta: float) -> void:
	if not networked:
		return
	_send_timer -= delta
	if _send_timer > 0.0:
		return
	_send_timer = SEND_INTERVAL
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD
	_st.rpc(tp_epoch, SnapshotBuffer.now(), global_position, velocity, yaw, look, flags(), grip)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _st(epoch: int, t: float, pos: Vector3, vel: Vector3, yaw_value: float, look: Vector3, f: int, grip_value: float) -> void:
	if multiplayer.get_remote_sender_id() != owner_peer:
		return  # only the owner may move this climber
	if epoch < tp_epoch:
		return  # sent before a teleport we've already applied
	if epoch > tp_epoch:
		tp_epoch = epoch  # owner teleported: drop the old path, don't glide across
		_snaps.clear()
	_snaps.push(t, pos, vel, yaw_value, look)
	net_pos = pos
	net_flags = f
	grip = grip_value


func _play_back() -> void:
	var s := _snaps.sample()
	if s.is_empty():
		return
	global_position = s[0]
	velocity = s[1]
	yaw = s[2]
	rotation.y = yaw
	var look: Vector3 = s[3]
	pitch = asin(clampf(look.y, -1.0, 1.0))
