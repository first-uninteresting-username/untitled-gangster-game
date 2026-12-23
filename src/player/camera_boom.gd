class_name CameraBoom
## Places the over-the-shoulder camera. The simulation aims from the same place that is drawn.

const RADIUS: float = 0.2
const SHOULDER: Vector3 = Vector3(0.8, 0.4, 3.9)
const AIM_SHOULDER: Vector3 = Vector3(0.8, 0.3, 2.6)
const VEHICLE_SHOULDER: Vector3 = Vector3(0.0, 2.0, 9.0)


## Returns the camera position behind [param eye], pulled in front of anything in the way.
static func place(
	space: PhysicsDirectSpaceState3D,
	eye: Vector3,
	view: Basis,
	offset: Vector3,
	exclude: Array[RID],
) -> Vector3:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = RADIUS
	query.shape = sphere
	query.transform.origin = eye
	query.motion = view * offset
	query.exclude = exclude
	return eye + query.motion * space.cast_motion(query)[0]
