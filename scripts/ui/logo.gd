class_name Logo
extends PanelContainer
## The logo (docs/design.md, "Pool Rules" logo A): the pool-rules sign at the foot of every
## slide, "NO CLIMBING UP THE SLIDE", with the NO struck out; WRONG WAY UP, UP on a tilted
## yellow sticker with an arrow. The only thing in the UI with a thick border, because it's a sign.
## Built from Controls at any `s` (1.0 = 600 px wide).

var s := 1.0


func _init(scale_by := 1.0) -> void:
	s = scale_by
	add_theme_stylebox_override("panel", _sign_box(UiStyle.CREAM, 26, 7))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	add_child(col)

	var header := PanelContainer.new()
	var hb := UiStyle.box(UiStyle.CORAL, 0, 0, 10 * s)
	hb.border_color = UiStyle.INK
	hb.border_width_bottom = maxi(1, int(7 * s))
	hb.corner_radius_top_left = int(19 * s)
	hb.corner_radius_top_right = int(19 * s)
	header.add_theme_stylebox_override("panel", hb)
	col.add_child(header)
	var rules := UiStyle.label("POOL RULES", int(22 * s), UiStyle.WHITE)
	rules.add_theme_font_override("font", UiStyle.spaced(UiStyle.body(800), int(7 * s)))
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(rules)

	var bodybox := MarginContainer.new()
	bodybox.add_theme_constant_override("margin_left", int(30 * s))
	bodybox.add_theme_constant_override("margin_right", int(30 * s))
	bodybox.add_theme_constant_override("margin_top", int(14 * s))
	bodybox.add_theme_constant_override("margin_bottom", int(24 * s))
	col.add_child(bodybox)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 0)
	bodybox.add_child(inner)

	var rule := HBoxContainer.new()
	rule.alignment = BoxContainer.ALIGNMENT_CENTER
	rule.add_theme_constant_override("separation", int(8 * s))
	inner.add_child(rule)
	var no := _small("NO")
	no.add_child(Strike.new())
	rule.add_child(no)
	rule.add_child(_small("CLIMBING UP THE SLIDE"))

	var big := int(96 * s)
	var wrong := UiStyle.label("WRONG", big, UiStyle.INK, true)
	wrong.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrong.add_theme_constant_override("line_spacing", 0)
	inner.add_child(wrong)
	var way_row := HBoxContainer.new()
	way_row.alignment = BoxContainer.ALIGNMENT_CENTER
	way_row.add_theme_constant_override("separation", int(16 * s))
	inner.add_child(way_row)
	way_row.add_child(UiStyle.label("WAY", big, UiStyle.INK, true))
	var up := PanelContainer.new()
	var ub := _sign_box(UiStyle.SUN, 20, 6)
	ub.content_margin_left = 16 * s
	ub.content_margin_right = 10 * s
	ub.content_margin_top = 0
	ub.content_margin_bottom = 0
	up.add_theme_stylebox_override("panel", ub)
	up.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	up.rotation_degrees = -6
	up.resized.connect(func(): up.pivot_offset = up.size * 0.5)
	way_row.add_child(up)
	var up_row := HBoxContainer.new()
	up_row.add_theme_constant_override("separation", int(2 * s))
	up.add_child(up_row)
	up_row.add_child(UiStyle.label("UP", big, UiStyle.INK, true))
	var arrow := UpArrow.new()
	arrow.custom_minimum_size = Vector2(52, 70) * s
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.thick = 4.6 * s * 2.6
	up_row.add_child(arrow)


func _small(text: String) -> Label:
	var l := UiStyle.label(text, int(22 * s), UiStyle.INK)
	l.add_theme_font_override("font", UiStyle.spaced(UiStyle.body(800), int(3 * s)))
	return l


func _sign_box(fill: Color, radius: float, border: float) -> StyleBoxFlat:
	var b := UiStyle.box(fill, int(radius * s))
	b.border_color = UiStyle.INK
	b.set_border_width_all(maxi(1, int(round(border * s))))
	return b


## The coral tape over "NO".
class Strike extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := get_parent() as Control
		l.resized.connect(func():
			size = l.size
			queue_redraw())

	func _draw() -> void:
		var h := size.y
		draw_line(Vector2(-4, h * 0.68), Vector2(size.x + 4, h * 0.32), UiStyle.CORAL, maxf(2.0, h * 0.2), true)


class UpArrow extends Control:
	var thick := 12.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := UiStyle.INK
		draw_line(Vector2(w * 0.5, h * 0.92), Vector2(w * 0.5, h * 0.12), c, thick, true)
		draw_polyline(PackedVector2Array([Vector2(w * 0.12, h * 0.42), Vector2(w * 0.5, h * 0.1), Vector2(w * 0.88, h * 0.42)]),
			c, thick, true)
		draw_circle(Vector2(w * 0.5, h * 0.92), thick * 0.5, c)
		draw_circle(Vector2(w * 0.12, h * 0.42), thick * 0.5, c)
		draw_circle(Vector2(w * 0.88, h * 0.42), thick * 0.5, c)
		draw_circle(Vector2(w * 0.5, h * 0.1), thick * 0.5, c)
