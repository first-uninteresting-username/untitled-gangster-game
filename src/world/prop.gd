class_name Prop
extends RigidBody3D
## A physics object built from a content entry of type "prop".

## Props with this tag are light: the hook yanks them, and a fast player knocks them away.
const YANK_TAG: String = "hook.yank"
const EXPLOSIVE_TAG: String = "effect.explosive"

## A kicked barrel ignores what it touches for this long, so it leaves the foot first.
const ARM_S: float = 0.08

var content_id: String = ""

var _numbers: TuningGroup = null
var _armed_by: Node3D = null
var _arm_left: float = 0.0
var _fuse_left: float = -1.0


static func create(entry: Dictionary) -> Prop:
	var prop: Prop = Prop.new()
	prop.content_id = entry["id"]
	prop.mass = entry["mass_kg"]
	if Tags.any_match(ContentRegistry.tags_of(entry), YANK_TAG):
		prop.add_to_group(GrappleHook.YANK_GROUP)
	var size: Vector3 = Vector3(entry["size"][0], entry["size"][1], entry["size"][2])
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = _shape(entry["shape"], size)
	prop.add_child(collision)
	var visual: Node3D = Content.create_asset(entry["asset"])
	# Placeholders are stretched to the gameplay size. Real models are authored at theirs.
	var tags: Array[String] = ContentRegistry.tags_of(Content.get_entry(entry["asset"]))
	if Tags.any_match(tags, "asset.placeholder") and visual is MeshInstance3D:
		visual.scale = size / (visual as MeshInstance3D).get_aabb().size
	prop.add_child(visual)
	if entry.has("health"):
		var health: Health = Health.create(entry["health"])
		health.tags = ContentRegistry.tags_of(entry)
		health.died.connect(prop.break_apart)
		prop.add_child(health)
	if Tags.any_match(ContentRegistry.tags_of(entry), EXPLOSIVE_TAG):
		prop.make_explosive()
	return prop


func _ready() -> void:
	# Entering the tree switches it on.
	set_physics_process(false)


func make_explosive() -> void:
	_numbers = TuningGroup.new(Weapon.SHARED)
	contact_monitor = true
	max_contacts_reported = 4


func is_explosive() -> bool:
	return _numbers != null


## Explodes at the next thing it touches. [param by] gets the credit.
func arm(by: Node3D) -> void:
	_armed_by = by
	_arm_left = ARM_S
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if _fuse_left >= 0.0:
		_fuse_left -= delta
		if _fuse_left < 0.0:
			_explode()
		return
	_arm_left -= delta
	if _arm_left <= 0.0 and get_contact_count() > 0:
		_explode()


## Its health ran out.
func break_apart(hit: Damage) -> void:
	if not is_explosive():
		queue_free()
		return
	_armed_by = hit.source
	# A short fuse makes a row of barrels go off one after another.
	_fuse_left = _numbers.number("barrel_fuse_s")
	set_physics_process(true)


func _explode() -> void:
	set_physics_process(false)
	# Out of the way first, or it would shield others and hit itself.
	collision_layer = 0
	hide()
	queue_free()
	Blast.go(
		get_world_3d(),
		_armed_by if is_instance_valid(_armed_by) else null,
		global_position,
		_numbers.number("barrel_radius"),
		_numbers.number("barrel_damage"),
		_numbers.number("barrel_push"),
		["damage.blast"],
		_numbers.number("barrel_self_share"),
	)


static func _shape(kind: String, size: Vector3) -> Shape3D:
	match kind:
		"capsule":
			var capsule: CapsuleShape3D = CapsuleShape3D.new()
			capsule.height = size.y
			capsule.radius = size.x / 2.0
			return capsule
		"cylinder":
			var cylinder: CylinderShape3D = CylinderShape3D.new()
			cylinder.height = size.y
			cylinder.radius = size.x / 2.0
			return cylinder
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	return box
