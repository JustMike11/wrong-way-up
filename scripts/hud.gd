extends CanvasLayer
## Debug-style HUD: map, zone, height, grip and wetness bars.

var player: Player
var main: Node
var _label: Label


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(24, 20)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)


func _process(_delta: float) -> void:
	if not player:
		return
	_label.text = "%s  ·  %s\nHeight %d m / %d m\nGrip    %s %d\nWet     %s %d%%\n%s%s\n\nClick to look · WASD · Space jump · Esc mouse" % [
		main.map.title, main.zone_title(),
		int(player.global_position.y - main.slide.spawn.y), int(main.slide.height()),
		_bar(player.grip / Player.MAX_GRIP), int(player.grip),
		_bar(player.wetness), int(player.wetness * 100),
		player.surface.to_upper(), "  SLIDING!" if player.sliding else "",
	]


func _bar(v: float) -> String:
	var n := int(round(clampf(v, 0, 1) * 20))
	return "█".repeat(n) + "░".repeat(20 - n)
