class_name Build
extends RefCounted
## Shared mesh/material helpers for code-built worlds.
##
## Static geometry uses ONE unit BoxMesh scaled per instance together with
## world-triplanar materials, so the renderer can batch it and no UV work is needed.
## Texture sets live in res://assets/textures/<set>/{color,normal,rough}.jpg and are
## looked up by name — swapping a folder swaps the look, no code changes.

const TEX_DIR := "res://assets/textures/"

## Flat fallback colours used when a texture set is missing (gray-box / placeholder).
const FALLBACK := {
	"wood_floor": Color(0.36, 0.25, 0.16), "plaster": Color(0.74, 0.70, 0.62),
	"wallpaper": Color(0.62, 0.60, 0.48), "siding": Color(0.78, 0.77, 0.72),
	"barn_wood": Color(0.42, 0.12, 0.09), "planks": Color(0.40, 0.31, 0.22),
	"grass": Color(0.16, 0.20, 0.10), "gravel": Color(0.42, 0.40, 0.37),
	"dirt": Color(0.24, 0.19, 0.13), "metal_roof": Color(0.36, 0.38, 0.40),
	"concrete": Color(0.46, 0.46, 0.44), "brick": Color(0.40, 0.22, 0.17),
	"fabric": Color(0.36, 0.33, 0.30), "tiles": Color(0.72, 0.72, 0.68),
	"bark": Color(0.20, 0.16, 0.12), "shingles": Color(0.20, 0.20, 0.21),
	"wood": Color(0.33, 0.22, 0.13), "rust": Color(0.36, 0.20, 0.12),
	"hay": Color(0.62, 0.52, 0.26), "linoleum": Color(0.60, 0.56, 0.46),
	"stone": Color(0.40, 0.40, 0.38), "carpet": Color(0.34, 0.27, 0.24),
}

static var _unit_box: BoxMesh
static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


static func unit_box() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box


static func has_set(set_name: String) -> bool:
	return ResourceLoader.exists(TEX_DIR + set_name + "/color.jpg")


## Textured PBR material. `world` = world-space triplanar (static geometry);
## pass false for anything that moves so the texture travels with it.
static func mat(set_name: String, tint := Color.WHITE, scale := 1.0, world := true,
		rough_mul := 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%.3f|%s|%.2f" % [set_name, tint.to_html(), scale, world, rough_mul]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE * scale
	m.uv1_triplanar_sharpness = 4.0
	if has_set(set_name):
		m.albedo_texture = load(TEX_DIR + set_name + "/color.jpg")
		m.albedo_color = tint
		var np := TEX_DIR + set_name + "/normal.jpg"
		if ResourceLoader.exists(np):
			m.normal_enabled = true
			m.normal_texture = load(np)
		var rp := TEX_DIR + set_name + "/rough.jpg"
		if ResourceLoader.exists(rp):
			m.roughness_texture = load(rp)
		m.roughness = clampf(rough_mul, 0.0, 1.0)
	else:
		var c: Color = FALLBACK.get(set_name, Color(0.5, 0.5, 0.5))
		m.albedo_color = c * tint
		m.roughness = 0.9
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


static func flat(color: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var key := "flat|%s|%.2f|%.2f" % [color.to_html(), rough, metal]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m


static func emissive(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "emi|%s|%.2f" % [color.to_html(), energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	_mats[key] = m
	return m


## Image-textured flat material (posters, drawings, labels). Cached per path.
static func image_mat(path: String, emission := 0.0, alpha := false) -> StandardMaterial3D:
	var key := "img|%s|%.2f|%s" % [path, emission, alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	else:
		m.albedo_color = Color(0.8, 0.78, 0.7)
	m.roughness = 0.9
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission = Color.WHITE
		m.emission_energy_multiplier = emission
	_mats[key] = m
	return m


static func cyl_mesh(radius: float, height: float, sides := 12, top_radius := -1.0) -> CylinderMesh:
	var tr := radius if top_radius < 0.0 else top_radius
	var key := "cyl|%.3f|%.3f|%d|%.3f" % [radius, height, sides, tr]
	if _meshes.has(key):
		return _meshes[key]
	var c := CylinderMesh.new()
	c.bottom_radius = radius
	c.top_radius = tr
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	_meshes[key] = c
	return c


static func sphere_mesh(radius: float, segs := 12) -> SphereMesh:
	var key := "sph|%.3f|%d" % [radius, segs]
	if _meshes.has(key):
		return _meshes[key]
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segs
	s.rings = maxi(segs / 2, 4)
	_meshes[key] = s
	return s


static func quad_mesh(size: Vector2) -> QuadMesh:
	var key := "quad|%.3f|%.3f" % [size.x, size.y]
	if _meshes.has(key):
		return _meshes[key]
	var q := QuadMesh.new()
	q.size = size
	_meshes[key] = q
	return q


## Sized box mesh for things that move (texture stays attached).
static func sized_box(size: Vector3) -> BoxMesh:
	var key := "box|%.3f|%.3f|%.3f" % [size.x, size.y, size.z]
	if _meshes.has(key):
		return _meshes[key]
	var b := BoxMesh.new()
	b.size = size
	_meshes[key] = b
	return b


static func deg3(rot_deg: Vector3) -> Vector3:
	return Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))


## Add a box collision shape to any CollisionObject3D.
static func add_box_shape(body: CollisionObject3D, center: Vector3, size: Vector3,
		rot_deg := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = center
	cs.rotation = deg3(rot_deg)
	body.add_child(cs)
	return cs


## Free-standing movable mesh box (local triplanar) parented anywhere.
## Drop a model's per-surface override materials before it is freed. A mesh instance that
## is thrown away while it still has something to tell the renderer would otherwise point
## at materials that died a moment before it (an error under the headless renderer).
static func drop_overrides(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.get_surface_override_material_count():
			mi.set_surface_override_material(i, null)
	for c in n.get_children():
		drop_overrides(c)


static func loose_box(parent: Node3D, center: Vector3, size: Vector3, material: Material,
		rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = sized_box(size)
	mi.material_override = material
	mi.position = center
	mi.rotation = deg3(rot_deg)
	parent.add_child(mi)
	return mi


static func omni(parent: Node3D, pos: Vector3, color: Color, energy: float, range_m: float,
		shadows := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadows
	l.shadow_bias = 0.06
	l.light_bake_mode = Light3D.BAKE_DISABLED
	parent.add_child(l)
	return l


## Kelvin-ish helper colours for practical lights.
const TUNGSTEN := Color(1.0, 0.72, 0.42)
const TUNGSTEN_DIM := Color(1.0, 0.62, 0.32)
const FLUORESCENT := Color(0.80, 0.95, 0.88)
const TV_BLUE := Color(0.55, 0.68, 1.0)
const MOON := Color(0.52, 0.68, 0.74)
