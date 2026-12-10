extends Node3D
## The menu's backdrop: the chosen map's slide seen from the start pool, its sky, and you
## standing in the pool in your look (so a change in the wardrobe shows here too).

const SEED := 7
const CAM_FROM := Vector3(-5, 1.4, -9)      ## relative to the slide's spawn
const CAM_AT := Vector3(2, 8.5, 40)
const YOU_AT := Vector3(-6.0, -0.7, -1.2)   ## standing in the start pool, right of the menu

var _map_id := ""
var _world: Node3D
var _you: ClimberBody
var _cam: Camera3D
var _t := 0.0


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 60
	_cam.far = 4000
	add_child(_cam)
	_cam.current = true


func show_map(map: MapDef) -> void:
	if map.id == _map_id:
		return
	_map_id = map.id
	if _world:
		_world.queue_free()
	_world = Node3D.new()
	add_child(_world)
	Run.make_environment(_world, map)
	var slide := SlideBuilder.new()
	_world.add_child(slide)
	slide.build(map, SEED)
	var base := slide.spawn
	_cam.look_at_from_position(base + CAM_FROM, base + CAM_AT)
	_you = ClimberBody.new(null, UiStyle.SKY, Cosmetics.saved_look())
	_world.add_child(_you)
	_you.position = base + YOU_AT
	_you.rotation.y = -0.15


func set_look(look: Dictionary) -> void:
	if _you:
		_you.set_look(look)


func _process(delta: float) -> void:
	_t += delta
	if _you:
		_you.rotation.y = -0.15 + sin(_t * 0.5) * 0.3
		_you.pose(0, delta)
