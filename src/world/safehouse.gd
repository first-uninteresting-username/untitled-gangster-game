class_name Safehouse
extends Node3D
## A checkpoint. Walking into it saves the game, and death leads back to the last one visited.

const GROUP: StringName = &"safehouse"
const RADIUS: float = 3.0
const HEIGHT: float = 3.0
const ACTIVE_COLOR: Color = Color(0.4, 1.0, 0.6, 0.55)
const IDLE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.2)

## Saves refer to this.
var id: String = ""

var _is_inside: bool = false
var _material: StandardMaterial3D = StandardMaterial3D.new()


static func create(safehouse_id: String, at: Vector3) -> Safehouse:
	var safehouse: Safehouse = Safehouse.new()
	safehouse.id = safehouse_id
	safehouse.position = at
	return safehouse


## Returns the safehouse with that ID, or null.
static func find(tree: SceneTree, safehouse_id: String) -> Safehouse:
	for node: Node in tree.get_nodes_in_group(GROUP):
		if (node as Safehouse).id == safehouse_id and not node.is_queued_for_deletion():
			return node
	return null


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = RADIUS - 0.2
	torus.outer_radius = RADIUS
	ring.mesh = torus
	ring.material_override = _material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.05
	add_child(ring)
	var label: Label3D = Label3D.new()
	label.text = "Safehouse"
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.font_size = 64
	label.outline_size = 16
	label.pixel_size = 0.008
	label.position.y = HEIGHT
	add_child(label)


func _physics_process(_delta: float) -> void:
	_material.albedo_color = ACTIVE_COLOR if Save.checkpoint == id else IDLE_COLOR
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player == null:
		return
	var to: Vector3 = player.global_position - global_position
	var is_near: bool = Vector2(to.x, to.z).length() < RADIUS and absf(to.y) < HEIGHT
	var is_visit: bool = is_near and not player.combat.health.is_dead()
	if is_visit and not _is_inside:
		Events.safehouse_visited.emit(id)
	_is_inside = is_visit
