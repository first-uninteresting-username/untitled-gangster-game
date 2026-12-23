class_name BatonCop
extends Cop
## Sprints at the player in a zigzag, raises the baton as a warning, then lunges. Only two attack at
## once; the others circle. Jumping, dashing or hitting it during the windup all beat it.

const LUNGE_S: float = 0.22
const LUNGE_SPEED: float = 15.0
const STRIKE_RANGE: float = 2.3
const RECOVER_S: float = 0.75
const WEAVE: float = 3.5
const WEAVE_RATE: float = 4.0
const REACH_HEIGHT: float = 2.2
const SLOT_RANGE: float = 14.0
const PUSH: float = 11.0
const CHARGE_BARKS: Array[String] = ["COME HERE!", "BONK TIME!", "STOP RESISTING!", "RAAAH!"]
const THROW_BARKS: Array[String] = ["CATCH!", "GET DOWN HERE!", "TAKE THIS!"]

var _time: float = 0.0
var _side: float = 1.0
var _throw_wait: float = 1.5
var _lunge: Vector3 = Vector3.ZERO
var _has_hit: bool = false


func _ready() -> void:
	super()
	_side = 1.0 if _random.randf() < 0.5 else -1.0
	_time = _random.randf() * TAU


func _interrupt() -> void:
	super()
	if _law != null:
		_law.free_melee_slot(self)


func _fight(player: PlayerBody, delta: float) -> void:
	_time += delta
	match mode:
		Mode.AIM:
			_wind_up(player)
		Mode.ATTACK:
			_strike(player)
		Mode.RECOVER:
			if _timer <= 0.0:
				_enter(Mode.MOVE)
		_:
			_charge(player, delta)


func _controlled_velocity() -> Vector3:
	return _lunge if mode == Mode.ATTACK else super()


func _charge(player: PlayerBody, delta: float) -> void:
	if not can_see and _law.time_since_sighting() > 1.5:
		_search()
		return
	mode = Mode.MOVE
	var to: Vector3 = player.global_position - _feet()
	var height: float = to.y
	to.y = 0.0
	var distance: float = to.length()
	var side: Vector3 = to.normalized().cross(Vector3.UP)
	if height > REACH_HEIGHT and can_see:
		_throw(player, delta)
		walk_to(
			_on_street(player.global_position - to.normalized() * 9.0 + side * _side * 3.0),
			stats.number("move_speed"),
		)
		turn_to(player.global_position)
		return
	# Someone still streets away must not keep the others waiting.
	var can_attack: bool = distance < SLOT_RANGE and _law.take_melee_slot(self)
	if not can_attack:
		_law.free_melee_slot(self)
	if can_attack and distance < stats.number("keep_min") + 0.6 and height < REACH_HEIGHT:
		stop()
		_enter(Mode.AIM, stats.number("aim_s"))
		_shout(CHARGE_BARKS)
		Events.sound_made.emit(&"cop_aim", chest())
		return
	var goal: Vector3 = player.global_position + player.velocity * minf(distance / 25.0, 0.5)
	if can_attack:
		# Harder to hit on the way in, straight at the end.
		goal += side * sin(_time * WEAVE_RATE) * WEAVE * clampf((distance - 4.0) / 8.0, 0.0, 1.0)
	elif distance < SLOT_RANGE:
		var back: Vector3 = to.normalized() * stats.number("keep_max")
		goal = player.global_position - back + side * _side * 4.0
	walk_to(_on_street(goal), stats.number("move_speed"))
	if can_attack:
		_face_path(player.global_position)
	else:
		turn_to(player.global_position)


func _wind_up(player: PlayerBody) -> void:
	visual.windup = 1.0
	turn_to(player.global_position)
	if _timer > 0.0:
		return
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	_lunge = to.normalized() * LUNGE_SPEED
	_has_hit = false
	visual.windup = 0.0
	visual.strike()
	Events.sound_made.emit(&"swing", chest())
	_enter(Mode.ATTACK, LUNGE_S)


func _strike(player: PlayerBody) -> void:
	var to: Vector3 = player.chest() - chest()
	var is_near: bool = Vector2(to.x, to.z).length() < STRIKE_RANGE and absf(to.y) < 1.5
	if is_near and not _has_hit and to.dot(_lunge) > 0.0:
		_has_hit = true
		var tags: Array[String] = ["damage.melee"]
		var hit: Damage = Damage.create(
			self,
			stats.number("attack_damage"),
			chest(),
			Vector3.ZERO,
			tags,
		)
		if Damage.deal(player, hit):
			player.push(_lunge.normalized() * PUSH + Vector3.UP * 3.0)
			Events.sound_made.emit(&"punch", player.chest())
	if _timer <= 0.0:
		_law.free_melee_slot(self)
		_enter(Mode.RECOVER, RECOVER_S)


## Nobody is safe on a ledge: it throws whatever it finds.
func _throw(player: PlayerBody, delta: float) -> void:
	_throw_wait -= delta
	var shots: Projectiles = Projectiles.of(get_tree())
	if (
		_throw_wait > 0.0 or shots == null
		or chest().distance_to(player.chest()) > stats.number("fire_range")
	):
		return
	_throw_wait = _random.randf_range(1.4, 2.6)
	visual.strike()
	_shout(THROW_BARKS)
	var from: Vector3 = global_position + Vector3.UP * 1.1
	var velocity: Vector3 = from.direction_to(player.chest()) * stats.number("shot_speed")
	shots.fire(from, velocity, stats.number("attack_damage") / 2.0, self, ["damage.thrown"])
	Events.sound_made.emit(&"swing", from)
