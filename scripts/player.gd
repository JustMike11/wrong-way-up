class_name Player
extends CharacterBody3D
## First-person climber. Grip is stamina; wetness lowers max grip.
## On a slope you hold on while you have grip; at zero grip (or on slime) you slide.

const WALK_SPEED := 4.5
const JUMP_VELOCITY := 4.8
const JUMP_GRIP_COST := 10.0
const STEEP_DEG := 8.0               ## below this counts as flat (ledge, camp)
const MAX_SLIDE_SPEED := 18.0
const FLAT_SLIDE_DECEL := 25.0       ## how fast a slide stops on flat ground
const GRIP_DRAIN := 6.0              ## per second on a 30° slope, dry, standing still
const GRIP_CLIMB_MULT := 1.8         ## extra drain while moving uphill
const GRIP_REGEN_FLAT := 25.0
const GRIP_REGEN_STUCK := 4.0        ## jammed against a ridge with no grip left
const GRIP_RECOVER := 15.0           ## grip needed to stop sliding and hold again
const MAX_GRIP := 100.0
const MOUSE_SENS := 0.0025

var gravity := 9.8
var grip := MAX_GRIP
var wetness := 0.0                   ## 0..1
var surface := "dry"
var slope_deg := 0.0
var sliding := false
## Movement intent: x = strafe right, y = forward. Set from input, or by tests.
var input_dir := Vector2.ZERO
var jump_requested := false
var use_input := true

var yaw := PI                        ## face +Z, up the slide
var pitch := 0.0
var camera: Camera3D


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
	camera = Camera3D.new()
	camera.position.y = 1.6
	camera.fov = 80
	add_child(camera)


func max_grip() -> float:
	return MAX_GRIP * (1.0 - 0.5 * wetness)


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	sliding = false


func _unhandled_input(event: InputEvent) -> void:
	if not use_input:
		return
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -1.45, 1.45)


func _physics_process(delta: float) -> void:
	if use_input:
		input_dir = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		jump_requested = Input.is_action_just_pressed("jump")
	rotation.y = yaw
	camera.rotation.x = pitch

	var on_floor := is_on_floor()
	var n := get_floor_normal() if on_floor else Vector3.UP
	slope_deg = rad_to_deg(n.angle_to(Vector3.UP)) if on_floor else 0.0
	if on_floor:
		surface = _floor_surface()
		wetness = clampf(wetness + Surfaces.WET_RATE.get(surface, 0.0) * delta, 0.0, 1.0)

	var flat_basis := Basis(Vector3.UP, yaw)
	var wish := flat_basis * Vector3(input_dir.x, 0, -input_dir.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	wish *= WALK_SPEED

	if not on_floor:
		velocity.y -= gravity * delta
		velocity.x = move_toward(velocity.x, wish.x, 3.0 * delta)
		velocity.z = move_toward(velocity.z, wish.z, 3.0 * delta)
	elif slope_deg > STEEP_DEG:
		_on_slope(n, wish, delta)
	else:
		_on_flat(wish, delta)

	if jump_requested and on_floor and not sliding:
		velocity.y = JUMP_VELOCITY
		if slope_deg > STEEP_DEG:
			grip = maxf(0.0, grip - JUMP_GRIP_COST)
	jump_requested = false

	grip = minf(grip, max_grip())
	move_and_slide()


func _on_slope(n: Vector3, wish: Vector3, delta: float) -> void:
	var downhill := Vector3.DOWN.slide(n).normalized()
	var slip: float = Surfaces.SLIP.get(surface, 1.0) * sin(deg_to_rad(slope_deg))
	var can_hold := not (surface in Surfaces.NO_HOLD)

	if surface != "pad":
		var drain := GRIP_DRAIN * (1.0 + wetness) * (slope_deg / 30.0)
		if wish.dot(downhill) < -0.1:
			drain *= GRIP_CLIMB_MULT
		grip = maxf(0.0, grip - drain * delta)
	else:
		grip = minf(max_grip(), grip + GRIP_REGEN_FLAT * 0.5 * delta)

	if grip <= 0.0 or not can_hold:
		sliding = true
	elif sliding and grip >= GRIP_RECOVER and velocity.length() < 1.0:
		sliding = false

	if sliding:
		velocity += downhill * gravity * maxf(slip, 0.3) * delta
		velocity += wish * 0.3 * delta    # a little steering
		if velocity.length() > MAX_SLIDE_SPEED:
			velocity = velocity.normalized() * MAX_SLIDE_SPEED
		# Jammed against a ridge: catch your breath slowly.
		if velocity.length() < 0.5 and can_hold:
			grip = minf(max_grip(), grip + GRIP_REGEN_STUCK * delta)
	else:
		# Holding on: you can move, but wet surfaces slow you and pull you down.
		var move := wish * (1.0 - 0.4 * minf(slip, 1.0))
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


func _floor_surface() -> String:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.3:
			var body := c.get_collider() as Node
			if body and body.has_meta("surface"):
				return body.get_meta("surface")
	return surface
