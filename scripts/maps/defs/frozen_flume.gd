extends RefCounted
## Frozen Flume: ice slide up a mountain. Placeholder second map, proves the map system.


static func make() -> MapDef:
	var m := MapDef.new()
	m.id = "frozen_flume"
	m.title = "Frozen Flume"
	m.blurb = "An ice slide up a mountain. Fast, cold, and it never soaks you."
	m.target_minutes = 60
	m.style = "frozen"
	m.sky_top = Color(0.55, 0.65, 0.8)
	m.sky_horizon = Color(0.9, 0.93, 0.97)
	m.colours = {
		"dry": Color(0.97, 0.98, 1.0),
		"wall": Color(0.6, 0.75, 0.9),
		"camp": Color(0.85, 0.45, 0.25),
	}
	m.skin = {"style": "fibreglass", "base": Color(0.55, 0.75, 0.95), "alt": Color(0.75, 0.87, 1.0), "seam": Color(0.25, 0.35, 0.5)}
	m.zones = [
		ZoneDef.from({
			"id": "foothills", "title": "Foothills",
			"segments": 5, "slope_deg": Vector2(12, 20), "width": 10.0,
			"surfaces": {"wet": 3, "ice": 2, "pad": 1}, "ridge_chance": 0.8,
			"pieces": {"straight": 3, "turn": 2, "step": 1, "wide": 1},
			"features": {"bump": 2, "island": 2, "shelf": 1, "handles": 1},
		}),
		ZoneDef.from({
			"id": "glacier", "title": "The Glacier",
			"open_chance": 0.25,
			"segments": 7, "slope_deg": Vector2(18, 28), "width": 8.0,
			"surfaces": {"wet": 1, "ice": 5, "pad": 1}, "ridge_chance": 0.5,
			"pieces": {"straight": 2, "turn": 3, "split": 1, "wide": 1, "sweeper": 1}, "bank_deg": 16.0,
			"features": {"island": 3, "net": 1, "shelf": 1, "handles": 1},
			"hazards": PackedStringArray(["icicles"]),
		}),
		ZoneDef.from({
			"id": "blizzard_peak", "title": "Blizzard Peak",
			"open_chance": 0.45,
			"skin": {"style": "worn", "base": Color(0.4, 0.55, 0.8), "wear": 0.8},
			"segments": 7, "slope_deg": Vector2(24, 34), "width": 6.0,
			"surfaces": {"ice": 6, "pad": 1}, "ridge_chance": 0.35,
			"pieces": {"straight": 2, "turn": 1, "step": 3, "pinch": 1}, "step_height": Vector2(2.2, 2.7),
			"features": {"handles": 2, "net": 1, "shelf": 1}, "feature_every": 9.0, "pinch_width": 4.0,
			"rest_every": 3, "hazards": PackedStringArray(["wind"]),
		}),
	]
	return m
