extends RefCounted
## The Big Slide: summer water park in the sky. Launch map.


static func make() -> MapDef:
	var m := MapDef.new()
	m.id = "big_slide"
	m.title = "The Big Slide"
	m.blurb = "A water park in the sky. Sunny at the bottom, stormy at the top."
	m.target_minutes = 60
	m.zones = [
		ZoneDef.from({
			"id": "kiddie_pool", "title": "Kiddie Pool",
			"segments": 4, "slope_deg": Vector2(12, 18), "width": 10.0,
			"surfaces": {"dry": 3, "wet": 3, "pad": 1}, "ridge_chance": 0.9,
		}),
		ZoneDef.from({
			"id": "sprinkler_fields", "title": "Sprinkler Fields",
			"segments": 6, "slope_deg": Vector2(16, 24), "width": 9.0,
			"surfaces": {"dry": 1, "wet": 6, "pad": 1}, "ridge_chance": 0.6,
			"hazards": PackedStringArray(["sprinkler"]),
		}),
		ZoneDef.from({
			"id": "flumes", "title": "The Flumes",
			"segments": 6, "slope_deg": Vector2(20, 28), "width": 5.0,
			"surfaces": {"wet": 5, "pad": 1}, "ridge_chance": 0.5,
			"hazards": PackedStringArray(["rolling_ball"]),
		}),
		ZoneDef.from({
			"id": "slime_works", "title": "Slime Works",
			"segments": 7, "slope_deg": Vector2(20, 30), "width": 8.0,
			"surfaces": {"wet": 4, "slime": 2, "pad": 1}, "ridge_chance": 0.5,
			"hazards": PackedStringArray(["slime_spill"]),
		}),
		ZoneDef.from({
			"id": "storm_summit", "title": "Storm Summit",
			"segments": 7, "slope_deg": Vector2(26, 34), "width": 7.0,
			"surfaces": {"wet": 6, "slime": 1, "pad": 1}, "ridge_chance": 0.35,
			"rest_every": 3, "hazards": PackedStringArray(["wind", "wave"]),
		}),
	]
	return m
