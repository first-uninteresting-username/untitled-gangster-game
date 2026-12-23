class_name Playground
extends Node3D
## The gray-box playground, built from code: one zone per move, around a central plaza, with
## safehouses and room for a fight.
##
## Meters; the ground is at y = 0 and the player starts in the plaza facing -Z, toward the towers.

const GROUND_SIZE: float = 640.0

const GROUND: Color = Color(0.2, 0.22, 0.26)
const TOWER: Color = Color(0.33, 0.38, 0.48)
const SLIDE: Color = Color(0.2, 0.42, 0.44)
const WALL: Color = Color(0.5, 0.36, 0.28)
const LEDGE: Color = Color(0.45, 0.43, 0.3)
const HILL: Color = Color(0.26, 0.38, 0.28)

## Heights of the tower grid, by row from the plaza. Uneven, so every roof leads to another.
const TOWERS: Array[Array] = [
	[18.0, 34.0, 26.0, 42.0],
	[38.0, 24.0, 55.0, 30.0],
	[28.0, 60.0, 36.0, 70.0],
	[52.0, 40.0, 85.0, 46.0],
]
const TOWER_WIDTH: float = 20.0
const STREET_WIDTH: float = 20.0

## Where patrols stand: around the plaza and between the towers, away from the first steps.
const PATROL_POSTS: Array[Vector3] = [
	Vector3(0.0, 0.0, -34.0),
	Vector3(-24.0, 0.0, -30.0),
	Vector3(20.0, 0.0, -70.0),
	Vector3(-90.0, 0.0, -40.0),
]

const SAFEHOUSES: Dictionary[String, Vector3] = {
	"plaza": Vector3(0.0, 0.0, 5.0),
	"arena": Vector3(-105.0, 0.0, -20.0),
	"hill": Vector3(70.0, 24.0, 8.0),
}

## Low walls: cover from bullets, and something to vault. True ones run along Z.
const COVER: Dictionary[Vector3, bool] = {
	Vector3(-14.0, 0.0, -18.0): false,
	Vector3(14.0, 0.0, -20.0): false,
	Vector3(-7.0, 0.0, -36.0): false,
	Vector3(9.0, 0.0, -44.0): true,
	Vector3(-26.0, 0.0, -40.0): true,
	Vector3(20.0, 0.0, -34.0): true,
	Vector3(-16.0, 0.0, 12.0): true,
	Vector3(14.0, 0.0, 8.0): true,
	Vector3(0.0, 0.0, -62.0): false,
	Vector3(-20.0, 0.0, -70.0): false,
	Vector3(20.0, 0.0, -78.0): false,
}
const COMBAT_SIGN: String = (
	"{fire}: shoot   {aim}: take aim\n{alt_fire}: trick shot   {melee}: punch or deflect"
)
const COVER_SIZE: Vector3 = Vector3(5.0, 1.0, 0.9)

## Red barrels next to where cops like to hide.
const BARRELS: Array[Vector3] = [
	Vector3(-10.0, 0.45, -20.0),
	Vector3(17.5, 0.45, -22.0),
	Vector3(-3.0, 0.45, -38.0),
	Vector3(-2.2, 0.45, -38.3),
	Vector3(12.0, 0.45, -46.0),
	Vector3(-23.0, 0.45, -42.0),
	Vector3(17.0, 0.45, -32.0),
	Vector3(4.0, 0.45, -64.0),
]

## Cops walk in this part of the playground.
const WALKABLE: AABB = AABB(Vector3(-200.0, -2.0, -230.0), Vector3(400.0, 30.0, 430.0))
const NAVIGATION_CELL: float = 0.5

# The playground never changes, so rebuilding it reuses the baked paths.
static var _navigation: NavigationMesh = null

var _materials: Dictionary[Color, ShaderMaterial] = { }


func _ready() -> void:
	_box(Vector3(0.0, -0.5, 0.0), Vector3(GROUND_SIZE, 1.0, GROUND_SIZE), GROUND)
	_build_towers(Vector3(0.0, 0.0, -50.0))
	_build_hill(Vector3(70.0, 0.0, 20.0))
	_build_slide_lane(Vector3(-60.0, 0.0, 40.0))
	_build_wall_jumps(Vector3(-40.0, 0.0, 0.0))
	_build_ledges(Vector3(30.0, 0.0, 0.0))
	_build_gaps(Vector3(0.0, 0.0, 60.0))
	_build_arena(Vector3(-130.0, 0.0, -60.0))
	_build_cover()
	# Before anything that moves is added.
	_build_navigation()
	_build_crafts()
	for at: Vector3 in BARRELS:
		_prop("base:barrel", at)
	add_child(TimedCourse.new())
	_add_signs()
	for id: String in SAFEHOUSES:
		add_child(Safehouse.create(id, SAFEHOUSES[id]))


## Street corners where more cops can arrive: every crossing of the tower grid, and the outskirts.
static func spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var pitch: float = TOWER_WIDTH + STREET_WIDTH
	for row: int in TOWERS.size() + 1:
		for column: int in TOWERS[0].size() + 1:
			points.append(Vector3((column - 2.0) * pitch, 0.0, -30.0 - row * pitch))
	points.append_array(
		[
			Vector3(-90.0, 0.0, 30.0),
			Vector3(-20.0, 0.0, 100.0),
			Vector3(25.0, 0.0, 45.0),
			Vector3(110.0, 0.0, -10.0),
			Vector3(-160.0, 0.0, -30.0),
			Vector3(-110.0, 0.0, -100.0),
		],
	)
	return points


## Where a crouching cop hides: at both sides of every low wall.
static func cover_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for at: Vector3 in COVER:
		for side: float in [-1.0, 1.0]:
			for along: float in [-1.5, 1.5]:
				var offset: Vector3 = Vector3(along, 0.0, side * 1.15)
				points.append(at + (offset.rotated(Vector3.UP, PI / 2.0) if COVER[at] else offset))
	return points


func _build_cover() -> void:
	for at: Vector3 in COVER:
		var size: Vector3 = COVER_SIZE
		if COVER[at]:
			size = Vector3(size.z, size.y, size.x)
		_box(at + Vector3.UP * size.y / 2.0, size, LEDGE)


func _build_navigation() -> void:
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, NAVIGATION_CELL)
	var region: NavigationRegion3D = NavigationRegion3D.new()
	add_child(region)
	if _navigation != null:
		region.navigation_mesh = _navigation
		return
	var mesh: NavigationMesh = NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.cell_size = NAVIGATION_CELL
	mesh.agent_radius = NAVIGATION_CELL
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 40.0
	mesh.filter_baking_aabb = WALKABLE
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data_async(
		mesh,
		source,
		_finish_navigation.bind(mesh, region.get_instance_id()),
	)


## Takes the region by ID, because the playground may be gone when the bake is done.
static func _finish_navigation(mesh: NavigationMesh, region_id: int) -> void:
	_navigation = mesh
	if is_instance_id_valid(region_id):
		(instance_from_id(region_id) as NavigationRegion3D).navigation_mesh = mesh


func _build_towers(front: Vector3) -> void:
	var pitch: float = TOWER_WIDTH + STREET_WIDTH
	for row: int in TOWERS.size():
		var heights: Array = TOWERS[row]
		for column: int in heights.size():
			var height: float = heights[column]
			var at: Vector3 = front + Vector3((column - 1.5) * pitch, height / 2.0, -row * pitch)
			_box(at, Vector3(TOWER_WIDTH, height, TOWER_WIDTH), TOWER)
			# A rim to mantle, and something to aim at on the roof.
			var roof: Vector3 = at + Vector3.UP * height / 2.0
			_box(roof + Vector3(0.0, 1.5, 0.0), Vector3(6.0, 3.0, 6.0), LEDGE)


## A 24 m hill with a 20 degree run down, for slides past the flat-ground ceiling.
func _build_hill(top: Vector3) -> void:
	var height: float = 24.0
	var angle: float = deg_to_rad(20.0)
	var run: float = height / tan(angle)
	_box(top + Vector3(0.0, height / 2.0, -10.0), Vector3(30.0, height, 20.0), HILL)
	_ramp(top, run, height, 30.0, SLIDE)
	# The kicker at the end of the run-out.
	_ramp(top + Vector3(0.0, 0.0, run + 52.0), -14.0, 5.0, 12.0, SLIDE)
	# The way up on foot: broad steps on the side.
	var steps: int = 20
	for i: int in steps:
		var step: float = height / steps * (i + 1)
		var at: Vector3 = top + Vector3(-15.0 - (steps - i) * 1.6 + 0.8, step / 2.0, -10.0)
		_box(at, Vector3(1.6, step, 8.0), LEDGE)


## A long flat lane with markers every 20 m, and a tunnel that only fits a slide.
func _build_slide_lane(start: Vector3) -> void:
	for i: int in 9:
		var at: Vector3 = start + Vector3(0.0, 0.0, i * 20.0)
		for side: float in [-6.0, 6.0]:
			_box(at + Vector3(side, 1.0, 0.0), Vector3(0.5, 2.0, 0.5), SLIDE)
	var tunnel: Vector3 = start + Vector3(0.0, 0.0, 70.0)
	_box(tunnel + Vector3(0.0, 2.2, 0.0), Vector3(11.5, 2.0, 8.0), WALL)


func _build_wall_jumps(at: Vector3) -> void:
	for side: float in [-3.0, 3.0]:
		_box(at + Vector3(side, 7.0, 0.0), Vector3(1.0, 14.0, 14.0), WALL)
	_box(at + Vector3(0.0, 5.0, -11.0), Vector3(16.0, 10.0, 8.0), WALL)
	# A long wall to run along and kick off.
	_box(at + Vector3(-14.0, 4.0, -10.0), Vector3(1.0, 8.0, 50.0), WALL)


func _build_ledges(at: Vector3) -> void:
	var heights: Array[float] = [0.3, 0.6, 0.9, 1.2, 1.4, 2.0, 3.0]
	for i: int in heights.size():
		var height: float = heights[i]
		_box(at + Vector3(0.0, height / 2.0, i * 6.0 - 18.0), Vector3(6.0, height, 4.0), LEDGE)


func _build_gaps(start: Vector3) -> void:
	var edge: float = start.z
	var gaps: Array[float] = [0.0, 6.0, 9.0, 14.0, 20.0, 28.0]
	# Steps up to the first platform.
	for i: int in 5:
		var height: float = i + 1.0
		_box(Vector3(start.x, height / 2.0, edge - 9.0 + i * 2.0), Vector3(8.0, height, 2.0), LEDGE)
	for gap: float in gaps:
		edge += gap
		_box(Vector3(start.x, 3.0, edge + 7.0), Vector3(8.0, 6.0, 12.0), LEDGE)
		edge += 13.0


func _build_arena(at: Vector3) -> void:
	_box(at + Vector3(-22.0, 6.0, 0.0), Vector3(8.0, 12.0, 30.0), TOWER)
	_box(at + Vector3(0.0, 1.0, -24.0), Vector3(30.0, 2.0, 6.0), LEDGE)
	for i: int in 12:
		_prop("base:dummy", at + Vector3((i % 4) * 5.0 - 8.0, 0.9, (i / 4) * 5.0 - 6.0))
	for i: int in 6:
		_prop("base:barrel", at + Vector3(12.0, 0.45, i * 1.5 - 4.0))
		_prop("base:crate", at + Vector3(15.0, 0.5 + (i % 3), (i / 3) * 1.5))
	_prop("base:heavy_crate", at + Vector3(4.0, 1.2, 14.0))
	# People on roofs, to yank down.
	_prop("base:dummy", Vector3(-54.0, TOWERS[0][0] + 0.9, -42.0))
	_prop("base:dummy", Vector3(-14.0, TOWERS[0][1] + 0.9, -42.0))


func _build_crafts() -> void:
	add_child(TestCraft.create(Vector3(0.0, 1.0, 15.0), 22.0, 9.0))
	add_child(TestCraft.create(Vector3(-10.0, 48.0, -100.0), 75.0, 20.0))


func _add_signs() -> void:
	var signs: Dictionary[Vector3, String] = {
		Vector3(0.0, 7.0, -22.0): "Hold {hook}: hook a tower and swing\nRelease or {jump}: fly on",
		Vector3(70.0, 28.0, 20.0): "Hold {crouch} downhill",
		Vector3(-60.0, 5.0, 36.0): "Slide-hop: hold {crouch}, {jump} on landing\n{dash}: dash",
		Vector3(-60.0, 5.5, 110.0): "Hold {crouch} to fit under",
		Vector3(12.0, 4.0, -12.0): "Timed course: go through the bright rings",
		Vector3(-40.0, 16.0, 7.0): "{jump} off the walls",
		Vector3(30.0, 6.0, -20.0): "Low ledges climb themselves",
		Vector3(0.0, 9.0, 50.0): "Gaps: jump, dash jump, slide jump, hook",
		Vector3(-130.0, 7.0, -40.0): "{hook}: yank a dummy\n{crouch} in the air: slam",
		Vector3(-14.0, 6.0, -16.0): COMBAT_SIGN,
		Vector3(0.0, 5.0, 15.0): "{hook} onto a craft, then {interact}\n{slow_motion}: slow motion",
	}
	for at: Vector3 in signs:
		add_child(MoveSign.create(signs[at], at))


func _prop(id: String, at: Vector3) -> void:
	var prop: Prop = Prop.create(Content.get_entry(id))
	prop.position = at
	add_child(prop)


## A slope that starts at [param top_edge] and falls toward +Z over [param run] meters. A negative
## run falls toward -Z. The surface is exact; the solid lies below it.
func _ramp(top_edge: Vector3, run: float, height: float, width: float, color: Color) -> void:
	var points: PackedVector3Array = []
	for x: float in [-width / 2.0, width / 2.0]:
		points.append(top_edge + Vector3(x, height, 0.0))
		points.append(top_edge + Vector3(x, 0.0, 0.0))
		points.append(top_edge + Vector3(x, 0.0, run))
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = points
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var faces: Array[int] = [0, 1, 2, 3, 5, 4, 0, 2, 5, 0, 5, 3, 0, 3, 4, 0, 4, 1, 1, 4, 5, 1, 5, 2]
	for i: int in range(0, faces.size(), 3):
		var corners: Array[int] = [faces[i], faces[i + 1], faces[i + 2]]
		if run > 0.0:
			corners.reverse()
		for corner: int in corners:
			surface.add_vertex(points[corner])
	surface.generate_normals()
	_solid(shape, surface.commit(), Vector3.ZERO, color)


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	_solid(shape, mesh, center, color)


func _solid(shape: Shape3D, mesh: Mesh, at: Vector3, color: Color) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _material(color)
	body.add_child(visual)
	add_child(body)


func _material(color: Color) -> ShaderMaterial:
	if not _materials.has(color):
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = load("res://assets/placeholder/grid.gdshader")
		material.set_shader_parameter("base_color", color)
		material.set_shader_parameter("line_color", color.lerp(Color.WHITE, 0.55))
		_materials[color] = material
	return _materials[color]
