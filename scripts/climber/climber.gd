class_name Climber
extends RefCounted
## Shared bits for climber looks: loading the Blender parts (assets/models/climber/) and
## tinting a player's rash vest and swim cap in their colour.


## A part from assets/models/climber/<name>/<name>.glb, or null if it hasn't been built.
static func model(name: String) -> Node3D:
	var path := "res://assets/models/climber/%s/%s.glb" % [name, name]
	if not ResourceLoader.exists(path):
		return null
	return (load(path) as PackedScene).instantiate() as Node3D


## Recolour every MAT-tint_* material under `root` in the player's colour: gloves and cap in
## the colour itself, the rash vest and its sleeves a darker shade (so gloves stand out).
static func tint(root: Node, colour: Color) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and mat.resource_name.begins_with("MAT-tint"):
				var t := mat.duplicate() as StandardMaterial3D
				t.albedo_color = colour.darkened(0.3) if "vest" in mat.resource_name else colour
				m.set_surface_override_material(i, t)


## No shadows (first-person arms shouldn't shadow the view).
static func no_shadows(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Two hand models (open, grip) under `parent`, for the right or left hand: fingers along +Z,
## back of the hand +Y. Returns [open, grip].
static func hands(parent: Node3D, right: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in ["glove_open", "glove_grip"]:
		var h := model(n + ("_r" if right else "_l"))
		if h == null:
			h = Node3D.new()
		parent.add_child(h)
		out.append(h)
	out[1].visible = false
	return out


## Show the gripping hand or the open one.
static func set_grip(pair: Array[Node3D], grip: bool) -> void:
	pair[0].visible = not grip
	pair[1].visible = grip
