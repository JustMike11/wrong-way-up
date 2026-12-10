class_name FacePainter
extends RefCounted
## (Ported from Ferrymen: scenes/player/character/face_painter.gd.)
## Draws the faces put on characters (see CharacterModel): eyes as a pair
## across a 2.6:1 image, mouths in a 2:1 one. Shapes are signed distances
## (in pixels), drawn antialiased. Each style is drawn once.

const EYES := ["dots", "ovals", "wide", "happy", "sleepy"]
const MOUTHS := ["smile", "grin", "flat", "open", "smirk"]
const INK := Color(0.07, 0.05, 0.05)
const LIPS := Color(0.45, 0.12, 0.12)
const INSIDE := Color(0.3, 0.06, 0.06)

static var _textures := {}


## The texture for "eyes_<style>" or "mouth_<style>".
static func texture(style: String) -> ImageTexture:
	if not _textures.has(style):
		_textures[style] = ImageTexture.create_from_image(paint(style))
	return _textures[style]


static func paint(style: String) -> Image:
	var eyes := style.begins_with("eyes_")
	var w := 260 if eyes else 200
	var h := 100
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var colour := Color(0, 0, 0, 0)
			if eyes:
				for cx in [w * 0.27, w * 0.73]:
					colour = _over(colour, _eye(style.trim_prefix("eyes_"), p - Vector2(cx, h * 0.5)))
			else:
				colour = _mouth(style.trim_prefix("mouth_"), p - Vector2(w * 0.5, h * 0.5))
			image.set_pixel(x, y, colour)
	return image

static func _eye(style: String, p: Vector2) -> Color:
	match style:
		"dots":
			return _over(_fill(INK, _circle(p, 16.0)), _fill(Color.WHITE, _circle(p - Vector2(-5, -6), 4.5)))
		"ovals":
			return _over(_fill(INK, _ellipse(p, Vector2(11, 22))),
					_fill(Color.WHITE, _circle(p - Vector2(-3, -9), 4.0)))
		"wide":
			var eye := _fill(Color.WHITE, _circle(p, 21.0))
			eye = _over(eye, _fill(INK, absf(_circle(p, 21.0)) - 2.0))
			eye = _over(eye, _fill(INK, _circle(p - Vector2(2, 3), 10.0)))
			return _over(eye, _fill(Color.WHITE, _circle(p - Vector2(-1, -1), 3.0)))
		"happy":
			return _fill(INK, _arc(p - Vector2(0, 10), 18.0, PI * 1.15, PI * 1.85, 4.5))
		"sleepy":
			var lid := maxf(_circle(p, 17.0), -p.y)  # the lower half
			return _over(_fill(INK, lid), _fill(INK, _segment(p, Vector2(-21, 0), Vector2(21, 0), 3.5)))
	return Color(0, 0, 0, 0)

static func _mouth(style: String, p: Vector2) -> Color:
	match style:
		"smile":
			return _fill(LIPS, _arc(p - Vector2(0, -22), 34.0, PI * 0.25, PI * 0.75, 5.0))
		"grin":
			var open := maxf(_circle(p - Vector2(0, -12), 40.0), -(p.y + 4.0))
			var mouth := _fill(INSIDE, open)
			mouth = _over(mouth, _fill(Color.WHITE, maxf(open, p.y - 6.0)))  # teeth
			return _over(mouth, _fill(LIPS, absf(open) - 2.5))
		"flat":
			return _fill(LIPS, _segment(p, Vector2(-22, 2), Vector2(22, 2), 4.5))
		"open":
			var o := _ellipse(p - Vector2(0, 4), Vector2(12, 15))
			return _over(_fill(INSIDE, o), _fill(LIPS, absf(o) - 2.5))
		"smirk":
			return _fill(LIPS, _arc(p - Vector2(10, -16), 26.0, PI * 0.2, PI * 0.62, 4.5))
	return Color(0, 0, 0, 0)

static func _circle(p: Vector2, r: float) -> float:
	return p.length() - r

static func _ellipse(p: Vector2, r: Vector2) -> float:
	return ((p / r).length() - 1.0) * minf(r.x, r.y)

static func _segment(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
	return (p - a - (b - a) * t).length() - r

## A thick arc of a circle (radius `r`, `t` thick) between two angles
## (y down), with round ends.
static func _arc(p: Vector2, r: float, from: float, to: float, t: float) -> float:
	var a := fposmod(atan2(p.y, p.x), TAU)
	if a >= from and a <= to:
		return absf(p.length() - r) - t
	var ends := [Vector2.from_angle(from) * r, Vector2.from_angle(to) * r]
	return minf((p - ends[0]).length(), (p - ends[1]).length()) - t

static func _fill(colour: Color, d: float) -> Color:
	return Color(colour, clampf(0.5 - d, 0.0, 1.0))

static func _over(under: Color, top: Color) -> Color:
	var a := top.a + under.a * (1.0 - top.a)
	if a <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Color(top.r, top.g, top.b) * top.a + Color(under.r, under.g, under.b) * under.a * (1.0 - top.a)) / a
	return Color(rgb, a)
