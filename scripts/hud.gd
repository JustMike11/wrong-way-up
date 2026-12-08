extends CanvasLayer
## Debug-style HUD: map, zone, height, grip and wetness bars, state and grab prompt.

const CONTROLS := "Click to look · WASD move · Shift scramble · Space jump / pull up\nHold E or right mouse to grab · F dive · C slide down · Esc mouse"

var player: Player
var main: Node
var _label: Label
var _prompt: Label


func _ready() -> void:
	_label = _make_label(20)
	_label.position = Vector2(24, 20)
	_prompt = _make_label(26)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.position += Vector2(-60, 60)


func _make_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l


func _process(_delta: float) -> void:
	if not player:
		return
	_label.text = "%s  ·  %s\nHeight %d m / %d m\nGrip    %s %d\nWet     %s %d%%\n%s  %s\n\n%s" % [
		main.map.title, main.zone_title(),
		int(player.global_position.y - main.slide.spawn.y), int(main.slide.height()),
		_bar(player.grip / Player.MAX_GRIP), int(player.grip),
		_bar(player.wetness), int(player.wetness * 100),
		player.surface.to_upper(), player.state_name(), CONTROLS,
	]
	if player.hanging:
		_prompt.text = "Space pull up · A/D shimmy · let go to drop"
	elif player.grab_target and not player.grab_held:
		_prompt.text = "[E] Grab %s" % player.grab_target.kind
	else:
		_prompt.text = ""


func _bar(v: float) -> String:
	var n := int(round(clampf(v, 0, 1) * 20))
	return "█".repeat(n) + "░".repeat(20 - n)
