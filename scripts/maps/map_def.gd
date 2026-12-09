class_name MapDef
extends RefCounted
## A whole map: one giant slide made of zones. Gameplay reads everything from here.

var id := ""
var title := ""
var blurb := ""
var gravity := 9.8
var target_minutes := 60
## Which prop set dresses the slide (scripts/slide/dressing.gd): "water_park" or "frozen".
var style := "water_park"
var zones: Array[ZoneDef] = []
## What the slide floor is made of (scripts/slide/floor.gd): {style: fibreglass / vinyl / worn,
## base, alt (panel colours), seam, panel (metres), wear}. Zones can override any key.
var skin := {"style": "fibreglass", "base": Color(1.0, 0.78, 0.2), "alt": Color(1.0, 0.88, 0.45)}
## Colours per surface / piece. Missing keys fall back to Surfaces.DEFAULT_COLOURS.
var colours := {}
var sky_top := Color(0.35, 0.6, 0.95)
var sky_horizon := Color(0.75, 0.88, 1.0)


func colour(key: String) -> Color:
	return colours.get(key, Surfaces.DEFAULT_COLOURS.get(key, Color.MAGENTA))
