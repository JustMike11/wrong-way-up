class_name Surfaces
extends RefCounted
## Shared surface types. Every map mixes these; the player reads them from the floor.

## How slippery: multiplies the downhill pull.
const SLIP := {
	"dry": 0.15,
	"pad": 0.0,
	"wet": 1.0,
	"ice": 1.6,
	"slime": 2.5,
}
## Wetness gained (or lost, if negative) per second standing on it.
const WET_RATE := {
	"dry": -0.06,
	"pad": -0.12,
	"wet": 0.15,
	"ice": 0.0,
	"slime": 0.25,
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
	"pillar": Color(0.85, 0.87, 0.92),
}
