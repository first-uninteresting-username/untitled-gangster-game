class_name CombatHud
extends HudLayer
## The fight part of the heads-up display: health, magazine, souls, combo, hits given and taken, the
## way to dropped souls, and the death screen. It only reads.

const HEALTH_COLOR: Color = Color(0.45, 0.95, 0.5)
const LOW_COLOR: Color = Color(1.0, 0.35, 0.3)
const SOUL_COLOR: Color = Color(0.45, 1.0, 0.85)
const COMBO_COLOR: Color = Color(1.0, 0.78, 0.25)

const HEALTH_BAR: Vector2 = Vector2(260.0, 14.0)
const HEAL_BAR: Vector2 = Vector2(180.0, 6.0)
const COMBO_BAR: Vector2 = Vector2(220.0, 5.0)
const RELOAD_RADIUS: float = 24.0
const HIT_S: float = 0.18
const HURT_S: float = 0.9
const RANK_S: float = 1.6
const RESULT_S: float = 3.0
const SOULS_RATE: float = 8.0
const EDGE: float = 60.0

var _hit_left: float = 0.0
var _is_kill: bool = false
var _is_headshot: bool = false

# Recent hits on the player: where each came from, and how long it still shows.
var _hurts: Array[Dictionary] = []

var _shown_souls: float = 0.0
var _rank: String = ""
var _rank_left: float = 0.0
var _result_left: float = 0.0
var _was_running: bool = false
var _notice: String = ""
var _notice_left: float = 0.0


func _ready() -> void:
	super()
	_shown_souls = Save.souls
	var player: PlayerBody = _player()
	if player != null:
		player.combat.hit_landed.connect(_on_hit_landed)
	Events.damaged.connect(_on_damaged)
	Events.safehouse_visited.connect(
		func(_id: String) -> void:
			_show_notice("Checkpoint saved"),
	)
	Events.souls_recovered.connect(
		func() -> void:
			_show_notice("Souls recovered"),
	)
	Events.player_respawned.connect(
		func() -> void:
			_hurts.clear(),
	)


func _process(delta: float) -> void:
	super(delta)
	var real_delta: float = delta / Engine.time_scale
	_hit_left -= real_delta
	_rank_left -= real_delta
	_result_left -= real_delta
	_notice_left -= real_delta
	_shown_souls = lerpf(_shown_souls, Save.souls, 1.0 - exp(-SOULS_RATE * real_delta))
	for hurt: Dictionary in _hurts:
		hurt["left"] -= real_delta
	_hurts = _hurts.filter(
		func(hurt: Dictionary) -> bool:
			return hurt["left"] > 0.0,
	)


func _draw_all() -> void:
	var player: PlayerBody = _player()
	var session: Session = get_tree().get_first_node_in_group(Session.GROUP) as Session
	if player == null or session == null:
		return
	_draw_hurts(player)
	_draw_health(player.combat)
	_draw_souls()
	if session.respawn_left > 0.0:
		_draw_death(session)
		return
	_draw_drop(player)
	_draw_weapon(player)
	_draw_hit_marker()
	_draw_combo(session.combo)
	if _notice_left > 0.0:
		var color: Color = Color(SOUL_COLOR, clampf(_notice_left, 0.0, 1.0))
		_draw_centered(Vector2(_canvas.size.x / 2.0, _canvas.size.y * 0.24), _notice, 24, color)


func _draw_health(combat: PlayerCombat) -> void:
	var at: Vector2 = Vector2(MARGIN, _canvas.size.y - MARGIN - 116.0)
	var share: float = combat.health.current / combat.health.maximum
	var color: Color = HEALTH_COLOR if share > 0.35 else LOW_COLOR
	_draw_bar(Rect2(at, HEALTH_BAR), share, color)
	_draw_text(at + Vector2(HEALTH_BAR.x + 12.0, 14.0), "%d" % ceili(combat.health.current), 22)
	var ready_share: float = 1.0 - combat.heal_cooldown / combat.number("heal_cooldown_s")
	var is_ready: bool = combat.heal_cooldown <= 0.0
	at.y += 22.0
	_draw_bar(Rect2(at, HEAL_BAR), ready_share, INK if is_ready else DIM)
	var key: String = Controls.prompt(Controls.GameButton.HEAL, PlayerInput.is_gamepad)
	_draw_text(
		at + Vector2(HEAL_BAR.x + 12.0, 8.0),
		"HEAL [%s]" % key,
		13,
		INK if is_ready else DIM,
	)


func _draw_weapon(player: PlayerBody) -> void:
	var combat: PlayerCombat = player.combat
	var weapon: Weapon = combat.weapon
	var center: Vector2 = _canvas.size / 2.0
	var right: float = _canvas.size.x - MARGIN
	var at: Vector2 = Vector2(right - 110.0, _canvas.size.y - MARGIN - 62.0)
	_draw_text(at, "%d" % weapon.rounds, 44, LOW_COLOR if weapon.rounds == 0 else INK)
	_draw_text(at + Vector2(58.0, 0.0), "/ %d" % weapon.magazine(), 20)
	var x: float = right
	for i: int in range(combat.weapons.size() - 1, -1, -1):
		var each: Weapon = combat.weapons[i]
		var text: String = "%d %s" % [each.slot, each.title]
		x -= _text_width(text, 15)
		_draw_text(Vector2(x, at.y - 48.0), text, 15, INK if each == weapon else Color(INK, 0.55))
		x -= 16.0
	if weapon.is_reloading():
		_draw_reload(center, weapon)
	elif weapon.charge > 0.0:
		var color: Color = COMBO_COLOR if weapon.charge >= 1.0 else INK
		_draw_ring(center, 0.0, weapon.charge, color, 3.0)
	if combat.aim.is_blocked and not player.camera.is_position_behind(combat.aim.stop):
		# The muzzle is behind something: this is where the shot really goes.
		var stop: Vector2 = player.camera.unproject_position(combat.aim.stop)
		var arm: Vector2 = Vector2(6.0, 6.0)
		_canvas.draw_line(stop - arm, stop + arm, LOW_COLOR, 2.5, true)
		arm.x = -arm.x
		_canvas.draw_line(stop - arm, stop + arm, LOW_COLOR, 2.5, true)


## A ring that fills up. The bright part is the moment for the timed press.
func _draw_reload(center: Vector2, weapon: Weapon) -> void:
	_draw_ring(center, 0.0, 1.0, SHADE, 5.0)
	if weapon.can_time_reload():
		_draw_ring(center, weapon.window_start(), weapon.window_end(), COMBO_COLOR, 5.0)
	_draw_ring(center, 0.0, weapon.reload_progress, INK, 2.5)


func _draw_ring(center: Vector2, from: float, to: float, color: Color, width: float) -> void:
	var start: float = -PI / 2.0
	_canvas.draw_arc(
		center,
		RELOAD_RADIUS,
		start + TAU * from,
		start + TAU * to,
		40,
		color,
		width,
		true,
	)


func _draw_hit_marker() -> void:
	if _hit_left <= 0.0:
		return
	var center: Vector2 = _canvas.size / 2.0
	var color: Color = LOW_COLOR if _is_kill else (COMBO_COLOR if _is_headshot else INK)
	color.a = clampf(_hit_left / HIT_S * 2.0, 0.0, 1.0)
	var length: float = 13.0 if _is_kill else 8.0
	for side: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var way: Vector2 = side.normalized()
		_canvas.draw_line(center + way * 7.0, center + way * (7.0 + length), color, 2.5, true)


## Red arcs around the crosshair point to whoever hit the player.
func _draw_hurts(player: PlayerBody) -> void:
	var center: Vector2 = _canvas.size / 2.0
	for hurt: Dictionary in _hurts:
		var fade: float = hurt["left"] / HURT_S
		var to: Vector3 = (hurt["from"] as Vector3) - player.global_position
		var local: Vector3 = to.rotated(Vector3.UP, -player.yaw)
		var angle: float = atan2(local.z, local.x)
		_canvas.draw_arc(
			center,
			90.0,
			angle - 0.3,
			angle + 0.3,
			12,
			Color(LOW_COLOR, fade),
			6.0,
			true,
		)
	if not _hurts.is_empty() and Settings.flag("flashing_effects"):
		var newest: float = _hurts[-1]["left"] / HURT_S
		_canvas.draw_rect(
			Rect2(Vector2.ZERO, _canvas.size),
			Color(LOW_COLOR, 0.35 * newest * newest),
			false,
			40.0,
		)


func _draw_souls() -> void:
	var text: String = "%d" % roundi(_shown_souls)
	var width: float = _text_width(text, 34)
	var right: float = _canvas.size.x - MARGIN
	_draw_text(Vector2(right - width, 58.0), text, 34, SOUL_COLOR)
	_draw_text(Vector2(right - _text_width("SOULS", 13), 76.0), "SOULS", 13)


func _draw_combo(combo: Combo) -> void:
	if combo.is_running():
		var rank: String = combo.rank()
		if rank != _rank and not rank.is_empty():
			_rank_left = RANK_S
		_rank = rank
	elif _was_running:
		_result_left = RESULT_S
		_rank = ""
	_was_running = combo.is_running()
	var right: float = _canvas.size.x - MARGIN
	var top: float = _canvas.size.y * 0.3
	if combo.is_running():
		var score: String = "%d  x%.1f" % [combo.score, combo.multiplier]
		_draw_text(Vector2(right - _text_width(score, 32), top), score, 32, COMBO_COLOR)
		var bar: Rect2 = Rect2(Vector2(right - COMBO_BAR.x, top + 12.0), COMBO_BAR)
		_draw_bar(bar, combo.time_left / combo.number("drain_s"), INK)
		var last: String = "%s  +%d" % [combo.last_title, combo.last_points]
		_draw_text(Vector2(right - _text_width(last, 18), top + 42.0), last, 18)
		_draw_text(Vector2(right - _text_width(_rank, 22), top + 70.0), _rank, 22, COMBO_COLOR)
	elif _result_left > 0.0 and combo.final_score > 0:
		var title: String = "New best combo" if combo.was_best else "Combo"
		var result: String = "%s: %d" % [title, combo.final_score]
		var color: Color = Color(COMBO_COLOR if combo.was_best else INK, minf(_result_left, 1.0))
		_draw_text(Vector2(right - _text_width(result, 24), top), result, 24, color)
	if _rank_left > 0.0:
		var pop: float = clampf((_rank_left - RANK_S + 0.15) / 0.15, 0.0, 1.0)
		var place: Vector2 = Vector2(_canvas.size.x / 2.0, _canvas.size.y * 0.32)
		var tint: Color = Color(COMBO_COLOR, clampf(_rank_left * 2.0, 0.0, 1.0))
		_draw_centered(place, _rank.to_upper() + "!", 44 + roundi(pop * 24.0), tint)


## Points to the dropped souls. Off the screen, the marker stays at its edge.
func _draw_drop(player: PlayerBody) -> void:
	if Save.drop_souls <= 0:
		return
	var at: Vector3 = Save.drop_position + Vector3.UP * 1.6
	var center: Vector2 = _canvas.size / 2.0
	# A point beside the camera has no place on the screen.
	if absf((player.camera.global_transform.affine_inverse() * at).z) < 0.1:
		return
	var place: Vector2 = player.camera.unproject_position(at)
	if player.camera.is_position_behind(at):
		# Behind the camera the projection is mirrored. Push it out to the edge.
		place = center + (center - place).normalized() * _canvas.size.length()
	var room: Vector2 = center - Vector2.ONE * EDGE
	var off: Vector2 = place - center
	var share: float = maxf(absf(off.x) / room.x, absf(off.y) / room.y)
	if share > 1.0:
		place = center + off / share
	var size: float = 9.0
	var points: PackedVector2Array = [
		place + Vector2(0.0, -size),
		place + Vector2(size, 0.0),
		place + Vector2(0.0, size),
		place + Vector2(-size, 0.0),
	]
	_canvas.draw_colored_polygon(points, SOUL_COLOR)
	var distance: int = roundi(player.global_position.distance_to(Save.drop_position))
	var text: String = "%d souls  %d m" % [Save.drop_souls, distance]
	_draw_centered(place + Vector2(0.0, 28.0), text, 15, SOUL_COLOR)


func _draw_death(session: Session) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.12, 0.0, 0.02, 0.45))
	var center: Vector2 = _canvas.size / 2.0
	_draw_centered(center + Vector2(0.0, -40.0), "YOU DIED", 72, LOW_COLOR)
	if session.lost_souls > 0:
		var lost: String = "%d souls are waiting where you fell" % session.lost_souls
		_draw_centered(center + Vector2(0.0, 10.0), lost, 24, SOUL_COLOR)
	if session.destroyed_souls > 0:
		var gone: String = "%d older souls are gone for good" % session.destroyed_souls
		_draw_centered(center + Vector2(0.0, 42.0), gone, 18, DIM)
	var key: String = Controls.prompt(Controls.GameButton.JUMP, PlayerInput.is_gamepad)
	_draw_centered(center + Vector2(0.0, 90.0), "[%s] get up now" % key, 18)


func _player() -> PlayerBody:
	return get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody


func _show_notice(text: String) -> void:
	_notice = text
	_notice_left = 2.0


func _on_hit_landed(is_kill: bool, is_headshot: bool) -> void:
	# A kill marker is not replaced by the next pellet's hit.
	if _hit_left > 0.0 and _is_kill and not is_kill:
		return
	_hit_left = HIT_S * (1.6 if is_kill else 1.0)
	_is_kill = is_kill
	_is_headshot = is_headshot


func _on_damaged(victim: Health, hit: Damage) -> void:
	var player: PlayerBody = _player()
	if player == null or victim != player.combat.health:
		return
	var from: Vector3 = hit.position - hit.impulse
	if is_instance_valid(hit.source):
		from = hit.source.global_position
	_hurts.append({ "from": from, "left": HURT_S })
