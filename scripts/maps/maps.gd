class_name Maps
extends RefCounted
## Map registry. To add a map: make a file in defs/ with `static func make() -> MapDef`
## and add it to DEFS below.

const DEFAULT := "big_slide"

const DEFS := [
	preload("res://scripts/maps/defs/big_slide.gd"),
	preload("res://scripts/maps/defs/frozen_flume.gd"),
]


static func all() -> Array[MapDef]:
	var out: Array[MapDef] = []
	for d in DEFS:
		out.append(d.make())
	return out


static func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for m in all():
		out.append(m.id)
	return out


static func by_id(id: String) -> MapDef:
	for m in all():
		if m.id == id:
			return m
	push_warning("Unknown map '%s', using %s" % [id, DEFAULT])
	return by_id(DEFAULT) if id != DEFAULT else null


## Same seed for everyone on the same day (per map, so maps differ).
static func daily_seed(map_id: String) -> int:
	var d := Time.get_date_dict_from_system(true)
	return int(d.year) * 10000 + int(d.month) * 100 + int(d.day) + absi(hash(map_id)) % 100000
