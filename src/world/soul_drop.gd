class_name SoulDrop
extends Node3D
## The souls the player left at the last death. Touching them takes them back.

const REACH: float = 2.0
const COLOR: Color = Color(0.45, 1.0, 0.85)
const BEAM_HEIGHT: float = 60.0
const FLOAT_HEIGHT: float = 1.0

var _core: MeshInstance3D
var _time: float = 0.0
var _is_taken: bool = false


func _ready() -> void:
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	sphere.radial_segments = 8
	sphere.rings = 4
	_core = _add(sphere, 1.0)
	_core.position.y = FLOAT_HEIGHT
	var beam: CylinderMesh = CylinderMesh.new()
	beam.top_radius = 0.15
	beam.bottom_radius = 0.3
	beam.height = BEAM_HEIGHT
	beam.radial_segments = 8
	_add(beam, 0.3).position.y = BEAM_HEIGHT / 2.0


func _process(delta: float) -> void:
	_time += delta
	_core.scale = Vector3.ONE * (1.0 + 0.15 * sin(_time * 4.0))


func _physics_process(_delta: float) -> void:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player == null or _is_taken or player.combat.health.is_dead():
		return
	if player.chest().distance_to(global_position + Vector3.UP * FLOAT_HEIGHT) < REACH:
		_is_taken = true
		Events.souls_recovered.emit()


func _add(mesh: Mesh, alpha: float) -> MeshInstance3D:
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(COLOR, alpha)
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visual.material_override = material
	add_child(visual)
	return visual
