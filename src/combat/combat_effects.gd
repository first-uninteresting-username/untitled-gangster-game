class_name CombatEffects
extends Node3D
## Shows combat: tracers, sparks, chunks, soul streams and the short freeze on kills. It only
## listens to `Events`, and everything comes from fixed pools.

const TRACERS: int = 64
const SPARKS: int = 24
const GIBS: int = 72
const ORBS: int = 64
const FLASHES: int = 8
const EXPLOSIONS: int = 6

const TRACER_S: float = 0.09
const GIB_S: float = 2.5
const GIBS_PER_BODY: int = 7
const GIB_SIZE: float = 0.24
const SHAKE_RANGE: float = 28.0
const ORB_S: float = 0.65
const ORB_SPREAD: float = 2.2
const FREEZE_S: float = 0.05
const FREEZE_SCALE: float = 0.08
const FREEZE: StringName = &"hit_stop"

const TRACER_COLOR: Color = Color(1.0, 0.92, 0.6)
const SPARK_COLOR: Color = Color(1.0, 0.8, 0.45)
const BLOOD_COLOR: Color = Color(0.85, 0.12, 0.2)
const SOUL_COLOR: Color = Color(0.45, 1.0, 0.85)
const GIB_COLORS: Array[Color] = [
	Color(0.85, 0.12, 0.2),
	Color(0.62, 0.06, 0.14),
	Color(0.95, 0.55, 0.5),
]

var _tracers: Array[MeshInstance3D] = []
var _tracer_left: Array[float] = []
var _next_tracer: int = 0
var _sparks: Array[CPUParticles3D] = []
var _next_spark: int = 0
var _gibs: Array[RigidBody3D] = []
var _gib_left: Array[float] = []
var _next_gib: int = 0
var _chunk: BoxMesh = BoxMesh.new()
var _chunk_colors: Array[StandardMaterial3D] = []
var _scrap: StandardMaterial3D = StandardMaterial3D.new()
var _orbs: Array[MeshInstance3D] = []
var _orb_from: Array[Vector3] = []
var _orb_bend: Array[Vector3] = []
var _orb_time: Array[float] = []
var _next_orb: int = 0
var _flashes: Array[MuzzleFlash] = []
var _next_flash: int = 0
var _explosions: Array[Explosion] = []
var _next_explosion: int = 0
var _freeze_left: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_build_tracers()
	_build_sparks()
	_build_gibs()
	_build_orbs()
	for i: int in FLASHES:
		_flashes.append(MuzzleFlash.new())
		add_child(_flashes[i])
	for i: int in EXPLOSIONS:
		_explosions.append(Explosion.new())
		add_child(_explosions[i])
	Events.muzzle_flashed.connect(_on_muzzle_flashed)
	Events.exploded.connect(_on_exploded)
	Events.shot_traced.connect(_on_shot_traced)
	Events.surface_hit.connect(_on_surface_hit)
	Events.damaged.connect(_on_damaged)
	Events.killed.connect(_on_killed)


func _exit_tree() -> void:
	Clock.clear_scale(FREEZE)


func _physics_process(delta: float) -> void:
	if _freeze_left > 0.0:
		# Ticks are constant in real time.
		_freeze_left -= 1.0 / Engine.physics_ticks_per_second
		if _freeze_left <= 0.0:
			Clock.clear_scale(FREEZE)
	for i: int in GIBS:
		if _gib_left[i] > 0.0:
			_gib_left[i] -= delta
			if _gib_left[i] <= 0.0:
				_park(_gibs[i])


func _process(delta: float) -> void:
	for i: int in TRACERS:
		if _tracer_left[i] > 0.0:
			_tracer_left[i] -= delta
			_tracers[i].transparency = 1.0 - clampf(_tracer_left[i] / TRACER_S, 0.0, 1.0)
			_tracers[i].visible = _tracer_left[i] > 0.0
	_fly_orbs(delta)


func _on_shot_traced(from: Vector3, to: Vector3, is_heavy: bool) -> void:
	var along: Vector3 = to - from
	if along.length() < 0.5:
		return
	var width: float = 0.16 if is_heavy else 0.035
	var up: Vector3 = Vector3.UP if absf(along.normalized().y) < 0.99 else Vector3.RIGHT
	var turned: Basis = Basis.looking_at(along, up)
	var tracer: MeshInstance3D = _tracers[_next_tracer]
	tracer.global_transform = Transform3D(
		turned * Basis.from_scale(Vector3(width, width, along.length())),
		(from + to) / 2.0,
	)
	tracer.transparency = 0.0
	tracer.show()
	_tracer_left[_next_tracer] = TRACER_S * (2.5 if is_heavy else 1.0)
	_next_tracer = (_next_tracer + 1) % TRACERS


func _on_muzzle_flashed(at: Vector3, direction: Vector3) -> void:
	var flash: MuzzleFlash = _flashes[_next_flash]
	_next_flash = (_next_flash + 1) % FLASHES
	var up: Vector3 = Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	flash.global_transform = Transform3D(Basis.looking_at(direction, up), at)
	flash.fire(1.0)


func _on_exploded(at: Vector3, radius: float) -> void:
	_explosions[_next_explosion].go(at, radius)
	_next_explosion = (_next_explosion + 1) % EXPLOSIONS
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player != null:
		var near: float = 1.0 - at.distance_to(player.global_position) / SHAKE_RANGE
		player.camera.shake(clampf(near, 0.0, 1.0))


func _on_surface_hit(at: Vector3, normal: Vector3) -> void:
	_burst(at, normal, SPARK_COLOR)


func _on_damaged(victim: Health, hit: Damage) -> void:
	if victim.body() is PlayerBody:
		return
	var is_person: bool = Tags.any_match(victim.tags, "npc")
	var out: Vector3 = -hit.impulse.normalized() + Vector3.UP * 0.3
	_burst(hit.position, out, BLOOD_COLOR if is_person else SPARK_COLOR)


func _on_killed(victim: Health, hit: Damage) -> void:
	var body: Node3D = victim.body()
	if body is PlayerBody:
		return
	var is_person: bool = Tags.any_match(victim.tags, "npc")
	if body is Npc:
		_take_apart(body as Npc, hit)
	_break_up(body.global_position, hit, is_person)
	if not hit.is_by_player():
		return
	if victim.souls > 0:
		_stream_souls(hit.position, clampi(victim.souls / 8, 4, 14))
	if is_person and Settings.flag("hit_stop"):
		_freeze_left = FREEZE_S
		Clock.set_scale(FREEZE, FREEZE_SCALE)

# --- What the effects do ---


func _burst(at: Vector3, direction: Vector3, color: Color) -> void:
	var spark: CPUParticles3D = _sparks[_next_spark]
	_next_spark = (_next_spark + 1) % SPARKS
	spark.global_position = at
	spark.direction = direction
	# Right in front of the camera, full-size drops would hide the fight.
	var camera: Camera3D = get_viewport().get_camera_3d()
	var distance: float = 10.0 if camera == null else camera.global_position.distance_to(at)
	var size: float = clampf(distance / 5.0, 0.12, 1.0)
	spark.scale_amount_min = size * 0.6
	spark.scale_amount_max = size
	spark.color = color
	spark.restart()


## The head, arms and legs fly off in their own directions.
func _take_apart(person: Npc, hit: Damage) -> void:
	var push: Vector3 = (hit.impulse / 80.0).limit_length(16.0)
	for part: MeshInstance3D in person.visual.parts():
		var bounds: AABB = part.get_aabb()
		var center: Vector3 = part.global_transform * bounds.get_center()
		var turned: Basis = part.global_basis.orthonormalized()
		var out: Vector3 = person.chest().direction_to(center) + Vector3.UP * 0.4
		var speed: Vector3 = push * _random.randf_range(0.5, 1.1)
		speed += out * _random.randf_range(2.5, 6.0)
		var gib: RigidBody3D = _throw_gib(Transform3D(turned, center), speed)
		var drawn: MeshInstance3D = gib.get_child(1)
		drawn.mesh = part.mesh
		drawn.material_override = null
		drawn.scale = Vector3.ONE
		drawn.position = -bounds.get_center()


## Cartoon chunks. People are red ones, props gray.
func _break_up(at: Vector3, hit: Damage, is_person: bool) -> void:
	var push: Vector3 = (hit.impulse / 80.0).limit_length(18.0)
	for i: int in GIBS_PER_BODY:
		var out: Vector3 = Vector3(
			_random.randf_range(-1.0, 1.0),
			_random.randf_range(-0.8, 1.0),
			_random.randf_range(-1.0, 1.0),
		)
		var from: Vector3 = at + out * Vector3(0.3, 0.7, 0.3)
		var speed: Vector3 = push + out * 5.0 + Vector3.UP * 3.0
		var gib: RigidBody3D = _throw_gib(Transform3D(Basis.IDENTITY, from), speed)
		var drawn: MeshInstance3D = gib.get_child(1)
		drawn.mesh = _chunk
		drawn.position = Vector3.ZERO
		drawn.scale = Vector3.ONE * _random.randf_range(0.4, 1.0)
		drawn.material_override = _chunk_colors[i % GIB_COLORS.size()] if is_person else _scrap


func _throw_gib(from: Transform3D, speed: Vector3) -> RigidBody3D:
	var gib: RigidBody3D = _gibs[_next_gib]
	_gib_left[_next_gib] = GIB_S * _random.randf_range(0.7, 1.0)
	_next_gib = (_next_gib + 1) % GIBS
	gib.freeze = false
	gib.global_transform = from
	gib.linear_velocity = speed
	gib.angular_velocity = Vector3(
		_random.randf_range(-14.0, 14.0),
		_random.randf_range(-14.0, 14.0),
		_random.randf_range(-14.0, 14.0),
	)
	gib.reset_physics_interpolation()
	gib.show()
	return gib


func _stream_souls(at: Vector3, count: int) -> void:
	for i: int in count:
		_orb_from[_next_orb] = at
		_orb_bend[_next_orb] = at + Vector3(
			_random.randf_range(-1.0, 1.0),
			_random.randf_range(0.2, 1.4),
			_random.randf_range(-1.0, 1.0),
		) * ORB_SPREAD
		# They leave one after another.
		_orb_time[_next_orb] = -0.02 * i
		_next_orb = (_next_orb + 1) % ORBS


func _fly_orbs(delta: float) -> void:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	for i: int in ORBS:
		if _orb_time[i] >= ORB_S:
			continue
		_orb_time[i] += delta
		_orbs[i].visible = _orb_time[i] > 0.0 and _orb_time[i] < ORB_S and player != null
		if not _orbs[i].visible:
			continue
		var way: float = _orb_time[i] / ORB_S
		way *= way
		var to: Vector3 = player.get_global_transform_interpolated().origin + Vector3.UP
		var first: Vector3 = _orb_from[i].lerp(_orb_bend[i], way)
		_orbs[i].global_position = first.lerp(_orb_bend[i].lerp(to, way), way)

# --- Pools ---


func _build_tracers() -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.material = glow(TRACER_COLOR)
	for i: int in TRACERS:
		_tracers.append(_visual(mesh))
		_tracer_left.append(0.0)


func _build_sparks() -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE * 0.08
	var material: StandardMaterial3D = glow(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	mesh.material = material
	for i: int in SPARKS:
		var spark: CPUParticles3D = CPUParticles3D.new()
		spark.emitting = false
		spark.one_shot = true
		spark.explosiveness = 1.0
		spark.amount = 14
		spark.lifetime = 0.35
		spark.spread = 40.0
		spark.gravity = Vector3.DOWN * 14.0
		spark.initial_velocity_min = 3.0
		spark.initial_velocity_max = 11.0
		spark.scale_amount_curve = shrinking()
		spark.mesh = mesh
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(spark)
		_sparks.append(spark)


func _build_gibs() -> void:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3.ONE * GIB_SIZE
	_chunk.size = shape.size
	_scrap.albedo_color = Color(0.45, 0.45, 0.5)
	for color: Color in GIB_COLORS:
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color
		_chunk_colors.append(material)
	for i: int in GIBS:
		var gib: RigidBody3D = RigidBody3D.new()
		# On no layer, so shots, the hook and the player ignore them.
		gib.collision_layer = 0
		gib.mass = 3.0
		gib.gravity_scale = 2.0
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		gib.add_child(collision)
		var visual: MeshInstance3D = MeshInstance3D.new()
		visual.mesh = _chunk
		gib.add_child(visual)
		add_child(gib)
		_park(gib)
		_gibs.append(gib)
		_gib_left.append(0.0)


func _build_orbs() -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = glow(SOUL_COLOR)
	for i: int in ORBS:
		_orbs.append(_visual(mesh))
		_orb_from.append(Vector3.ZERO)
		_orb_bend.append(Vector3.ZERO)
		_orb_time.append(ORB_S)


func _visual(mesh: Mesh) -> MeshInstance3D:
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visual.hide()
	add_child(visual)
	return visual


static func _park(gib: RigidBody3D) -> void:
	gib.freeze = true
	gib.hide()


static func glow(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## The size of a particle over its life.
static func shrinking() -> Curve:
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	return curve
