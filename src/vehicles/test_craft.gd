class_name TestCraft
extends Vehicle
## A gray-box craft that circles forever. It lets M1 test hooking onto, hijacking and leaving a
## moving vehicle before real vehicles exist.

var center: Vector3 = Vector3.ZERO
var radius: float = 30.0
var speed: float = 15.0

var _angle: float = 0.0


static func create(at: Vector3, orbit_radius: float, orbit_speed: float) -> TestCraft:
	var craft: TestCraft = TestCraft.new()
	craft.center = at
	craft.radius = orbit_radius
	craft.speed = orbit_speed
	craft.position = at + Vector3(orbit_radius, 0.0, 0.0)
	var size: Vector3 = Vector3(2.4, 1.0, 4.5)
	craft.seat = Vector3(0.0, size.y / 2.0, 0.0)
	var collision: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	collision.shape = box
	craft.add_child(collision)
	var visual: Node3D = Content.create_asset("base:placeholder/box")
	visual.scale = size
	craft.add_child(visual)
	return craft


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_angle = wrapf(_angle + speed / radius * delta, 0.0, TAU)
	var out: Vector3 = Vector3(cos(_angle), 0.0, sin(_angle))
	var forward: Vector3 = Vector3(-sin(_angle), 0.0, cos(_angle))
	velocity = forward * speed
	global_transform = Transform3D(Basis.looking_at(forward), center + out * radius)
