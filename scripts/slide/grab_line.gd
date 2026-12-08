class_name GrabLine
extends Node3D
## Something you can hang from: a ridge across the slide, or the lip where a ramp
## meets a ledge / camp. A straight line along `axis`, centred on this node.

const GROUP := "grab_lines"

var half_width := 4.0
var axis := Vector3.RIGHT
var downhill := Vector3(0, -0.5, -0.85)  ## down the slope just below this line
var normal := Vector3.UP                 ## slope normal just below this line
var climb := Vector3(0, 0.5, 0.85)       ## which way you go when you pull up over it
var kind := "ridge"                      ## "ridge" or "lip"


func _ready() -> void:
	add_to_group(GROUP)


## Sideways position along the line closest to p, kept off the very ends.
func offset_of(p: Vector3) -> float:
	return clampf((p - global_position).dot(axis), -half_width + 0.3, half_width - 0.3)


func point(offset: float) -> Vector3:
	return global_position + axis * offset


func distance_to(p: Vector3) -> float:
	var off := clampf((p - global_position).dot(axis), -half_width, half_width)
	return p.distance_to(point(off))


## How far up the slope this line is from p (negative = below you).
func uphill_of(p: Vector3) -> float:
	return (global_position - p).dot(-downhill)


## Where the player's feet go while hanging: hands on the line, body down the slope.
func hang_point(offset: float) -> Vector3:
	return point(offset) + downhill * 1.2 + normal * 0.05


## Where the player's feet go after pulling up over the line.
func top_point(offset: float) -> Vector3:
	return point(offset) + climb * 0.5 + Vector3.UP * 0.15
