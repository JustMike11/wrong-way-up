class_name Cosmetics
extends RefCounted
## The catalogue of looks, R.V. There Yet? style: swimwear and silly costumes, hats, things on
## your face and armbands. A few you start with; the rest are in prizes on the climb (grab one
## and you're wearing it). Change at the changing hut by the start pool.
##
## A look is {outfit, hat, face, arms}: item ids ("" = nothing in that slot). Models are
## assets/models/cosmetics/<id>/ (tools/blender/build_cosmetics.py), built in body space.
## Unlocks and the look you last wore are saved on this machine (user://wardrobe.cfg).

const SLOTS: Array[String] = ["outfit", "hat", "face", "arms"]
const SLOT_TITLES := {"outfit": "Outfit", "hat": "Hat", "face": "Face", "arms": "Arms"}
const DEFAULT_LOOK := {"outfit": "rash_vest", "hat": "swim_cap", "face": "goggles", "arms": ""}

## sleeves: "vest" (rash vest sleeves in your colour), "bare", or a Color (costume sleeves).
## legs: "band" (shorts legs; shorts "navy" or "tint" = your colour) or "bare".
## hood: a model worn on the head instead of a hat.
const ITEMS := {
	# Outfits
	"rash_vest": {"slot": "outfit", "title": "Rash Vest", "starter": true, "sleeves": "vest", "legs": "band", "shorts": "navy"},
	"board_shorts": {"slot": "outfit", "title": "Board Shorts", "starter": true, "sleeves": "bare", "legs": "band", "shorts": "tint"},
	"budgie_smugglers": {"slot": "outfit", "title": "Budgie Smugglers", "sleeves": "bare", "legs": "bare"},
	"bikini": {"slot": "outfit", "title": "Bikini", "sleeves": "bare", "legs": "bare"},
	"stripy_swimsuit": {"slot": "outfit", "title": "Old-Timey Stripy Swimsuit", "sleeves": "bare", "legs": "band", "shorts": "tint"},
	"banana_suit": {"slot": "outfit", "title": "Banana Suit", "sleeves": Color(1.0, 0.84, 0.12), "legs": "bare", "hood": "banana_top"},
	"shark_suit": {"slot": "outfit", "title": "Shark Suit", "sleeves": Color(0.42, 0.5, 0.6), "legs": "bare", "hood": "shark_hood"},
	"flamingo_float": {"slot": "outfit", "title": "Flamingo Float", "sleeves": "bare", "legs": "band", "shorts": "tint"},
	# Hats
	"swim_cap": {"slot": "hat", "title": "Swim Cap", "starter": true},
	"bucket_hat": {"slot": "hat", "title": "Bucket Hat"},
	"propeller_beanie": {"slot": "hat", "title": "Propeller Beanie"},
	"crown": {"slot": "hat", "title": "Crown", "rare": true},
	"traffic_cone": {"slot": "hat", "title": "Traffic Cone"},
	"viking_helmet": {"slot": "hat", "title": "Pool-Noodle Viking Helmet"},
	"rubber_chicken": {"slot": "hat", "title": "Rubber Chicken"},
	# Faces
	"goggles": {"slot": "face", "title": "Goggles", "starter": true},
	"heart_shades": {"slot": "face", "title": "Heart Sunglasses"},
	"googly_goggles": {"slot": "face", "title": "Googly Eyes"},
	"disguise_glasses": {"slot": "face", "title": "Disguise Glasses"},
	"snorkel_mask": {"slot": "face", "title": "Snorkel Mask"},
	# Arms
	"armbands": {"slot": "arms", "title": "Armbands", "starter": true},
	"giant_armbands": {"slot": "arms", "title": "Giant Armbands"},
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


## Fill in missing slots and drop anything that isn't a real item for its slot.
static func clean(look: Variant) -> Dictionary:
	var out := DEFAULT_LOOK.duplicate()
	if look is Dictionary:
		for slot in SLOTS:
			var id := String(look.get(slot, out[slot]))
			if id == "" and slot != "outfit":
				out[slot] = ""
			elif ITEMS.has(id) and ITEMS[id].slot == slot:
				out[slot] = id
	return out


static func signature(look: Dictionary) -> String:
	return "%s/%s/%s/%s" % [look.outfit, look.hat, look.face, look.arms]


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
	var look := clean(_cfg().get_value("wardrobe", "look", DEFAULT_LOOK))
	for slot in SLOTS:
		if not owns(look[slot]):
			look[slot] = DEFAULT_LOOK[slot]
	return look


static func save_look(look: Dictionary) -> void:
	var cfg := _cfg()
	cfg.set_value("wardrobe", "look", clean(look))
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


## Recolour MAT-tint_* and MAT-shorts materials under `root` for this player and look.
static func paint(root: Node, colour: Color, look: Dictionary) -> void:
	var o := item(look.get("outfit", "rash_vest"))
	var sleeves: Variant = o.get("sleeves", "vest")
	var vest: Color = sleeves if sleeves is Color else colour.darkened(0.3)
	var shorts: Color = colour if o.get("shorts", "navy") == "tint" else Color(0.08, 0.12, 0.3)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat == null:
				continue
			var name := mat.resource_name
			var c := Color.TRANSPARENT
			if name == "MAT-tint_vest" or name == "MAT-tint_vest_rib":
				c = vest
			elif name == "MAT-shorts":
				c = shorts
			elif name.begins_with("MAT-tint"):
				c = colour
			if c != Color.TRANSPARENT:
				var t := mat.duplicate() as StandardMaterial3D
				t.albedo_color = c
				m.set_surface_override_material(i, t)
