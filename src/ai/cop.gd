class_name Cop
extends Npc
## A beat cop: patrols until the law is alerted, then keeps its distance, takes aim with a visible
## cue and fires short bursts. Speed, cover and melee all beat it.

enum Mode {
	PATROL,
	HUNT,
	AIM,
	BURST,
}

const LOOK_INTERVAL_S: float = 0.12
const PATROL_RADIUS: float = 8.0
const STRAFE_S: float = 1.4
const STRAFE_DISTANCE: float = 5.0

## Hearing: a hunting cop this close knows where the player is.
const NEAR_DISTANCE: float = 5.0

## How long a player can be out of sight before the aim breaks off.
const LOSE_AIM_S: float = 0.35
const CUE_COLOR: Color = Color(1.0, 0.25, 0.15)

## Where it stands when nothing happens.
var post: Vector3 = Vector3.INF

var mode: Mode = Mode.PATROL
var can_see: bool = false

var _law: Law = null
var _look_left: float = 0.0
var _unseen_time: float = 0.0
var _cooldown: float = 0.0
var _wait: float = 0.0
var _strafe_left: float = 0.0
var _aim_left: float = 0.0
var _shots_left: int = 0
var _shot_wait: float = 0.0
var _is_precise: bool = false

# How well this burst leads a moving target. 1 is perfect.
var _lead: float = 1.0
var _cue: MeshInstance3D
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(entry: Dictionary) -> Cop:
	var cop: Cop = Cop.new()
	cop.setup(entry)
	return cop


func _ready() -> void:
	_law = get_tree().get_first_node_in_group(Law.GROUP) as Law
	_look_left = _random.randf() * LOOK_INTERVAL_S
	_cooldown = _random.randf_range(0.3, 1.0)
	if not post.is_finite():
		post = global_position
	_cue = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	sphere.radial_segments = 8
	sphere.rings = 4
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = CUE_COLOR
	sphere.material = material
	_cue.mesh = sphere
	_cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cue.hide()
	(_visual.get_node("Muzzle") as Node3D).add_child(_cue)


func _exit_tree() -> void:
	_release_aim()


func _think(delta: float) -> void:
	var player: PlayerBody = _player()
	if _law == null or player == null or not _law.is_alert or player.combat.health.is_dead():
		if mode != Mode.PATROL:
			_release_aim()
			mode = Mode.PATROL
			_wait = 0.0
		can_see = false
		_patrol(delta)
		return
	if mode == Mode.PATROL:
		mode = Mode.HUNT
	_look(player, delta)
	match mode:
		Mode.HUNT:
			_hunt(player, delta)
		Mode.AIM:
			_take_aim(player, delta)
		Mode.BURST:
			_burst(player, delta)


func _on_launched() -> void:
	_release_aim()
	if mode != Mode.PATROL:
		mode = Mode.HUNT
	_cooldown = maxf(_cooldown, 0.5)


func _player() -> PlayerBody:
	return get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody


func _eye() -> Vector3:
	return global_position + Vector3.UP * (size.y / 2.0 - 0.2)

# --- Behavior ---


func _patrol(delta: float) -> void:
	if not has_arrived():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _random.randf_range(1.0, 4.0)
	var angle: float = _random.randf() * TAU
	var distance: float = _random.randf() * PATROL_RADIUS
	var target: Vector3 = post + Vector3(cos(angle), 0.0, sin(angle)) * distance
	walk_to(target, stats.number("patrol_speed"))
	turn_to(target)


func _look(player: PlayerBody, delta: float) -> void:
	_look_left -= delta
	_unseen_time = 0.0 if can_see else _unseen_time + delta
	if _look_left > 0.0:
		return
	_look_left = LOOK_INTERVAL_S
	var to: Vector3 = player.chest()
	var distance: float = _eye().distance_to(to)
	can_see = distance < stats.number("sight_range") and _has_line(player, to)
	if can_see or distance < NEAR_DISTANCE:
		_law.report_sighting(player.global_position)


## Another cop in the way counts as blocked, so they spread out instead of shooting each other.
func _has_line(player: PlayerBody, to: Vector3) -> bool:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(_eye(), to)
	query.exclude = [get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["collider"] == player or hit["collider"] == player.vehicle


func _hunt(player: PlayerBody, delta: float) -> void:
	_cooldown -= delta
	var speed: float = stats.number("move_speed")
	if not can_see:
		walk_to(_law.last_seen, speed)
		turn_to(_path[_path_index] if _path_index < _path.size() else _law.last_seen)
		return
	turn_to(player.global_position)
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var distance: float = to.length()
	if _cooldown <= 0.0 and distance < stats.number("fire_range"):
		_start_aim()
		return
	_strafe_left -= delta
	if _strafe_left > 0.0 and not has_arrived():
		return
	_strafe_left = STRAFE_S * _random.randf_range(0.6, 1.4)
	var toward: Vector3 = to / maxf(distance, 0.01)
	var side: Vector3 = toward.cross(Vector3.UP) * (1.0 if _random.randf() < 0.5 else -1.0)
	var step: Vector3 = side * STRAFE_DISTANCE
	if distance > stats.number("keep_max"):
		step += toward * (distance - stats.number("keep_max") + 2.0)
	elif distance < stats.number("keep_min"):
		step -= toward * STRAFE_DISTANCE
	walk_to(global_position + step, speed)


func _start_aim() -> void:
	stop()
	mode = Mode.AIM
	_aim_left = stats.number("aim_s")
	_is_precise = _law.take_precise_slot(self)
	_cue.show()
	Events.sound_made.emit(&"cop_aim", muzzle())


func _take_aim(player: PlayerBody, delta: float) -> void:
	turn_to(player.global_position)
	if _unseen_time > LOSE_AIM_S:
		_end_attack()
		return
	_aim_left -= delta
	_cue.scale = Vector3.ONE * clampf(1.0 - _aim_left / stats.number("aim_s"), 0.1, 1.0)
	if _aim_left <= 0.0:
		mode = Mode.BURST
		_shots_left = int(stats.number("burst"))
		_shot_wait = 0.0
		_lead = _random.randf_range(stats.number("lead_min"), stats.number("lead_max"))


func _burst(player: PlayerBody, delta: float) -> void:
	turn_to(player.global_position)
	_shot_wait -= delta
	if _shot_wait > 0.0:
		return
	_shot_wait += stats.number("shot_interval_s")
	_fire_at(player)
	_shots_left -= 1
	if _shots_left <= 0:
		_end_attack()


func _end_attack() -> void:
	_release_aim()
	mode = Mode.HUNT
	_strafe_left = 0.0
	_cooldown = _random.randf_range(stats.number("cooldown_min_s"), stats.number("cooldown_max_s"))


func _release_aim() -> void:
	if _law != null:
		_law.free_precise_slot(self)
	if _cue != null:
		_cue.hide()


func _fire_at(player: PlayerBody) -> void:
	var shots: Projectiles = Projectiles.of(get_tree())
	if shots == null:
		return
	var from: Vector3 = muzzle()
	var speed: float = stats.number("shot_speed")
	var target: Vector3 = player.chest()
	var moving: Vector3 = player.velocity
	target += moving * (from.distance_to(target) / speed) * _lead
	var direction: Vector3 = from.direction_to(target)
	var side: Vector3 = direction.cross(Vector3.UP).normalized()
	if not _is_precise:
		# A visible miss, to either side.
		var miss: float = stats.number("miss_offset") * _random.randf_range(0.7, 1.4)
		target += side * miss * (1.0 if _random.randf() < 0.5 else -1.0)
		direction = from.direction_to(target)
	# Speed is armor.
	var spread: float = stats.number("spread_deg")
	spread += stats.number("speed_spread_deg") * moving.length()
	direction = direction.rotated(side, deg_to_rad(_random.randfn(0.0, spread / 2.0)))
	direction = direction.rotated(Vector3.UP, deg_to_rad(_random.randfn(0.0, spread / 2.0)))
	var tags: Array[String] = ["damage.ballistic"]
	shots.fire(from, direction * speed, stats.number("shot_damage"), self, tags)
	Events.sound_made.emit(&"cop_shot", from)
