class_name Law
extends Node3D
## Sends cops: a few on patrol, and a growing squad once the player hurts someone. It limits how
## many fire precisely at once, and calms down when the crimes stop. M3 replaces the alert.

const GROUP: StringName = &"law"
const COP_TAG: String = "npc.law.police"
const GUNNER_TAG: String = "npc.law.police.gunner"
const FAR_DISTANCE: float = 45.0

## Outside this angle from the view's center, the player cannot see a cop appear.
const VIEW_ANGLE: float = deg_to_rad(70.0)

## Where patrols stand.
var posts: Array[Vector3] = []

## Street points where more cops can arrive.
var spawns: Array[Vector3] = []

## Places next to low walls where a crouching cop is hidden from the other side.
var cover: Array[Vector3] = []

var is_alert: bool = false

## Where a cop last saw the player. All of them know it.
var last_seen: Vector3 = Vector3.ZERO

## Cops killed by the player since the alert began.
var kills: int = 0

var _numbers: TuningGroup = TuningGroup.new("base:law")
var _calm_left: float = 0.0
var _spawn_left: float = 0.0
var _precise: Array[Cop] = []
var _melee: Array[Cop] = []
var _bark_left: float = 0.0
var _seen_velocity: Vector3 = Vector3.ZERO
var _sighting_age: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(
	patrol_posts: Array[Vector3],
	spawn_points: Array[Vector3],
	cover_points: Array[Vector3] = [],
) -> Law:
	var law: Law = Law.new()
	law.posts = patrol_posts
	law.spawns = spawn_points
	law.cover = cover_points
	return law


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	Events.damaged.connect(_on_damaged)
	Events.killed.connect(_on_killed)
	_station_patrols()


func _physics_process(delta: float) -> void:
	_update_alert(delta)
	_bark_left -= delta
	_sighting_age += delta
	_spawn_left -= delta
	if _spawn_left > 0.0:
		return
	_spawn_left = _numbers.number("reinforce_s")
	var count: int = cops().size()
	if count < wanted_cops():
		_reinforce()
	elif count > wanted_cops():
		_send_one_home()


func cops() -> Array[Cop]:
	var found: Array[Cop] = []
	for child: Node in get_children():
		if child is Cop and not (child as Cop).health.is_dead():
			found.append(child)
	return found


## How many cops there should be now. Killing them brings more.
func wanted_cops() -> int:
	if Cheats.forced_heat == 0:
		return 0
	if not is_alert:
		return int(_numbers.number("patrol"))
	var extra: int = int(kills / maxf(_numbers.number("kills_per_extra"), 1.0))
	return mini(int(_numbers.number("squad_min")) + extra, int(_numbers.number("squad_max")))


func raise_alert(at: Vector3) -> void:
	_calm_left = _numbers.number("calm_s")
	if is_alert or Cheats.forced_heat == 0:
		return
	is_alert = true
	kills = 0
	report_sighting(at, Vector3.ZERO)
	_spawn_left = _numbers.number("reinforce_s")


func report_sighting(at: Vector3, velocity: Vector3) -> void:
	last_seen = at
	_seen_velocity = velocity
	_sighting_age = 0.0


func time_since_sighting() -> float:
	return _sighting_age


## Where the player should be by now.
func expected_position() -> Vector3:
	var guess: Vector3 = _seen_velocity * minf(_sighting_age, 2.0) * 0.6
	return last_seen + Vector3(guess.x, 0.0, guess.z)


## One shout at a time is funny. Ten are noise.
func may_bark() -> bool:
	if _bark_left > 0.0:
		return false
	_bark_left = _numbers.number("bark_gap_s")
	return true


## Only a few swing at the player at the same time. The others wait around.
func take_melee_slot(cop: Cop) -> bool:
	if cop in _melee:
		return true
	if _melee.size() >= int(_numbers.number("melee_attackers")):
		return false
	_melee.append(cop)
	return true


func free_melee_slot(cop: Cop) -> void:
	_melee.erase(cop)


## Only a few cops may aim true at the same time. The others miss visibly.
func take_precise_slot(cop: Cop) -> bool:
	if cop in _precise:
		return true
	if _precise.size() >= int(_numbers.number("precise_shooters")):
		return false
	_precise.append(cop)
	return true


func free_precise_slot(cop: Cop) -> void:
	_precise.erase(cop)


## Forgets everything and puts fresh patrols out.
func reset() -> void:
	is_alert = false
	kills = 0
	_precise.clear()
	_melee.clear()
	for cop: Cop in cops():
		cop.queue_free()
		remove_child(cop)
	var shots: Projectiles = Projectiles.of(get_tree())
	if shots != null:
		shots.clear()
	_station_patrols()


func _update_alert(delta: float) -> void:
	if Cheats.forced_heat == 0:
		is_alert = false
	elif Cheats.forced_heat > 0 and _player() != null:
		raise_alert(_player().global_position)
	if is_alert:
		_calm_left -= delta
		if _calm_left <= 0.0:
			is_alert = false


func _station_patrols() -> void:
	if posts.is_empty():
		return
	for i: int in wanted_cops():
		_add_cop(posts[i % posts.size()])


func _reinforce() -> void:
	var player: PlayerBody = _player()
	if player == null:
		return
	var open: Array[Vector3] = []
	for point: Vector3 in spawns:
		var distance: float = point.distance_to(player.global_position)
		if distance < _numbers.number("spawn_min") or distance > _numbers.number("spawn_max"):
			continue
		if not is_visible_to(player, point):
			open.append(point)
	# Together, but from different corners.
	var missing: int = wanted_cops() - cops().size()
	for i: int in mini(missing, int(_numbers.number("reinforce_group"))):
		if open.is_empty():
			return
		_add_cop(open.pop_at(_random.randi() % open.size()))


## Removes one cop too many, where nobody sees it.
func _send_one_home() -> void:
	var player: PlayerBody = _player()
	for cop: Cop in cops():
		var at: Vector3 = cop.global_position
		if (
			player == null
			or (
				at.distance_to(player.global_position) > FAR_DISTANCE
				and not is_visible_to(player, at)
			)
		):
			cop.queue_free()
			return


func is_visible_to(player: PlayerBody, at: Vector3) -> bool:
	var from: Vector3 = player.view_origin()
	var to: Vector3 = at + Vector3.UP * 1.0
	if (to - from).angle_to(-player.view_basis().z) > VIEW_ANGLE:
		return false
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = player.ignored_bodies()
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _add_cop(at: Vector3) -> void:
	var is_rusher: bool = _random.randf() < _numbers.number("rusher_share")
	var kinds: Array[Dictionary] = Content.query(CopFactory.RUSHER_TAG if is_rusher else GUNNER_TAG)
	if kinds.is_empty():
		return
	var cop: Cop = CopFactory.create(kinds[_random.randi() % kinds.size()])
	# Reinforcements that outlive the alert take over a patrol post.
	cop.post = posts[_random.randi() % posts.size()] if not posts.is_empty() else at
	cop.position = at + Vector3.UP * (cop.size.y / 2.0 + 0.05)
	add_child(cop)


func _player() -> PlayerBody:
	return get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody


func _on_damaged(victim: Health, hit: Damage) -> void:
	if hit.is_by_player() and Tags.any_match(victim.tags, "npc"):
		raise_alert(hit.source.global_position)


func _on_killed(victim: Health, hit: Damage) -> void:
	if hit.is_by_player() and Tags.any_match(victim.tags, "npc.law"):
		kills += 1
