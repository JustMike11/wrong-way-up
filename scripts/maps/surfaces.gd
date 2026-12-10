class_name Surfaces
extends RefCounted
## Shared surface types. Every map mixes these; the player reads them from the floor.

## The slide itself is always wet and slippery. Surfaces differ in how slippery:
##   wet    the slide: keep pushing uphill or slide
##   ice    faster creep and slides
##   slime  nothing to hold: you can only slide (or grab something)
##   pad    grip mat: solid footing, recover grip
##   dry    solid ground off the slide (ledges, camps, steps, walls)
## SLIP multiplies the downhill creep and pull.
const SLIP := {
	"dry": 0.0,
	"pad": 0.0,
	"wet": 1.0,
	"ice": 1.4,
	"slime": 2.0,
}
## Surfaces you can't hold on at all, whatever your grip.
const NO_HOLD := ["slime"]

const DEFAULT_COLOURS := {
	"dry": Color(0.93, 0.95, 0.97),
	"pad": Color(1.0, 0.55, 0.15),
	"wet": Color(0.25, 0.6, 0.95),
	"ice": Color(0.75, 0.92, 1.0),
	"slime": Color(0.45, 0.9, 0.25),
	"wall": Color(0.95, 0.95, 1.0),
	"ridge": Color(1.0, 0.85, 0.2),
	"ledge": Color(0.7, 0.72, 0.78),
	"camp": Color(1.0, 0.8, 0.3),
	"pool": Color(0.3, 0.75, 0.9),
	"summit": Color(1.0, 0.35, 0.45),
	"step": Color(1.0, 0.5, 0.35),
	"tube": Color(0.95, 0.55, 0.85),
	"cloud": Color(1, 1, 1),
	"edge": Color(1.0, 0.2, 0.15),
}
