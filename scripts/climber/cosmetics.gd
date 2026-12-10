class_name Cosmetics
extends RefCounted
## The catalogue of looks, R.V. There Yet? style: swimwear and silly costumes, hats, things on
## your face and armbands. A few you start with; the rest are in prizes on the climb (grab one
## and you're wearing it). Change at the changing hut by the start pool.
##
## A look: the items you've found ({outfit, hat, face, arms}: ids, "" = nothing) and, like
## Ferrymen's (its Look, wardrobe and face painter, ported), who you are: skin, hair and hair
## colour, painted eyes and mouth, and your own colours for the parts of your outfit and hat
## ("outfit:Vest", "hat:Band"). Models are assets/models/cosmetics/<id>/ (build_cosmetics.py),
## the clothes are layers of the body (build_climber.py). Unlocks and the look you last wore
## are saved on this machine (user://wardrobe.cfg); someone new gets a random look.

const SLOTS: Array[String] = ["outfit", "hat", "face", "arms"]
const SLOT_TITLES := {"outfit": "Outfit", "hat": "Hat", "face": "Eyewear", "arms": "Arms"}
const DEFAULT_LOOK := {"outfit": "rash_vest", "hat": "", "face": "", "arms": "", "skin": Color("d39b72"),
	"hair": "curly", "hair_colour": Color("3b2a1e"), "eyes": "dots", "mouth": "smile", "colours": {}}

## From Ferrymen's Look: skin tones light to deep, hair colours (natural first), clothes colours.
const SKINS := [Color("f6d3b8"), Color("f2c4a2"), Color("e2a57c"), Color("d39b72"), Color("c58a5c"),
		Color("b97c55"), Color("95603d"), Color("7a4a2c"), Color("6e4229"), Color("4f2e1d")]
const HAIR_COLOURS := [Color("1e1a17"), Color("3b2a1e"), Color("5a3a22"), Color("8a5a32"), Color("b07a3e"),
		Color("d8b06a"), Color("e8d39a"), Color("a6402a"), Color("c8c4bc"), Color("f2efe8"),
		Color("3a66b0"), Color("c0508a")]
const CLOTHES := [Color("f2f2ee"), Color("b8b8b4"), Color("5a5a5e"), Color("1e1e22"), Color("23365c"),
		Color("3a6ab8"), Color("6aa8d8"), Color("2e6a3a"), Color("7aa84a"), Color("e8c84a"),
		Color("e88a2a"), Color("c0392b"), Color("7a2a3a"), Color("8a4ab8"), Color("6a4a2e"),
		Color("c8a87a")]
## Hairstyles (assets/models/cosmetics/hair_<id>): free for everyone. tall: hidden under any hat
## (it wouldn't fit); the rest hide their top under a covering hat and keep what hangs.
const HAIR := {
	"": {"title": "Bald"}, "buzz": {"title": "Buzz cut"}, "curly": {"title": "Short curls"},
	"afro": {"title": "Afro", "tall": true}, "puffs": {"title": "Afro puffs", "tall": true},
	"braids": {"title": "Box braids"}, "locs": {"title": "Locs"}, "bun": {"title": "Top bun", "tall": true},
	"ponytail": {"title": "Ponytail"}, "bob": {"title": "Bob"}, "long": {"title": "Long"},
	"mohawk": {"title": "Mohawk", "tall": true}, "pigtails": {"title": "Pigtails"},
}

## sleeves: "vest" (rash vest sleeves in your colour), "bare", or a Color (costume sleeves).
## legs: "band" (shorts legs; shorts "navy" or "tint" = your colour) or "bare".
## hood: a model worn on the head instead of a hat.
const ITEMS := {
	# Outfits
	"rash_vest": {"slot": "outfit", "title": "Rash Vest", "starter": true, "sleeves": "vest", "legs": "band", "shorts": "navy", "parts": {"Vest": "MAT-tint_vest", "Shorts": "MAT-shorts"}},
	"board_shorts": {"slot": "outfit", "title": "Board Shorts", "starter": true, "sleeves": "bare", "legs": "band", "shorts": "tint", "parts": {"Shorts": "MAT-tint_shorts", "Stripe": "MAT-white"}},
	"budgie_smugglers": {"slot": "outfit", "title": "Budgie Smugglers", "sleeves": "bare", "legs": "bare", "parts": {"Trunks": "MAT-tint_swim"}},
	"bikini": {"slot": "outfit", "title": "Bikini", "sleeves": "bare", "legs": "bare", "parts": {"Bikini": "MAT-tint_swim"}},
	"stripy_swimsuit": {"slot": "outfit", "title": "Old-Timey Stripy Swimsuit", "sleeves": "bare", "legs": "band", "shorts": "tint", "parts": {"Stripes": "MAT-tint_shorts", "Other stripes": "MAT-white"}},
	"banana_suit": {"slot": "outfit", "title": "Banana Suit", "sleeves": Color(1.0, 0.84, 0.12), "legs": "bare", "hood": "banana_top", "parts": {"Banana": "MAT-banana"}},
	"shark_suit": {"slot": "outfit", "title": "Shark Suit", "sleeves": Color(0.42, 0.5, 0.6), "legs": "bare", "hood": "shark_hood", "parts": {"Shark": "MAT-shark", "Belly": "MAT-white"}},
	"flamingo_float": {"slot": "outfit", "title": "Flamingo Float", "sleeves": "bare", "legs": "band", "shorts": "tint", "parts": {"Shorts": "MAT-tint_shorts", "Stripe": "MAT-white", "Flamingo": "MAT-flamingo"}},
	# Hats
	"swim_cap": {"slot": "hat", "title": "Swim Cap", "starter": true, "covers": true, "parts": {"Cap": "MAT-tint_cap"}},
	"bucket_hat": {"slot": "hat", "title": "Bucket Hat", "covers": true, "parts": {"Hat": "MAT-khaki", "Band": "MAT-tint_cap"}},
	"propeller_beanie": {"slot": "hat", "title": "Propeller Beanie", "covers": true},
	"crown": {"slot": "hat", "title": "Crown", "rare": true, "parts": {"Crown": "MAT-gold"}},
	"traffic_cone": {"slot": "hat", "title": "Traffic Cone", "covers": true, "parts": {"Cone": "MAT-cone"}},
	"viking_helmet": {"slot": "hat", "title": "Pool-Noodle Viking Helmet", "covers": true, "parts": {"Helmet": "MAT-steel", "Horns": "MAT-noodle"}},
	"rubber_chicken": {"slot": "hat", "title": "Rubber Chicken", "parts": {"Chicken": "MAT-chicken"}},
	# Faces
	"goggles": {"slot": "face", "title": "Goggles", "starter": true, "parts": {"Strap": "MAT-goggle_strap"}},
	"heart_shades": {"slot": "face", "title": "Heart Sunglasses", "parts": {"Lenses": "MAT-heart_lens"}},
	"googly_goggles": {"slot": "face", "title": "Googly Eyes"},
	"disguise_glasses": {"slot": "face", "title": "Disguise Glasses"},
	"snorkel_mask": {"slot": "face", "title": "Snorkel Mask"},
	# Arms
	"armbands": {"slot": "arms", "title": "Armbands", "starter": true, "parts": {"Armbands": "MAT-armband"}},
	"giant_armbands": {"slot": "arms", "title": "Giant Armbands", "parts": {"Armbands": "MAT-armband"}},
	"duck_armbands": {"slot": "arms", "title": "Duck Armbands"},
}

static var save_path := "user://wardrobe.cfg"   ## tests point this somewhere else


static func item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


static func title(id: String) -> String:
	return String(item(id).get("title", "Nothing")) if id != "" else "Nothing"


## Every item for a slot, in catalogue order ("" first: nothing, except for outfits).
static func slot_items(slot: String) -> Array[String]:
	var out: Array[String] = []
	if slot != "outfit":
		out.append("")
	for id in ITEMS:
		if ITEMS[id].slot == slot:
			out.append(id)
	return out


## Items you can find on the climb (everything you don't start with).
static func findable() -> Array[String]:
	var out: Array[String] = []
	for id in ITEMS:
		if not ITEMS[id].get("starter", false):
			out.append(id)
	return out


## Fill in missing slots and drop anything that isn't real: whatever arrives (saved, or from
## another player) can't break anything.
static func clean(look: Variant) -> Dictionary:
	var out := DEFAULT_LOOK.duplicate(true)
	if not (look is Dictionary):
		return out
	for slot in SLOTS:
		var id := String(look.get(slot, out[slot]))
		if id == "" and slot != "outfit":
			out[slot] = ""
		elif ITEMS.has(id) and ITEMS[id].slot == slot:
			out[slot] = id
	out.skin = _colour(look.get("skin"), out.skin)
	out.hair_colour = _colour(look.get("hair_colour"), out.hair_colour)
	if HAIR.has(String(look.get("hair", out.hair))):
		out.hair = String(look.get("hair", out.hair))
	if String(look.get("eyes", "")) in FacePainter.EYES:
		out.eyes = String(look.eyes)
	if String(look.get("mouth", "")) in FacePainter.MOUTHS:
		out.mouth = String(look.mouth)
	var parts: Variant = look.get("colours", {})
	if parts is Dictionary:
		for key in parts:
			if key is String and key in part_keys(out):
				out.colours[key] = _colour(parts[key], Color.WHITE)
	return out


static func _colour(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback


## The colourable parts of a look's outfit, hat, eyewear and armbands: "outfit:Vest", ...
static func part_keys(look: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for slot in SLOTS:
		for part in item(String(look.get(slot, ""))).get("parts", {}):
			out.append("%s:%s" % [slot, part])
	return out


static func signature(look: Dictionary) -> String:
	var parts: Array[String] = []
	for key in look.colours:
		parts.append("%s=%s" % [key, (look.colours[key] as Color).to_html(false)])
	parts.sort()
	return "%s/%s/%s/%s/%s/%s/%s/%s/%s/%s" % [look.outfit, look.hat, look.face, look.arms, look.skin.to_html(false),
		look.hair, look.hair_colour.to_html(false), look.eyes, look.mouth, ",".join(parts)]


## Someone new: their own skin, hair and face, in a rash vest or board shorts.
static func random_look() -> Dictionary:
	var look := DEFAULT_LOOK.duplicate(true)
	look.outfit = ["rash_vest", "board_shorts"].pick_random()
	look.skin = SKINS.pick_random()
	look.hair = HAIR.keys().pick_random() if randf() < 0.9 else ""
	look.hair_colour = HAIR_COLOURS.slice(0, 9).pick_random()
	look.eyes = FacePainter.EYES.pick_random()
	look.mouth = ["smile", "grin", "flat", "smirk"].pick_random()
	return look


## Anything you own, any face, any colours (the wardrobe's Randomise).
static func anything() -> Dictionary:
	var look := random_look()
	for slot in SLOTS:
		var mine := slot_items(slot).filter(func(id): return owns(id))
		look[slot] = mine.pick_random()
	look.hair_colour = HAIR_COLOURS.pick_random()
	look.mouth = FacePainter.MOUTHS.pick_random()
	for key in part_keys(look):
		if randf() < 0.5:
			look.colours[key] = CLOTHES.pick_random()
	return clean(look)


# --- This machine's wardrobe --------------------------------------------------------

static func _cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	return cfg


static func unlocked() -> Array[String]:
	var out: Array[String] = []
	var got: Array = _cfg().get_value("wardrobe", "unlocked", [])
	for id in ITEMS:
		if ITEMS[id].get("starter", false) or got.has(id):
			out.append(id)
	return out


static func owns(id: String) -> bool:
	return id == "" or unlocked().has(id)


## Returns true if it's new.
static func unlock(id: String) -> bool:
	if not ITEMS.has(id) or owns(id):
		return false
	var cfg := _cfg()
	var got: Array = cfg.get_value("wardrobe", "unlocked", [])
	got.append(id)
	cfg.set_value("wardrobe", "unlocked", got)
	cfg.save(save_path)
	return true


static func saved_look() -> Dictionary:
	var cfg := _cfg()
	if not cfg.has_section_key("wardrobe", "look"):
		save_look(random_look())   # someone new: their own look, so nobody's a clone
		cfg = _cfg()
	var look := clean(cfg.get_value("wardrobe", "look", DEFAULT_LOOK))
	for slot in SLOTS:
		if not owns(look[slot]):
			look[slot] = DEFAULT_LOOK[slot]
	return look


static func save_look(look: Dictionary) -> void:
	var cfg := _cfg()
	var c := clean(look)
	var colours := {}
	for key in c.colours:
		colours[key] = (c.colours[key] as Color).to_html(false)
	c.colours = colours
	c.skin = c.skin.to_html(false)
	c.hair_colour = c.hair_colour.to_html(false)
	cfg.set_value("wardrobe", "look", c)
	cfg.save(save_path)


# --- Putting it on ------------------------------------------------------------------

## A model from assets/models/cosmetics/, or null.
static func model(id: String) -> Node3D:
	var path := "res://assets/models/cosmetics/%s/%s.glb" % [id, id]
	if id == "" or not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


## Arm and leg segment models for an outfit: [upper arm, forearm, thigh].
static func limb_models(look: Dictionary) -> Array[String]:
	var o := item(look.get("outfit", "rash_vest"))
	var sleeves: Variant = o.get("sleeves", "vest")
	var bare: bool = sleeves is String and sleeves == "bare"
	return [
		"upper_arm_bare" if bare else "upper_arm",
		"forearm_bare" if bare else "forearm",
		"thigh" if o.get("legs", "band") == "band" else "thigh_bare",
	]


## Recolour everything under `root` for this player and look: skin, hair and brows, your
## colour on MAT-tint_* (the rash vest a darker shade), the outfit's shorts.
static func paint(root: Node, colour: Color, look: Dictionary) -> void:
	var o := item(look.get("outfit", "rash_vest"))
	var sleeves: Variant = o.get("sleeves", "vest")
	var vest: Color = sleeves if sleeves is Color else colour.darkened(0.3)
	var shorts: Color = colour if o.get("shorts", "navy") == "tint" else Color(0.08, 0.12, 0.3)
	var by_name := {"MAT-skin": look.skin, "MAT-hair": look.hair_colour, "MAT-brow": look.hair_colour.darkened(0.15),
		"MAT-tint_vest": vest, "MAT-tint_vest_rib": vest, "MAT-shorts": shorts}
	# Your own colour for a part, wherever that part's material turns up on you (sleeves too).
	var mine := {}
	for slot in SLOTS:
		var parts: Dictionary = item(String(look.get(slot, ""))).get("parts", {})
		for part in parts:
			var key := "%s:%s" % [slot, part]
			if look.colours.has(key):
				mine[parts[part]] = look.colours[key]
	_recolour(root, by_name, colour, mine)


static func _recolour(root: Node, by_name: Dictionary, colour: Color, mine: Dictionary) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null:
				continue
			var name := mat.resource_name
			var c := Color.TRANSPARENT
			if mine.has(name):
				c = mine[name]
			elif by_name.has(name):
				c = by_name[name]
			elif name.begins_with("MAT-tint"):
				c = colour
			if c != Color.TRANSPARENT:
				var t := mat.duplicate() as StandardMaterial3D
				t.albedo_color = c
				m.set_surface_override_material(i, t)
