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
## Things on the slide (see Features), picked by weight and scattered over plain ramps:
##   bump    inflatable hump across part of the slide: stops a slide, stand on top to rest
##   island  grip-pad patch: no drain, no slip (the only safe spots on slime)
##   net     cargo net up the slope: a ladder of handholds, slow but sure
##   handles pool-noodle handles to grab here and there
##   shelf   a flat ledge in the side wall with a lip: climb up into it and rest
var features := {"bump": 2, "island": 2, "net": 1, "handles": 1, "shelf": 1}
var feature_every := 7.0                ## metres of plain ramp per feature
var skin := {}                          ## overrides MapDef.skin for this zone (floor look)
var open_chance := 0.0                  ## chance a plain ramp has no sides (you can fall off)
var wide_width := 15.0                  ## width of `wide` pieces (open sections, pick a route)
var pinch_width := 4.5                  ## width of `pinch` pieces (everyone through one hard gap)
## The shared course kit, added to every zone of every map on top of `pieces` (tube zones only
## get rollers). A map can change or zero these per zone:
##   rollers   steep blind rises over crests, a dip and a valley behind each (often a surprise)
##   routes    a fork into three lanes (slow ridged / rollers / steep shortcut with a tall step)
##   gauntlet  a chained run: rollers into the zone's hazards, back to back, no rest between
var course_kit := {"rollers": 2, "routes": 1, "gauntlet": 1}
var roller_humps := Vector2i(2, 3)      ## crests in a rollers piece


## Build a zone from a dictionary of the fields above.
static func from(d: Dictionary) -> ZoneDef:
	var z := ZoneDef.new()
	for key in d:
		z.set(key, d[key])
	return z
