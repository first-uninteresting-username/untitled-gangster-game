class_name Cop
extends Npc
## What all cops share: patrolling, noticing, searching, dodging, panicking and shouting. How they
## attack is up to [GunCop] and [BatonCop], in [method _fight].

enum Mode {
	PATROL,
	NOTICE,
	SEARCH,
	MOVE,
	COVER,
	AIM,
	ATTACK,
	RECOVER,
	DODGE,
	PANIC,
}

const LOOK_INTERVAL_S: float = 0.1
const PATROL_RADIUS: float = 8.0
const NEAR_DISTANCE: float = 5.0
const DODGE_S: float = 0.36
const DODGE_RANGE: float = 38.0

## The player aims at a cop when the view is this close to it.
const THREAT_ANGLE: float = deg_to_rad(4.0)
const PANIC_RANGE: float = 11.0
const SEARCH_SPREAD: float = 9.0
const SPACING: float = 0.75

const NOTICE_BARKS: Array[String] = [
	"HEY!",
	"FREEZE!",
	"THAT'S A CRIME!",
	"NOT ON MY SHIFT!",
	"OI!",
]
const LOST_BARKS: Array[String] = ["LOST 'EM!", "CHECK THE ROOFS!", "SPREAD OUT!", "HELLO?"]
const DODGE_BARKS: Array[String] = ["WHOA!", "MISSED ME!", "NOPE!", "HAH!"]
const PANIC_BARKS: Array[String] = ["I HAVE A PENSION!", "NOT WORTH IT!", "MOMMY!", "I QUIT!"]
const LAUNCH_BARKS: Array[String] = ["WAAAH!", "MY HAT!", "NOT AGAIN!", "WHEEE!"]

## Where it stands when nothing happens.
var post: Vector3 = Vector3.INF

var mode: Mode = Mode.PATROL
var can_see: bool = false

var _law: Law = null
var _look_left: float = 0.0
var _unseen_time: float = 0.0

## Time left in the current mode, for the modes that end by themselves.
var _timer: float = 0.0
var _threat_time: float = 0.0
var _dodge_cooldown: float = 0.0
var _dodge_direction: Vector3 = Vector3.ZERO
var _search_offset: Vector3 = Vector3.ZERO
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_law = get_tree().get_first_node_in_group(Law.GROUP) as Law
	_look_left = _random.randf() * LOOK_INTERVAL_S
	if not post.is_finite():
		post = global_position
	Events.killed.connect(_on_anyone_killed)


func _exit_tree() -> void:
	_interrupt()


func _think(delta: float) -> void:
	var player: PlayerBody = _player()
	if _law == null or player == null or not _law.is_alert or player.combat.health.is_dead():
		if mode != Mode.PATROL:
			_interrupt()
			_enter(Mode.PATROL)
		can_see = false
		_patrol(delta)
		return
	_timer -= delta
	_dodge_cooldown -= delta
	_look(player, delta)
	match mode:
		Mode.PATROL:
			stop()
			_enter(Mode.NOTICE, _stat_between("react_min_s", "react_max_s"))
			_shout(NOTICE_BARKS)
		Mode.NOTICE:
			turn_to(player.global_position)
			if _timer <= 0.0:
				_enter(Mode.MOVE)
		Mode.DODGE:
			if _timer <= 0.0:
				visual.is_dodging = false
				_enter(Mode.MOVE)
		Mode.PANIC:
			_flee(player)
		_:
			if not _try_dodge(player, delta):
				_fight(player, delta)

# --- For subclasses ---


## One tick of fighting. The modes from SEARCH to RECOVER belong to it.
func _fight(_player_body: PlayerBody, _delta: float) -> void:
	pass


## Drops whatever attack was going on.
func _interrupt() -> void:
	visual.aim = 0.0
	visual.windup = 0.0
	visual.is_dodging = false
	visual.is_panicking = false
	set_crouching(false)


func _enter(next: Mode, seconds: float = 0.0) -> void:
	mode = next
	_timer = seconds

# --- Shared behavior ---


func _on_launched() -> void:
	_interrupt()
	if mode != Mode.PATROL:
		_enter(Mode.MOVE)
	if _random.randf() < 0.5:
		_shout(LAUNCH_BARKS)


func _on_staggered() -> void:
	_interrupt()
	if mode != Mode.PATROL:
		_enter(Mode.MOVE)


func _controlled_velocity() -> Vector3:
	return _dodge_direction * stats.number("dodge_speed") if mode == Mode.DODGE else Vector3.INF


func _player() -> PlayerBody:
	return get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody


func _patrol(delta: float) -> void:
	if not has_arrived():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = _random.randf_range(1.0, 4.0)
	var angle: float = _random.randf() * TAU
	var way: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * _random.randf()
	var target: Vector3 = post + way * PATROL_RADIUS
	walk_to(target, stats.number("patrol_speed"))
	turn_to(target)


func _look(player: PlayerBody, delta: float) -> void:
	_look_left -= delta
	_unseen_time = 0.0 if can_see else _unseen_time + delta
	if _look_left > 0.0:
		return
	_look_left = LOOK_INTERVAL_S
	var to: Vector3 = player.chest()
	var distance: float = eye().distance_to(to)
	can_see = distance < stats.number("sight_range") and _has_line(player, eye(), to)
	if can_see or distance < NEAR_DISTANCE:
		_law.report_sighting(player.global_position, player.velocity)


## Another cop in the way counts as blocked, so they spread out instead of shooting each other.
func _has_line(player: PlayerBody, from: Vector3, to: Vector3) -> bool:
	var hit: Dictionary = _ray(from, to)
	return hit.is_empty() or hit["collider"] == player or hit["collider"] == player.vehicle


## Everybody looks somewhere else around the place where the player was heading.
func _search() -> void:
	if mode != Mode.SEARCH:
		_enter(Mode.SEARCH, _random.randf_range(2.0, 3.5))
		var angle: float = _random.randf() * TAU
		_search_offset = Vector3(cos(angle), 0.0, sin(angle)) * SEARCH_SPREAD
		if _law.time_since_sighting() > 1.0:
			_shout(LOST_BARKS)
	if _timer <= 0.0:
		mode = Mode.MOVE
		return
	walk_to(_law.expected_position() + _search_offset, stats.number("move_speed"))
	_face_path(_law.last_seen)


func _face_path(otherwise: Vector3) -> void:
	turn_to(_path[_path_index] if _path_index < _path.size() else otherwise)


## Rolls out of the crosshair. Someone who is looked at for a while expects a shot.
func _try_dodge(player: PlayerBody, delta: float) -> bool:
	var to: Vector3 = chest() - player.view_origin()
	var is_aimed_at: bool = (
		can_see and to.length() < DODGE_RANGE and to.angle_to(-player.view_basis().z) < THREAT_ANGLE
	)
	_threat_time = _threat_time + delta if is_aimed_at else 0.0
	if _dodge_cooldown > 0.0 or _threat_time < stats.number("dodge_aim_s"):
		return false
	if mode == Mode.AIM or mode == Mode.ATTACK:
		# Committed. This is when to shoot it.
		return false
	_dodge_cooldown = stats.number("dodge_cooldown_s") * _random.randf_range(0.8, 1.6)
	var side: Vector3 = Vector3(to.x, 0.0, to.z).normalized().cross(Vector3.UP)
	for sign_value: float in [1.0, -1.0] if _random.randf() < 0.5 else [-1.0, 1.0]:
		var reach: Vector3 = side * sign_value * stats.number("dodge_speed") * DODGE_S
		if _ray(global_position, global_position + reach * 1.2).is_empty():
			_interrupt()
			_dodge_direction = side * sign_value
			_enter(Mode.DODGE, DODGE_S)
			visual.is_dodging = true
			turn_to(global_position + _dodge_direction)
			if _random.randf() < 0.4:
				_shout(DODGE_BARKS)
			return true
	return false


func _flee(player: PlayerBody) -> void:
	visual.is_panicking = true
	if _timer <= 0.0:
		visual.is_panicking = false
		_enter(Mode.MOVE)
		return
	var away: Vector3 = global_position - player.global_position
	away.y = 0.0
	walk_to(global_position + away.normalized() * 10.0, stats.number("move_speed") * 1.25)
	_face_path(global_position + away)


## A direction from the player that few others attack from. This is what surrounds the player.
func _open_bearing(player: PlayerBody) -> float:
	var own: float = _bearing_of(global_position, player)
	var push: float = 0.0
	for other: Cop in _law.cops():
		if other == self:
			continue
		var gap: float = wrapf(own - _bearing_of(other.global_position, player), -PI, PI)
		if absf(gap) < SPACING:
			push += (SPACING - absf(gap)) * (1.0 if gap >= 0.0 else -1.0)
	return own + clampf(push, -1.2, 1.2)


static func _bearing_of(at: Vector3, player: PlayerBody) -> float:
	return atan2(at.x - player.global_position.x, at.z - player.global_position.z)


func _shout(lines: Array[String]) -> void:
	if _law != null and _law.may_bark():
		visual.bark(lines[_random.randi() % lines.size()])


func _stat_between(low: String, high: String) -> float:
	return _random.randf_range(stats.number(low), stats.number(high))


## Seeing a colleague explode is bad for morale.
func _on_anyone_killed(victim: Health, hit: Damage) -> void:
	if victim == health or health.is_dead() or not hit.is_by_player() or not can_see:
		return
	if state != State.STANDING or mode == Mode.PATROL or mode == Mode.PANIC:
		return
	var is_near: bool = victim.body().global_position.distance_to(global_position) < PANIC_RANGE
	if is_near and _random.randf() < stats.number("panic_chance"):
		_interrupt()
		_enter(Mode.PANIC, stats.number("panic_s") * _random.randf_range(0.7, 1.3))
		_shout(PANIC_BARKS)
