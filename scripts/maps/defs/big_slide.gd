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
			"skin": {"style": "fibreglass", "base": Color(1.0, 0.72, 0.1), "alt": Color(1.0, 0.82, 0.3)},
			"segments": 5, "slope_deg": Vector2(12, 18), "width": 12.0,
			"surfaces": {"wet": 6, "pad": 1}, "ridge_chance": 0.6,
			"pieces": {"straight": 3, "turn": 2, "step": 1, "wide": 2, "balls": 2}, "step_height": Vector2(1.9, 2.2),
			"features": {"bump": 3, "island": 2, "net": 1, "handles": 1, "shelf": 1}, "feature_every": 6.0,
			"wide_width": 16.0,
		}),
		ZoneDef.from({
			"id": "sprinkler_fields", "title": "Sprinkler Fields",
			"open_chance": 0.2,
			"skin": {"style": "fibreglass", "base": Color(1.0, 0.5, 0.22), "alt": Color(1.0, 0.66, 0.38)},
			"segments": 6, "slope_deg": Vector2(16, 24), "width": 11.0,
			"surfaces": {"wet": 7, "pad": 1}, "ridge_chance": 0.4,
			"pieces": {"straight": 3, "turn": 2, "step": 1, "split": 1, "wide": 2, "sweeper": 1, "balls": 1, "punch": 2, "cannon": 2},
			"features": {"island": 3, "bump": 2, "shelf": 2, "handles": 1}, "feature_every": 6.0,
			"hazards": PackedStringArray(["sprinkler"]),
		}),
		ZoneDef.from({
			"id": "flumes", "title": "The Flumes",
			"skin": {"style": "vinyl", "base": Color(0.95, 0.35, 0.65), "alt": Color(1.0, 0.85, 0.92), "seam": Color(0.5, 0.15, 0.3)},
			"segments": 6, "slope_deg": Vector2(18, 26), "width": 5.0,
			"surfaces": {"wet": 5, "pad": 1}, "ridge_chance": 0.5,
			"pieces": {"straight": 1, "turn": 3}, "spiral": true, "tube": true, "bank_deg": 14.0,
			"features": {"handles": 2, "island": 1}, "feature_every": 9.0,
			"hazards": PackedStringArray(["rolling_ball"]),
		}),
		ZoneDef.from({
			"id": "slime_works", "title": "Slime Works",
			"open_chance": 0.35,
			"skin": {"style": "vinyl", "base": Color(0.15, 0.7, 0.75), "alt": Color(0.95, 0.95, 0.92), "seam": Color(0.05, 0.3, 0.35)},
			"segments": 7, "slope_deg": Vector2(20, 30), "width": 10.0,
			"surfaces": {"wet": 4, "slime": 2, "pad": 1}, "ridge_chance": 0.4,
			"pieces": {"straight": 2, "turn": 1, "step": 2, "split": 2, "wide": 1, "pinch": 1, "sweeper": 1},
			"step_height": Vector2(2.0, 2.5),
			"features": {"island": 3, "net": 2, "shelf": 1, "bump": 1}, "feature_every": 6.5,
			"hazards": PackedStringArray(["slime_spill"]),
		}),
		ZoneDef.from({
			"id": "storm_summit", "title": "Storm Summit",
			"open_chance": 0.5,
			"skin": {"style": "worn", "base": Color(0.25, 0.4, 0.7), "alt": Color(0.35, 0.5, 0.78), "wear": 0.85, "seam": Color(0.12, 0.14, 0.2)},
			"segments": 7, "slope_deg": Vector2(26, 34), "width": 9.0,
			"surfaces": {"wet": 6, "slime": 1, "pad": 1}, "ridge_chance": 0.3,
			"pieces": {"straight": 2, "turn": 2, "step": 2, "split": 1, "wide": 1, "pinch": 2, "sweeper": 1, "punch": 1},
			"step_height": Vector2(2.2, 2.7), "wide_width": 13.0, "pinch_width": 4.0,
			"features": {"handles": 2, "net": 1, "shelf": 1, "bump": 1}, "feature_every": 9.0,
			"rest_every": 3, "hazards": PackedStringArray(["wind", "wave"]),
		}),
	]
	return m
