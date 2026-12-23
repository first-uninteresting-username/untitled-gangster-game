class_name GunCop
extends Cop
## Runs from cover to cover while firing wild shots, ducks, pops up, takes aim along a visible laser
## and fires a burst. It spreads out around the player with the others, and leaves cover that no
## longer protects it.

const CANDIDATES: int = 7
const CLAIM_RADIUS: float = 2.5
const DUCK_HEIGHT: float = 0.75
const STAND_HEIGHT: float = 1.5
const LOSE_AIM_S: float = 0.35
const REPOSITION_CHANCE: float = 0.55
const TRAVEL_S: float = 2.2
const TRAVEL_COST: float = 0.4
const COVER_REACH: float = 20.0
const LASER_COLOR: Color = Color(1.0, 0.12, 0.08)
const MOVE_BARKS: Array[String] = ["COVER ME!", "MOVING!", "GO GO GO!", "FLANK 'EM!"]
const FLANKED_BARKS: Array[String] = ["BEHIND ME!", "TOO CLOSE!", "BAD SPOT!"]

## Where it is going or hiding. Others keep away from it.
var spot: Vector3 = Vector3.INF

var _is_cover: bool = false
var _shots_left: int = 0
var _wild_wait: float = 0.6
var _is_precise: bool = false

# How well this burst leads a moving target. 1 is perfect.
var _lead: float = 1.0
var _laser: MeshInstance3D


func _ready() -> void:
	super()
	_laser = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = LASER_COLOR
	box.material = material
	_laser.mesh = box
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser.top_level = true
	_laser.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_laser.hide()
	add_child(_laser)


func is_precise() -> bool:
	return _is_precise and (mode == Mode.AIM or mode == Mode.ATTACK)


func _interrupt() -> void:
	super()
	spot = Vector3.INF
	_is_precise = false
	if _law != null:
		_law.free_precise_slot(self)
	if _laser != null:
		_laser.hide()


func _fight(player: PlayerBody, delta: float) -> void:
	match mode:
		Mode.COVER:
			_hide(player)
		Mode.AIM:
			_take_aim(player)
		Mode.ATTACK:
			_burst(player)
		_:
			_move(player)
			_fire_on_the_move(player, delta)


func _move(player: PlayerBody) -> void:
	if not can_see and _law.time_since_sighting() > 1.5:
		_search()
		return
	mode = Mode.MOVE
	if not spot.is_finite():
		_choose_spot(player)
		if _random.randf() < 0.3:
			_shout(MOVE_BARKS)
	var flat: Vector3 = spot - global_position
	flat.y = 0.0
	if flat.length() < 0.9 or has_arrived() and _timer < -0.5:
		stop()
		set_crouching(_is_cover)
		_enter(Mode.COVER, _stat_between("attack_wait_min_s", "attack_wait_max_s"))
		return
	walk_to(spot, stats.number("move_speed"))
	_face_path(player.global_position)
	if _timer < -TRAVEL_S and can_see:
		# It takes too long. Fight from here.
		spot = global_position
		_is_cover = false


## Wild shots that pin the player down. They always miss a player who does not run into them.
func _fire_on_the_move(player: PlayerBody, delta: float) -> void:
	var is_near: bool = chest().distance_to(player.chest()) < stats.number("fire_range")
	if mode != Mode.MOVE or not can_see or not is_near:
		visual.aim = 0.0 if mode == Mode.MOVE or mode == Mode.SEARCH else visual.aim
		return
	turn_to(player.global_position)
	visual.aim = 1.0
	_wild_wait -= delta
	if _wild_wait > 0.0:
		return
	_wild_wait = _stat_between("wild_min_s", "wild_max_s")
	_is_precise = false
	_lead = 1.0
	_fire_at(player)


func _hide(player: PlayerBody) -> void:
	turn_to(player.global_position)
	if _is_cover and can_see and _is_exposed(player):
		_shout(FLANKED_BARKS)
		_leave()
		return
	if _timer > 0.0:
		return
	set_crouching(false)
	if not _has_line(
		player,
		global_position + Vector3.UP * (STAND_HEIGHT - size.y / 2.0),
		player.chest(),
	):
		_leave()
		return
	if player.chest().distance_to(chest()) > stats.number("fire_range"):
		_leave()
		return
	_enter(Mode.AIM, stats.number("aim_s"))
	_is_precise = _law.take_precise_slot(self)
	Events.sound_made.emit(&"cop_aim", muzzle())


## Whether the player sees it although it ducks.
func _is_exposed(player: PlayerBody) -> bool:
	var low: Vector3 = global_position + Vector3.UP * (DUCK_HEIGHT - size.y / 2.0)
	return _has_line(player, low, player.eye())


func _leave() -> void:
	_interrupt()
	_enter(Mode.MOVE)


func _take_aim(player: PlayerBody) -> void:
	turn_to(player.global_position)
	visual.aim = 1.0
	var to: Vector3 = player.chest() - muzzle()
	visual.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	if _unseen_time > LOSE_AIM_S:
		_leave()
		return
	_draw_laser(player.chest())
	if _timer <= 0.0:
		_shots_left = int(stats.number("burst"))
		_lead = _stat_between("lead_min", "lead_max")
		_enter(Mode.ATTACK)


func _burst(player: PlayerBody) -> void:
	turn_to(player.global_position)
	_laser.hide()
	if _timer > 0.0:
		return
	if _shots_left <= 0:
		_law.free_precise_slot(self)
		_is_precise = false
		visual.aim = 0.0
		if _random.randf() < REPOSITION_CHANCE or not _is_cover:
			_leave()
		else:
			set_crouching(true)
			_enter(Mode.COVER, _stat_between("attack_wait_min_s", "attack_wait_max_s"))
		return
	_shots_left -= 1
	_fire_at(player)
	_timer = stats.number("shot_interval_s")


## Rates a few places around the player: real cover first, then distance and an open side.
func _choose_spot(player: PlayerBody) -> void:
	var ideal: float = _stat_between("keep_min", "keep_max")
	var bearing: float = _open_bearing(player)
	var places: Array[Vector3] = []
	for point: Vector3 in _law.cover:
		var distance: float = point.distance_to(player.global_position)
		if distance > 4.0 and distance < 45.0 and point.distance_to(global_position) < COVER_REACH:
			places.append(point)
	for i: int in CANDIDATES:
		var angle: float = bearing + _random.randf_range(-0.7, 0.7)
		var reach: float = ideal * _random.randf_range(0.8, 1.2)
		var place: Vector3 = player.global_position + Vector3(sin(angle), 0.0, cos(angle)) * reach
		# Streets are flat, wherever the player is.
		places.append(_on_street(place))
	var best: float = -INF
	for place: Vector3 in places:
		var hides: bool = not _has_line(player, place + Vector3.UP * DUCK_HEIGHT, player.eye())
		var sees: bool = _has_line(player, place + Vector3.UP * STAND_HEIGHT, player.chest())
		var score: float = 0.0
		if sees:
			score += 9.0 if hides else 4.0
		score -= TRAVEL_COST * place.distance_to(global_position)
		score -= 0.12 * absf(place.distance_to(player.global_position) - ideal)
		var turn: float = wrapf(_bearing_of(place, player) - bearing, -PI, PI)
		score -= 1.5 * absf(turn)
		score += _random.randf()
		for other: Cop in _law.cops():
			var gunner: GunCop = other as GunCop
			if gunner != null and gunner != self and gunner.spot.is_finite():
				score -= 8.0 * float(gunner.spot.distance_to(place) < CLAIM_RADIUS)
		if score > best:
			best = score
			spot = place
			_is_cover = hides and sees
	_enter(Mode.MOVE)


func _draw_laser(to: Vector3) -> void:
	var from: Vector3 = (visual.joint(&"ArmR").get_node("Muzzle") as Node3D).global_position
	var hit: Dictionary = _ray(from, to)
	var end: Vector3 = to if hit.is_empty() else hit["position"]
	var along: Vector3 = end - from
	if along.length() < 0.5:
		return
	var up: Vector3 = Vector3.UP if absf(along.normalized().y) < 0.99 else Vector3.RIGHT
	# It gets thicker until the shot.
	var width: float = lerpf(0.035, 0.008, clampf(_timer / stats.number("aim_s"), 0.0, 1.0))
	_laser.global_transform = Transform3D(
		Basis.looking_at(along, up) * Basis.from_scale(Vector3(width, width, along.length())),
		(from + end) / 2.0,
	)
	_laser.show()


func _fire_at(player: PlayerBody) -> void:
	var shots: Projectiles = Projectiles.of(get_tree())
	if shots == null:
		return
	var from: Vector3 = muzzle()
	var speed: float = stats.number("shot_speed")
	var target: Vector3 = player.chest()
	target += player.velocity * (from.distance_to(target) / speed) * _lead
	var direction: Vector3 = from.direction_to(target)
	var side: Vector3 = direction.cross(Vector3.UP).normalized()
	if not _is_precise:
		# A visible miss, to either side.
		var miss: float = stats.number("miss_offset") * _random.randf_range(0.7, 1.4)
		target += side * miss * (1.0 if _random.randf() < 0.5 else -1.0)
		direction = from.direction_to(target)
	# Speed is armor.
	var spread: float = stats.number("spread_deg")
	spread += stats.number("speed_spread_deg") * player.velocity.length()
	direction = direction.rotated(side, deg_to_rad(_random.randfn(0.0, spread / 2.0)))
	direction = direction.rotated(Vector3.UP, deg_to_rad(_random.randfn(0.0, spread / 2.0)))
	var tags: Array[String] = ["damage.ballistic"]
	shots.fire(from, direction * speed, stats.number("attack_damage"), self, tags)
	visual.kick()
	Events.muzzle_flashed.emit(from, direction)
	Events.sound_made.emit(&"cop_shot", from)
