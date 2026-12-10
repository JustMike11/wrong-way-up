class_name Player
extends CharacterBody3D
## A climber. Grip is stamina for hanging on and scrambling.
## The slide is slippery everywhere: you never stand still on it. Keep pushing uphill to keep
## your footing (walking just about holds your ground; Shift scrambles up in bursts that burn
## grip). Stop pushing, run out of grip, or step on slime and you slide, and only something to
## grab (E), a safe spot (grip mat, bump, shelf, ledge) or a teammate will stop you.
## Grab (hold) catches ridges and ledge lips: hang, shimmy, pull up, or catch yourself mid-slide.
## Co-op: grab a teammate (chains), climb over them, brace (Q) so they can jump off you,
## haul a hanging teammate up onto a ledge, or catch a teammate sliding past.
##
## Controllers (keyboard, tests, later bots) set the intent fields: input_dir, jump_requested,
## grab_held, scramble_held, slide_held, dive_requested.
##
## Networking (from Exhibit A's Actor): every climber has an owner peer. The owner simulates
## it and sends its state ~20x a second; everyone else plays it back through a SnapshotBuffer.
## Run progress (camps, summit) is decided by the host's Run, never by a climber.
## Co-op moves between climbers are messages to the other climber's owner (`_tell`), who
## applies them to their own climber, so each climber still has exactly one simulator.

# --- Movement
const WALK_SPEED := 5.5
const SCRAMBLE_MULT := 1.0           ## Shift: full speed uphill (of WALK_SPEED), burns grip fast
const JUMP_VELOCITY := 4.8
const STEEP_DEG := 8.0               ## below this counts as flat (ledge, camp)
const MAX_SLIDE_SPEED := 18.0
const SLIDE_BOOST := 1.6             ## sliding downhill speeds up this much faster than real gravity
const FOOT_MULT := 0.5                ## walking uphill on the slide: a fraction of WALK_SPEED...
const CREEP_SPEED := 1.7              ## ...against this downhill creep (m/s at 20°, wet): slow going
const FOOTING_TIME := 0.35            ## stop pushing uphill this long and your feet go
const SLIDE_STEER := 2.5              ## m/s² sideways while sliding
const FLAT_SLIDE_DECEL := 25.0       ## how fast a slide stops on flat ground
const BRAKE_DECEL := 9.0             ## digging in while sliding (needs grip)
const BRAKE_DRAIN := 22.0
# --- Grip
const MAX_GRIP := 100.0
const FOOT_DRAIN := 5.0              ## per second keeping your footing on a 20° slope
const SCRAMBLE_DRAIN_MULT := 3.5     ## scrambling: about 5 s from a full bar on a steep bit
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
# --- Co-op
const PLAYER_REACH := 1.6            ## grab a teammate's legs from your middle
const HANG_BELOW_PLAYER := 1.3       ## how far down the slope you hang from a teammate
const LOAD_DRAIN := 5.0              ## extra grip/s for each teammate hanging on you
const CLIMB_OVER_COST := 14.0
const STEPPED_ON_COST := 8.0         ## what being climbed over costs the anchor
const BRACE_DRAIN := 3.0
const BOOST_RANGE := 1.5
const BOOST_UP := 6.5                ## jump off a bracing teammate: up...
const BOOST_ALONG := 4.0             ## ...and up the slope
const BOOST_COST := 12.0             ## what a boost costs the one bracing
const HAUL_RANGE := 3.0
const HAUL_COST := 25.0
const CATCH_PLAYER_RANGE := 2.0
const CATCH_PLAYER_COOLDOWN := 0.6
const BOUNCE_VELOCITY := 6.0         ## landing on something bouncy (big balls) throws you back up
const KNOCK_COOLDOWN := 0.5          ## a hazard can't hit you again straight away
# --- Messing about
const CARRY_RANGE := 1.7             ## pick up a teammate (or a beach ball) this close, on flat ground
const CARRY_SPEED := 0.7             ## walking with someone over your head
const THROW_SPEED := 9.0             ## throwing a teammate: forwards...
const THROW_LIFT := 5.0              ## ...and up
const BALL_THROW := 14.0             ## throwing a beach ball
const FLOP_TIME := 1.6               ## go limp this long after a punch, a bonk or being thrown
const FLOP_FALL := 0.9               ## ...and while falling free for longer than this

const MOUSE_SENS := 0.0025
const EYE_HEIGHT := 1.6
const HANG_EYE_HEIGHT := 1.0         ## hanging on a teammate: eyes lower
const SEND_INTERVAL := 0.05          ## 20 state packets a second
enum Flag { SLIDING = 1, HANGING = 2, DIVING = 4, EXHAUSTED = 8, SCRAMBLING = 16, BRACING = 32, CARRYING = 64, CARRIED = 128, FLOPPY = 256, AIRBORNE = 512 }
const GROUP := "climbers"

var gravity := 9.8
var grip := MAX_GRIP
var surface := "dry"
var slope_deg := 0.0
var sliding := false
var diving := false
var exhausted := false               ## let go with no grip: no grabbing until GRIP_RECOVER
var hanging: GrabLine = null
var hang_offset := 0.0
var grab_target: Node = null         ## what a grab would catch now: a GrabLine or a Player (HUD)
var hanging_player: Player = null    ## the teammate you're hanging on (chains)
var bracing := false                 ## crouched so a teammate can jump off you
var slide: SlideBuilder              ## the course (for slope directions); set by Run

## Intent: x = strafe right, y = forward. Set from input, or by tests / bots.
var input_dir := Vector2.ZERO
var jump_requested := false
var grab_held := false
var scramble_held := false
var slide_held := false
var dive_requested := false
var brace_held := false
var grab_pressed := false            ## grab went down this frame (haul / catch a teammate)
var use_input := true
var has_camera := true               ## false for extra local climbers (tests, stand-ins)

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
var net_holding := 0                 ## remote climbers: peer of the teammate they hang on (0 = none)
var _snaps := SnapshotBuffer.new()
var _send_timer := 0.0

var _regrab_timer := 0.0
var _dive_time := 0.0
var _catch_cooldown := 0.0
var _air_time := 0.0                 ## just jumped: airborne, even if still touching the slope
var _held := false                   ## caught by a teammate: they hold you, no need to hold grab
var _knock_timer := 0.0
var _slip_timer := 0.0               ## how long you've not been pushing uphill
var air_time := 0.0                  ## how long you've been falling free (not on anything)
var last_ground_y := 0.0             ## where you last stood (or hung)
var _climbed: GrabLine = null        ## the line you just pulled up over: not grabbable for a moment
var carrying: Player = null          ## the teammate over your head
var carried_by: Player = null        ## the teammate carrying you
var held_ball := -1                  ## the beach ball in your hands (Props sets this)
var look := Cosmetics.DEFAULT_LOOK.duplicate()   ## what you're wearing (Run sets it; host-agreed)
var in_hut := false                  ## standing in the changing hut (Run sets this): E opens the wardrobe
signal wardrobe_requested
var _fp_arms: FirstPersonArms
var throw_requested := false
var _carry_check := 0.0              ## how long since we picked them up (they must say yes)
var _flop_timer := 0.0               ## limp (ragdoll) for this long
var _climbed_timer := 0.0
var knocks := 0                      ## times a hazard has hit this climber (tests, stats)
var bounces := 0
var _body: ClimberBody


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
	collision_mask = 1    # world only: co-op moves are explicit, so climbers don't shove each other
	add_to_group(GROUP)
	if not is_local:
		use_input = false
	if is_local and has_camera:
		camera = Camera3D.new()
		camera.position.y = EYE_HEIGHT
		camera.fov = 80
		add_child(camera)
		camera.current = true
		_fp_arms = FirstPersonArms.new(self)
		add_child(_fp_arms)   # follows the camera itself (top level, trailing)
	else:
		_make_body()


## The body other players see (scripts/climber/climber_body.gd), and a name tag.
func _make_body() -> void:
	_body = ClimberBody.new(self)
	add_child(_body)
	var tag := Label3D.new()
	tag.text = display_name
	tag.position.y = 2.2
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 48
	tag.outline_size = 10
	tag.modulate = colour.lightened(0.3)
	add_child(tag)


func max_grip() -> float:
	return MAX_GRIP


## Where this climber really is as far as this machine knows: its own position for the
## local climber, the newest packet for others (playback runs ~0.1 s behind that).
func latest_position() -> Vector3:
	return global_position if is_local or net_pos == Vector3.INF else net_pos


func is_hanging() -> bool:
	return hanging != null or hanging_player != null


## Peer of the teammate this climber hangs on, 0 if none (works for remote climbers too).
func holding_peer() -> int:
	if not is_local:
		return net_holding
	return hanging_player.owner_peer if hanging_player else 0


## How many teammates are hanging on this climber right now.
func load_count() -> int:
	var n := 0
	for c in get_tree().get_nodes_in_group(GROUP):
		if c != self and (c as Player).holding_peer() == owner_peer:
			n += 1
	return n


func flags() -> int:
	if not is_local:
		return net_flags
	var f := 0
	if sliding: f |= Flag.SLIDING
	if is_hanging(): f |= Flag.HANGING
	if bracing: f |= Flag.BRACING
	if diving: f |= Flag.DIVING
	if exhausted: f |= Flag.EXHAUSTED
	if carrying: f |= Flag.CARRYING
	if carried_by: f |= Flag.CARRIED
	if _flop_timer > 0.0 or air_time > FLOP_FALL: f |= Flag.FLOPPY
	if not is_on_floor() and not is_hanging() and not hanging_player and not carried_by: f |= Flag.AIRBORNE
	if scramble_held and slope_deg > STEEP_DEG and input_dir.y > 0.1: f |= Flag.SCRAMBLING
	return f


func state_name() -> String:
	if not is_local:
		for pair in [[Flag.HANGING, "HANGING"], [Flag.BRACING, "BRACING"], [Flag.EXHAUSTED, "EXHAUSTED"], [Flag.DIVING, "DIVING"],
				[Flag.SLIDING, "SLIDING"], [Flag.SCRAMBLING, "SCRAMBLING"]]:
			if net_flags & pair[0]:
				return pair[1]
		return ""
	if hanging_player:
		return "ON %s" % hanging_player.display_name.to_upper()
	if hanging:
		return "HANGING"
	if bracing:
		return "BRACING"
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
	hanging_player = null
	_held = false
	bracing = false
	_climbed = null        # a new place: any line is fair game again
	_slip_timer = 0.0      # and fresh footing
	air_time = 0.0
	last_ground_y = pos.y
	_knock_timer = 0.0
	_flop_timer = 0.0
	carrying = null
	carried_by = null


func reset_intent() -> void:
	input_dir = Vector2.ZERO
	jump_requested = false
	grab_held = false
	scramble_held = false
	slide_held = false
	dive_requested = false
	brace_held = false
	grab_pressed = false
	throw_requested = false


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
	grab_pressed = grab_pressed or Input.is_action_just_pressed("grab")
	brace_held = Input.is_action_pressed("brace")
	scramble_held = Input.is_action_pressed("scramble")
	slide_held = Input.is_action_pressed("slide")
	throw_requested = throw_requested or Input.is_action_just_pressed("throw")


func _physics_process(delta: float) -> void:
	if not is_local:
		_play_back()
		return
	if use_input:
		_read_input()
	rotation.y = yaw
	if camera:
		camera.rotation.x = pitch
		camera.position = camera.position.lerp(_eye_spot(), 1.0 - exp(-10.0 * delta))
	_regrab_timer = maxf(0.0, _regrab_timer - delta)
	_catch_cooldown = maxf(0.0, _catch_cooldown - delta)
	_air_time = maxf(0.0, _air_time - delta)
	_knock_timer = maxf(0.0, _knock_timer - delta)
	_flop_timer = maxf(0.0, _flop_timer - delta)
	_climbed_timer = maxf(0.0, _climbed_timer - delta)
	if is_on_floor() or is_hanging() or hanging_player or _held or carried_by:
		air_time = 0.0
		last_ground_y = global_position.y
	else:
		air_time += delta

	# Teammates hanging on you drain your grip (less when you're standing on flat ground).
	var load := load_count()
	if load > 0:
		var flat := is_on_floor() and slope_deg <= STEEP_DEG and not is_hanging()
		grip = maxf(0.0, grip - LOAD_DRAIN * load * (0.4 if flat else 1.0) * delta)

	if carried_by:
		_be_carried()
		_send_state(delta)
		_pose_body()
		return

	if is_hanging():
		bracing = false
		_hang(delta)
		_try_catch_teammate()
		jump_requested = false
		dive_requested = false
		grab_pressed = false
		_send_state(delta)
		_pose_body()
		return

	var on_floor := is_on_floor()
	var n := get_floor_normal() if on_floor else Vector3.UP
	slope_deg = rad_to_deg(n.angle_to(Vector3.UP)) if on_floor else 0.0
	if on_floor:
		surface = _floor_surface()
	if diving:
		_dive_time += delta
		if on_floor and _dive_time > 0.2:
			diving = false

	var flat_basis := Basis(Vector3.UP, yaw)
	var wish := flat_basis * Vector3(input_dir.x, 0, -input_dir.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	wish *= WALK_SPEED * (CARRY_SPEED if carrying else 1.0)
	bracing = brace_held and on_floor and not sliding and not carrying
	if bracing:
		wish = Vector3.ZERO
		if slope_deg > STEEP_DEG:
			grip = maxf(0.0, grip - BRACE_DRAIN * delta)

	if not on_floor or (diving and _dive_time < 0.2) or _air_time > 0.0:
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
	elif jump_requested and on_floor and not bracing and (not sliding or grip >= JUMP_GRIP_COST):
		# You can jump mid-slide too: a leap for something to grab.
		var base := _bracing_teammate()
		_air_time = 0.15
		if base:
			_boost_off(base)
		else:
			velocity.y = JUMP_VELOCITY
			if slope_deg > STEEP_DEG:
				grip = maxf(0.0, grip - JUMP_GRIP_COST)
	jump_requested = false
	dive_requested = false

	grip = minf(grip, max_grip())
	var falling := velocity.y
	move_and_slide()
	_bounce(falling)

	if exhausted and grip >= GRIP_RECOVER:
		exhausted = false
	_carry_update(delta)
	if grab_pressed and (carrying or held_ball >= 0):
		_drop()
	elif grab_pressed and in_hut:
		wardrobe_requested.emit()
	elif grab_pressed and (on_floor or air_time < 0.15) and slope_deg <= STEEP_DEG and not sliding:
		# (air_time: standing still, the floor contact can flicker for a frame)
		if not _try_pick_up():
			_try_haul()
	if throw_requested:
		_throw()
	throw_requested = false
	_try_catch_teammate()
	grab_pressed = false
	grab_target = null if exhausted or carrying or held_ball >= 0 else _find_grab()
	if grab_held and grab_target and grip > 0.0 and _regrab_timer <= 0.0 and not bracing:
		_catch(grab_target)
	_send_state(delta)
	_pose_body()


# --- On the ground ---------------------------------------------------------

func _on_slope(n: Vector3, wish: Vector3, delta: float) -> void:
	var downhill := Vector3.DOWN.slide(n).normalized()
	var steep := sin(deg_to_rad(slope_deg)) / sin(deg_to_rad(20.0))   # 1.0 at 20°
	if surface == "pad":
		# Grip mat (or a bump): solid footing, catch your breath.
		grip = minf(max_grip(), grip + GRIP_REGEN_FLAT * 0.6 * delta)
		sliding = false
		_slip_timer = 0.0
		velocity = wish
		return
	var slip: float = Surfaces.SLIP.get(surface, 1.0)
	var can_hold := not (surface in Surfaces.NO_HOLD)
	var push := wish.dot(-downhill) / WALK_SPEED        # how hard you're heading uphill
	if bracing:
		# Dug in so a teammate can jump off you: you hold, but it costs.
		sliding = false
		velocity = Vector3.ZERO
		grip = maxf(0.0, grip - BRACE_DRAIN * 3.0 * delta)
		return

	if not sliding:
		_slip_timer = _slip_timer + delta if push < 0.3 else 0.0
		if grip <= 0.0 or not can_hold or slide_held or _slip_timer > FOOTING_TIME:
			sliding = true
	elif can_hold and not slide_held and grip >= GRIP_RECOVER and push > 0.3 and velocity.length() < 0.8:
		sliding = false      # jammed against something: back on your feet
		_slip_timer = 0.0

	if sliding:
		# Picking up speed downhill is boosted (fast and fun); coasting uphill over a crest is plain physics.
		var boost := SLIDE_BOOST if velocity.dot(downhill) >= 0.0 else 1.0
		velocity += downhill * gravity * maxf(slip * sin(deg_to_rad(slope_deg)) * boost, 0.25) * delta
		velocity += (wish - downhill * wish.dot(downhill)).limit_length(1.0) * SLIDE_STEER * delta
		if velocity.length() > MAX_SLIDE_SPEED:
			velocity = velocity.normalized() * MAX_SLIDE_SPEED
		if velocity.length() < 0.5 and can_hold:
			grip = minf(max_grip(), grip + GRIP_REGEN_STUCK * delta)
		return

	# Keeping your footing: walk and you about hold your ground, scramble and you climb.
	var scrambling := scramble_held and push > 0.3
	velocity = wish * (SCRAMBLE_MULT if scrambling else FOOT_MULT) + downhill * CREEP_SPEED * slip * steep
	# Steeper costs more, but gently: a steep run-up still leaves grip for the jump and pull-up.
	grip = maxf(0.0, grip - FOOT_DRAIN * sqrt(steep) * (SCRAMBLE_DRAIN_MULT if scrambling else 1.0) * delta)


func _on_flat(wish: Vector3, delta: float) -> void:
	grip = minf(max_grip(), grip + GRIP_REGEN_FLAT * delta)
	var horizontal := Vector3(velocity.x, 0, velocity.z)
	if sliding:
		# Ledges, camps and mats stop a slide; a wet dip between rollers keeps your speed.
		var slip: float = Surfaces.SLIP.get(surface, 1.0) if surface in ["wet", "ice", "slime"] else 0.0
		horizontal = horizontal.move_toward(Vector3.ZERO, FLAT_SLIDE_DECEL / (1.0 + 5.0 * slip) * delta)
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


## The best thing to grab right now (a GrabLine or a teammate), or null. Normal grabs only
## reach things above your feet; while sliding, diving or airborne you can also catch one
## you're passing.
func _find_grab() -> Node:
	var catching := sliding or diving or not is_on_floor()
	var reach := CATCH_REACH if catching else REACH
	var min_uphill := -1.0 if catching else 0.2
	var best: Node = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(GROUP):
		var c := node as Player
		if c == self or c.holding_peer() == owner_peer or c.flags() & Flag.SLIDING:
			continue  # not yourself, not someone hanging on you, not someone sliding away
		var feet := c.global_position + Vector3.UP * 0.3
		if (feet - global_position).dot(-downhill_here()) < min_uphill:
			continue
		var d := feet.distance_to(_middle())
		if d <= PLAYER_REACH and d < best_d:
			best = c
			best_d = d
	for node in get_tree().get_nodes_in_group(GrabLine.GROUP):
		var line := node as GrabLine
		if line.uphill_of(global_position) < min_uphill:
			continue
		if line == _climbed and _climbed_timer > 0.0:
			continue   # just pulled up over it
		if line.kind == "lip" and (global_position - line.global_position).dot(line.climb) > 0.15:
			continue   # already on top of that ledge
		var d := line.distance_to(_middle())
		if d <= reach and d < best_d:
			best = line
			best_d = d
	return best


func _catch(target: Node) -> void:
	var speed := velocity.length()
	if speed > 2.0:
		var cost := speed * CATCH_COST_PER_MS
		if grip < cost:
			grip = 0.0      # slipped through your fingers
			_regrab_timer = REGRAB_DELAY
			return
		grip -= cost
	if target is Player:
		hanging_player = target
		hanging = null
	else:
		hanging = target
		hanging_player = null
		hang_offset = hanging.offset_of(global_position)
	velocity = Vector3.ZERO
	sliding = false
	diving = false


func _hang(delta: float) -> void:
	if _held:
		# A teammate caught you and is holding you: catch your breath.
		grip = minf(max_grip(), grip + GRIP_REGEN_STUCK * delta)
	else:
		grip = maxf(0.0, grip - HANG_DRAIN * delta)
	if hanging_player:
		_hang_on_player()
		return
	var line := hanging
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
		# Onto the top: over a ledge edge that's forwards, not up (straight up just drops you
		# back onto the edge you came over).
		velocity = (line.climb if line.kind == "lip" else -line.downhill) * 1.5
		hanging = null
		_regrab_timer = REGRAB_DELAY
		_climbed = line
		_climbed_timer = 1.0
	elif slide_held:
		_let_go(true)
	elif not grab_held:
		_let_go(false)


## Hanging on a teammate: you follow them, wherever they go (that's how chains fall).
func _hang_on_player() -> void:
	var anchor := hanging_player
	if not is_instance_valid(anchor):
		_let_go(true)
		return
	var down := downhill_at(anchor.global_position)
	global_position = anchor.global_position + down * HANG_BELOW_PLAYER + Vector3.UP * 0.05
	velocity = Vector3.ZERO
	grab_target = anchor
	if grab_held and grip > 0.0:
		_held = false   # you've got hold of them yourself now
	if grip <= 0.0 and not _held:
		exhausted = true
		_let_go(true)
	elif jump_requested and grip >= CLIMB_OVER_COST:
		# Climb over them: you end up just above, they pay for being stood on.
		grip -= CLIMB_OVER_COST
		global_position = anchor.global_position - down * 0.9 + Vector3.UP * 0.3
		velocity = -down * 1.5
		hanging_player = null
		_held = false
		_regrab_timer = REGRAB_DELAY
		_tell(anchor, &"_stepped_on", owner_peer)
	elif slide_held:
		_let_go(true)
	elif not grab_held and not _held:
		_let_go(false)


# --- Hazards -------------------------------------------------------------

## Hit by a hazard (sweeper arm, punch, wrecking ball...): let go of whatever you hold and get
## thrown. Only the climber's owner calls this; everyone else sees the result in its sync.
func knock(impulse: Vector3) -> bool:
	if _knock_timer > 0.0:
		return false
	_knock_timer = KNOCK_COOLDOWN
	_flop_timer = FLOP_TIME
	knocks += 1
	if is_hanging():
		_let_go(true)
	velocity = impulse
	sliding = true
	diving = false
	_air_time = 0.3
	return true


## Landing on something bouncy throws you back up, keeping your speed along the ground.
func _bounce(falling: float) -> void:
	if falling > -1.5:
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i).get_collider() as Node
		if hit and hit.has_meta("bounce"):
			velocity.y = float(hit.get_meta("bounce"))
			_air_time = 0.15
			sliding = false
			bounces += 1
			return


func _let_go(slide: bool) -> void:
	_held = false
	hanging = null
	hanging_player = null
	sliding = slide
	_regrab_timer = REGRAB_DELAY


# --- Co-op --------------------------------------------------------------

## Down-the-slope direction where you are (from the course; straight down +Z otherwise).
func downhill_here() -> Vector3:
	return downhill_at(global_position)


func downhill_at(pos: Vector3) -> Vector3:
	if slide:
		return slide.downhill_at(pos)
	return Vector3(0, -0.4, -0.92).normalized()


func _teammates() -> Array[Player]:
	var out: Array[Player] = []
	for n in get_tree().get_nodes_in_group(GROUP):
		if n != self:
			out.append(n as Player)
	return out


static func find(tree: SceneTree, peer: int) -> Player:
	for n in tree.get_nodes_in_group(GROUP):
		if (n as Player).owner_peer == peer:
			return n
	return null


## Send a co-op message to the climber's owner (or just do it, if we simulate it here).
func _tell(target: Player, method: StringName, arg: Variant) -> void:
	if target.is_local:
		target.call(method, arg)
	else:
		target.rpc_id(target.owner_peer, method, arg)


## A teammate bracing right next to you, to jump off.
func _bracing_teammate() -> Player:
	for c in _teammates():
		if c.flags() & Flag.BRACING and c.global_position.distance_to(global_position) <= BOOST_RANGE:
			return c
	return null


func _boost_off(base: Player) -> void:
	var up_slope := -downhill_here()
	up_slope = Vector3(up_slope.x, 0, up_slope.z).normalized()
	velocity = Vector3.UP * BOOST_UP + up_slope * BOOST_ALONG
	_tell(base, &"_boosted_off", owner_peer)


## Standing on a ledge: pull up a teammate hanging just below (on the lip, or on you).
func _try_haul() -> void:
	if grip < HAUL_COST:
		return
	for c in _teammates():
		if not (c.flags() & Flag.HANGING):
			continue
		if c.global_position.y > global_position.y - 0.1:
			continue  # only someone below you
		if c.latest_position().distance_to(global_position) <= HAUL_RANGE:
			grip -= HAUL_COST
			_tell(c, &"_hauled_by", owner_peer)
			return


## Holding grab while a teammate slides past within reach: catch them (they hang on you).
func _try_catch_teammate() -> void:
	if not grab_held or _catch_cooldown > 0.0 or exhausted or sliding:
		return
	for c in _teammates():
		if not (c.flags() & Flag.SLIDING) or c.holding_peer() != 0:
			continue
		if c.latest_position().distance_to(global_position) > CATCH_PLAYER_RANGE:
			continue
		_catch_cooldown = CATCH_PLAYER_COOLDOWN
		var cost := c.velocity.length() * CATCH_COST_PER_MS * 0.5
		grip = maxf(0.0, grip - cost)
		_tell(c, &"_caught_by", owner_peer)
		if grip <= 0.0:
			# Not strong enough: they drag you down with them.
			exhausted = true
			_let_go(true)
		return


@rpc("any_peer", "call_remote", "reliable")
func _stepped_on(_by: int) -> void:
	if is_local:
		grip = maxf(0.0, grip - STEPPED_ON_COST)


@rpc("any_peer", "call_remote", "reliable")
func _boosted_off(_by: int) -> void:
	if is_local:
		grip = maxf(0.0, grip - BOOST_COST)


@rpc("any_peer", "call_remote", "reliable")
func _hauled_by(peer: int) -> void:
	var hauler := Player.find(get_tree(), peer)
	if not is_local or hauler == null or not is_hanging():
		return
	# Up onto the ledge, next to the one who pulled you.
	var up_slope := -hauler.downhill_here()
	var right := Vector3.UP.cross(Vector3(up_slope.x, 0, up_slope.z)).normalized()
	var side := right if right.dot(global_position - hauler.global_position) >= 0.0 else -right
	teleport(hauler.global_position + side * 0.9 + Vector3.UP * 0.2)
	_regrab_timer = REGRAB_DELAY


@rpc("any_peer", "call_remote", "reliable")
func _caught_by(peer: int) -> void:
	var catcher := Player.find(get_tree(), peer)
	if not is_local or catcher == null or not sliding or is_hanging():
		return
	hanging_player = catcher
	hanging = null
	_held = true
	sliding = false
	velocity = Vector3.ZERO


# --- Messing about: carrying and throwing ---------------------------------

## Put on a look (the host has agreed it): your arms and the body everyone else sees.
func set_look(new_look: Dictionary) -> void:
	look = Cosmetics.clean(new_look)
	if _body:
		_body.set_look(look)
	if _fp_arms:
		_fp_arms.set_look(look)


## E on flat ground: pick up the nearest beach ball or standing teammate in front of you.
func _try_pick_up() -> bool:
	var fwd := -global_basis.z
	var best: Player = null
	var best_d := CARRY_RANGE
	for c in _teammates():
		var f := c.flags()
		if f & (Flag.HANGING | Flag.SLIDING | Flag.CARRIED | Flag.CARRYING | Flag.DIVING):
			continue
		var to := c.latest_position() - global_position
		if absf(to.y) > 0.8 or to.dot(fwd) < 0.0:
			continue
		if to.length() < best_d:
			best = c
			best_d = to.length()
	var props := _props()
	var ball := props.nearest_free(global_position, CARRY_RANGE) if props else -1
	if ball >= 0 and (best == null or props.distance(ball, global_position) < best_d):
		props.request_hold(ball, self)
		return true
	if best:
		carrying = best
		_carry_check = 0.0
		_tell(best, &"_picked_up", owner_peer)
		return true
	return false


## Carrying: drop them if we start sliding or hanging, or if they never came up (they said no).
func _carry_update(delta: float) -> void:
	if carrying == null:
		return
	_carry_check += delta
	var up_there := is_instance_valid(carrying) and bool(carrying.flags() & Flag.CARRIED)
	if up_there:
		_carry_check = 1.0    # they said yes: from now on, drop them the moment they're down
	if not is_instance_valid(carrying) or sliding or is_hanging() or (_carry_check > 0.6 and not up_there):
		carrying = null


## Throw what you've got: a teammate (forwards and up, wherever you're looking) or a ball.
func _throw() -> void:
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD
	if carrying:
		var c := carrying
		carrying = null
		_tell(c, &"_thrown", Vector3(look.x, 0, look.z).normalized() * THROW_SPEED + Vector3.UP * THROW_LIFT)
	elif held_ball >= 0 and _props():
		_props().throw_ball(held_ball, self, global_position + Vector3.UP * 1.3 + look * 0.6, look * BALL_THROW + Vector3.UP * 2.0)


## E again: put them down gently.
func _drop() -> void:
	var fwd := -global_basis.z
	if carrying:
		var c := carrying
		carrying = null
		_tell(c, &"_thrown", fwd * 1.5 + Vector3.UP * 1.0)
	elif held_ball >= 0 and _props():
		_props().throw_ball(held_ball, self, global_position + Vector3.UP * 1.1 + fwd * 0.6, fwd * 1.0)


func _props() -> Props:
	var run := get_parent()
	return run.get_node_or_null("Props") as Props if run else null


## Being carried: ride above their head. Jump to wriggle free.
func _be_carried() -> void:
	var c := carried_by
	if not is_instance_valid(c) or not (c.flags() & Flag.CARRYING):
		carried_by = null
		return
	if jump_requested:
		jump_requested = false
		carried_by = null
		velocity = Vector3.UP * 4.0 - c.global_basis.z * 1.0
		_air_time = 0.2
		return
	global_position = c.global_position + Vector3.UP * 2.0   # above their eyes, so they can still see
	velocity = Vector3.ZERO
	sliding = false


@rpc("any_peer", "call_remote", "reliable")
func _picked_up(peer: int) -> void:
	var carrier := Player.find(get_tree(), peer)
	if not is_local or carrier == null or is_hanging() or carried_by or carrying or sliding:
		return
	carried_by = carrier
	held_ball = -1 if held_ball < 0 else held_ball


@rpc("any_peer", "call_remote", "reliable")
func _thrown(v: Vector3) -> void:
	if not is_local or carried_by == null:
		return
	carried_by = null
	velocity = v
	_air_time = 0.3
	_flop_timer = FLOP_TIME * 0.8
	sliding = v.length() > 3.0


## Hit by a thrown beach ball (the host saw it): a bonk.
@rpc("any_peer", "call_remote", "reliable")
func _bonked(v: Vector3) -> void:
	if is_local:
		_knock_timer = 0.0
		knock(v)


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
	_st.rpc(tp_epoch, SnapshotBuffer.now(), global_position, velocity, yaw, look, flags(), grip, holding_peer())


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _st(epoch: int, t: float, pos: Vector3, vel: Vector3, yaw_value: float, look: Vector3, f: int, grip_value: float, holding: int) -> void:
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
	net_holding = holding
	grip = grip_value


func _play_back() -> void:
	var s := _snaps.sample()
	if s.is_empty():
		_pose_body()   # nothing heard yet (or a stand-in): still pose from the flags
		return
	global_position = s[0]
	velocity = s[1]
	yaw = s[2]
	rotation.y = yaw
	var look: Vector3 = s[3]
	pitch = asin(clampf(look.y, -1.0, 1.0))
	_pose_body()


## Where the camera goes (player space). Hanging, your face is just below and out from the
## line, looking up at your hands on it, like PEAK; otherwise eye height.
func _eye_spot() -> Vector3:
	if hanging:
		var away := hanging.normal
		if hanging.kind == "lip":
			away = -Vector3(hanging.climb.x, 0, hanging.climb.z).normalized()
		var eye := hanging.point(hang_offset) + hanging.downhill * 0.42 + away * 0.42
		return to_local(eye)
	if hanging_player:
		return Vector3(0, HANG_EYE_HEIGHT, 0)
	return Vector3(0, EYE_HEIGHT, 0)


## Body pose: lie along the slope, facing it, while hanging; limbs from the flags.
func _pose_body() -> void:
	if not _body:
		return
	var f := flags()
	if f & Flag.HANGING:
		var up_slope := -downhill_here()
		var x := up_slope.cross(Vector3.UP)
		if x.length() < 0.01:
			x = global_basis.x
		x = x.normalized()
		var back := x.cross(up_slope).normalized()
		if back.y < 0.0:
			back = -back
			x = -x
		_body.global_basis = Basis(x, up_slope, back)
		_body.position = Vector3.ZERO
	elif f & Flag.CARRIED:
		# Held up overhead, lying along the carrier, face down, head their way, on both their hands.
		var carrier := _carrier_below()
		var face := Basis(Vector3.UP, carrier.rotation.y if carrier else rotation.y)
		_body.global_basis = face * Basis(Vector3.RIGHT, -PI / 2)
		var at := carrier.global_position if carrier else global_position - Vector3.UP * 2.0
		_body.global_position = at + Vector3.UP * 2.12 + face * Vector3(0, 0, 0.9)
	elif f & Flag.FLOPPY and not (f & Flag.AIRBORNE) and f & Flag.SLIDING:
		# Limp on the slide: flat on your back, feet first down the slope.
		var up_slope := -downhill_here()
		var n := (Vector3.UP - up_slope * Vector3.UP.dot(up_slope)).normalized()   # the slope's normal
		var y := (up_slope - n * up_slope.dot(n)).normalized()
		var z := -n
		var lie := Basis(y.cross(z).normalized(), y, z)
		_body.global_basis = lie
		_body.global_position = global_position + n * 0.18 - y * 0.3
	elif f & Flag.FLOPPY:
		# Tumbling through the air (the body keeps its own spin, see ClimberBody).
		var tb := Basis(_body.tumble)
		var pivot := global_position + Vector3.UP * 0.9
		_body.global_basis = tb * Basis(Vector3.UP, rotation.y)
		_body.global_position = pivot - tb * Vector3.UP * 0.9
	else:
		_body.basis = Basis.IDENTITY
		_body.position = Vector3.ZERO
	_body.pose(f, get_physics_process_delta_time())


## The teammate holding you up (on any machine: whoever's carrying, right under you).
func _carrier_below() -> Player:
	if carried_by and is_instance_valid(carried_by):
		return carried_by
	for n in get_tree().get_nodes_in_group(GROUP):
		var c := n as Player
		if c != self and c.flags() & Flag.CARRYING and c.global_position.distance_to(global_position - Vector3.UP * 2.0) < 1.2:
			return c
	return null