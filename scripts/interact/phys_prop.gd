class_name PhysProp
extends RigidBody3D
## Loose physical prop. Makes noise when it lands hard — knocking things over matters.

var sfx := "can_clatter"
var noise_kind := "prop"
var _cool := 0.0


static func make(parent: Node3D, pos: Vector3, shape_kind: String, size: Vector3, material: Material,
		mass_kg := 0.3, sound := "can_clatter") -> PhysProp:
	var p := PhysProp.new()
	p.name = "Prop_" + str(parent.get_child_count())
	p.position = pos
	p.mass = mass_kg
	p.sfx = sound
	p.collision_layer = 32
	p.collision_mask = 1 | 2 | 32
	p.contact_monitor = true
	p.max_contacts_reported = 2
	p.can_sleep = true
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	if shape_kind == "cyl":
		var sh := CylinderShape3D.new()
		sh.radius = size.x
		sh.height = size.y
		cs.shape = sh
		mi.mesh = Build.cyl_mesh(size.x, size.y, 10)
	else:
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		mi.mesh = Build.sized_box(size)
	mi.material_override = material
	p.add_child(cs)
	p.add_child(mi)
	parent.add_child(p)
	p.body_entered.connect(p._on_hit)
	return p


func _physics_process(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)


func _on_hit(_other: Node) -> void:
	if _cool > 0.0:
		return
	var v := linear_velocity.length()
	if v < 1.1:
		return
	_cool = 0.35
	Sfx.play_at(sfx, global_position, clampf(-14.0 + v * 3.0, -14.0, 0.0), 16.0, 0.12)
	NoiseSys.emit_kind(global_position, noise_kind, clampf(v / 3.0, 0.4, 1.3))
