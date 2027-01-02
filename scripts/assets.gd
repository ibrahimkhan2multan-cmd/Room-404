# Loads the generated models, textures and sounds, and puts our materials on the models.
class_name Assets
extends RefCounted

const TEX := "res://assets/textures/"
# name: [texture set, metallic]
const TEXTURED := {
	"wood_dark": ["wood_dark", 0.0], "wood_door": ["wood_door", 0.0], "wood_old": ["wood_old", 0.0],
	"metal_rust": ["metal_rust", 0.35], "metal_green": ["metal_green", 0.25], "metal_black": ["metal_black", 0.3],
	"brass": ["brass", 0.45], "linen": ["linen", 0.0], "blanket": ["blanket", 0.0], "curtain": ["curtain", 0.0],
	"cloth_dark": ["cloth_dark", 0.0], "porcelain": ["porcelain", 0.0], "paper": ["paper", 0.0], "concrete": ["concrete", 0.0],
	"rug": ["rug", 0.0], "wallpaper": ["wallpaper", 0.0], "plaster_wall": ["plaster_wall", 0.0], "ceiling": ["ceiling", 0.0],
	"dado": ["dado", 0.0], "floor_wood": ["floor_wood", 0.0], "tiles": ["tiles", 0.0],
}
# name: [colour, roughness, emission]
const FLAT := {
	"cardboard": [Color(0.44, 0.33, 0.21), 0.95, 0.0], "black": [Color(0.012, 0.01, 0.01), 1.0, 0.0],
	"bulb": [Color(1.0, 0.82, 0.55), 0.4, 3.0], "glass_night": [Color(0.13, 0.22, 0.38), 0.15, 0.55],
	"screen": [Color(0.03, 0.04, 0.045), 0.08, 0.0], "red_glow": [Color(1.0, 0.05, 0.03), 0.5, 3.5],
	"green_glow": [Color(0.15, 0.9, 0.35), 0.5, 1.2], "mirror": [Color(0.14, 0.17, 0.18), 0.04, 0.0],
	"plastic_red": [Color(0.35, 0.03, 0.02), 0.4, 0.0], "book_a": [Color(0.30, 0.08, 0.06), 0.8, 0.0],
	"book_b": [Color(0.08, 0.17, 0.12), 0.8, 0.0], "book_c": [Color(0.10, 0.11, 0.21), 0.8, 0.0],
	"book_d": [Color(0.40, 0.31, 0.16), 0.8, 0.0], "fur": [Color(0.33, 0.22, 0.13), 1.0, 0.0],
	"eyeglow": [Color(0.95, 0.93, 0.80), 0.3, 3.0], "teeth": [Color(1, 1, 1), 0.35, 0.0],
	"hair": [Color(1, 1, 1), 0.6, 0.0], "outfit": [Color(1, 1, 1), 0.85, 0.0], "torch": [Color(1, 1, 1), 0.4, 0.0],
}
const LOOPS := ["ambience", "chase", "breathing", "buzz"]

static var _mats := {}
static var _sounds := {}

static func material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.resource_name = kind
	# vertex colours carry the baked soft shadows
	m.vertex_color_use_as_albedo = true
	if TEXTURED.has(kind):
		var t: String = TEXTURED[kind][0]
		m.albedo_texture = load(TEX + t + "_a.jpg")
		m.metallic = TEXTURED[kind][1]
		if ResourceLoader.exists(TEX + t + "_n.png"):
			m.normal_enabled = true
			m.normal_texture = load(TEX + t + "_n.png")
		if ResourceLoader.exists(TEX + t + "_r.jpg"):
			m.roughness_texture = load(TEX + t + "_r.jpg")
	elif FLAT.has(kind):
		var f: Array = FLAT[kind]
		m.albedo_color = f[0]
		m.roughness = f[1]
		if f[2] > 0.0:
			m.emission_enabled = true
			m.emission = f[0]
			m.emission_energy_multiplier = f[2]
	elif kind == "skin":
		m.roughness = 0.5
		m.normal_enabled = true
		m.normal_texture = load(TEX + "skin_n.png")
		m.normal_scale = 0.8
		m.rim_enabled = true
		m.rim = 0.25
	elif kind == "rags":
		m.albedo_texture = load(TEX + "cloth_dark_a.jpg")
		m.albedo_color = Color(1.6, 1.5, 1.35)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
	elif kind.begins_with("portrait"):
		var i := int(kind.substr(8))
		m.albedo_texture = load(TEX + "portraits_a.jpg")
		m.uv1_scale = Vector3(0.5, 0.5, 1)
		m.uv1_offset = Vector3(0.5 * (i % 2), 0.5 * (i / 2), 0)
		m.roughness = 0.7
	elif kind.begins_with("grime"):
		var i := int(kind.substr(5))
		m.albedo_texture = load(TEX + "grime.png")
		m.uv1_scale = Vector3(0.5, 0.5, 1)
		m.uv1_offset = Vector3(0.5 * (i % 2), 0.5 * (i / 2), 0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.9
	else:
		push_warning("unknown material " + kind)
	_mats[kind] = m
	return m

static func model(kind: String, remap: Dictionary = {}) -> Node3D:
	var node: Node3D = load("res://assets/models/%s.glb" % kind).instantiate()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var source: Material = mi.mesh.surface_get_material(i)
			var wanted: String = source.resource_name if source else "black"
			mi.set_surface_override_material(i, material(remap.get(wanted, wanted)))
	return node

static func sound(kind: String) -> AudioStream:
	if _sounds.has(kind):
		return _sounds[kind]
	var s: AudioStream
	if LOOPS.has(kind):
		s = load("res://assets/audio/%s.ogg" % kind)
		s.loop = true
	else:
		s = load("res://assets/audio/%s.wav" % kind)
	_sounds[kind] = s
	return s
