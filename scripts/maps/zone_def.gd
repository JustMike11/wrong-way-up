class_name ZoneDef
extends RefCounted
## One zone of a slide: a run of ramp segments ending in a camp.

var id := ""
var title := ""
var segments := 6                       ## ramp segments in this zone
var segment_length := Vector2(14, 22)   ## min / max metres along the slope
var slope_deg := Vector2(18, 28)        ## min / max slope angle
var width := 8.0                        ## slide width in metres
## Surface weights for picking each segment's surface (see Surfaces).
var surfaces := {"dry": 2, "wet": 5, "pad": 1}
var ridge_chance := 0.5                 ## chance a segment has foothold ridges
var rest_every := 2                     ## a rest ledge after every N segments
var hazards := PackedStringArray()      ## hazard ids, built in a later step
## Piece weights for the route (see SlideBuilder): straight, turn, step, split.
var pieces := {"straight": 4, "turn": 2, "step": 1}
var bank_deg := 10.0                    ## how much turns lean in
var spiral := false                     ## turns all go the same way (helter-skelter)
var tube := false                       ## enclosed flume: roof and straight sides
var step_height := Vector2(2.0, 2.6)    ## min / max height of a step (jump ~1.2 m + reach)


## Build a zone from a dictionary of the fields above.
static func from(d: Dictionary) -> ZoneDef:
	var z := ZoneDef.new()
	for key in d:
		z.set(key, d[key])
	return z
