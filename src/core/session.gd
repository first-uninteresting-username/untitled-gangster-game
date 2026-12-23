class_name Session
extends Node3D
## The rules around a fight: souls, death, checkpoints, the soul drop and the combo score.

const GROUP: StringName = &"session"

## Skipping the wait is possible after this, so a panicked jump does not skip it.
const MIN_WAIT_S: float = 0.7

const DEATH_SCALE: StringName = &"death"
const DEATH_TIME_SCALE: float = 0.35

var combo: Combo = Combo.new()

## Real seconds until the player is back. Zero while alive.
var respawn_left: float = 0.0

## What the last death cost, for the death screen.
var lost_souls: int = 0
var destroyed_souls: int = 0

var _start: Vector3 = Vector3.ZERO
var _dead_time: float = 0.0
var _drop: SoulDrop = null
var _is_dirty: bool = false

@onready var _player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP)


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_start = _player.global_position
	Events.killed.connect(_on_killed)
	Events.damaged.connect(_on_damaged)
	Events.trick_done.connect(_on_trick_done)
	Events.safehouse_visited.connect(_on_safehouse_visited)
	Events.souls_recovered.connect(_on_souls_recovered)
	_player.teleport(checkpoint_position())
	_player.last_safe_position = checkpoint_position()
	_place_drop()


func _exit_tree() -> void:
	Clock.clear_scale(DEATH_SCALE)
	# Quitting keeps the souls earned since the last save.
	if _is_dirty:
		_write()


func _physics_process(delta: float) -> void:
	# Ticks are constant in real time.
	var real_delta: float = 1.0 / Engine.physics_ticks_per_second
	if combo.tick(delta, Save.best_combo):
		_keep_best()
	if respawn_left <= 0.0:
		return
	_dead_time += real_delta
	respawn_left -= real_delta
	var skips: bool = PlayerInput.current.is_just_pressed(Controls.GameButton.JUMP)
	if respawn_left <= 0.0 or (skips and _dead_time > MIN_WAIT_S):
		respawn()


## The last safehouse visited, or the start of the game.
func checkpoint_position() -> Vector3:
	var safehouse: Safehouse = Safehouse.find(get_tree(), Save.checkpoint)
	return _start if safehouse == null else safehouse.global_position + Vector3.UP * 0.1


## Brings the player back at the checkpoint, whole and not wanted.
func respawn() -> void:
	_revive(checkpoint_position())


## Puts the player at the start and calms the city, without touching the save.
func restart() -> void:
	combo.end(Save.best_combo)
	_revive(_start)


func add_souls(amount: int) -> void:
	Save.souls = maxi(Save.souls + amount, 0)
	_is_dirty = true


func _revive(at: Vector3) -> void:
	respawn_left = 0.0
	Clock.clear_scale(DEATH_SCALE)
	_player.is_down = false
	_player.teleport(at)
	_player.last_safe_position = at
	_player.refill()
	_player.combat.refill()
	var law: Law = get_tree().get_first_node_in_group(Law.GROUP) as Law
	if law != null:
		law.reset()
	Events.player_respawned.emit()


func _die() -> void:
	respawn_left = _player.combat.number("respawn_s")
	_dead_time = 0.0
	if combo.end(Save.best_combo):
		Save.best_combo = combo.final_score
	_player.is_down = true
	_player.slow_motion.set_active(false)
	Clock.set_scale(DEATH_SCALE, DEATH_TIME_SCALE)
	Events.sound_made.emit(&"death", _player.chest())
	# Souls dropped before are gone, even if there are none to drop now.
	destroyed_souls = Save.drop_souls
	lost_souls = Save.souls
	Save.drop_souls = Save.souls
	# In the air this is the last ground the player stood on.
	Save.drop_position = _player.last_safe_position
	Save.souls = 0
	_write()
	_place_drop()


func _place_drop() -> void:
	if _drop != null:
		_drop.queue_free()
		_drop = null
	if Save.drop_souls <= 0:
		return
	_drop = SoulDrop.new()
	_drop.position = Save.drop_position
	add_child(_drop)


func _keep_best() -> void:
	Save.best_combo = combo.final_score
	_write()


func _write() -> void:
	_is_dirty = false
	Save.write()


func _on_killed(victim: Health, hit: Damage) -> void:
	if victim == _player.combat.health:
		_die()
		return
	if not hit.is_by_player():
		return
	add_souls(victim.souls)
	if not Tags.any_match(victim.tags, "npc"):
		combo.add("Property damage", combo.number("prop_points"))
		return
	combo.add(kill_title(victim, hit), combo.number("kill_points") + _style(hit))


func _on_damaged(victim: Health, _hit: Damage) -> void:
	if victim == _player.combat.health:
		combo.hurt()


## Moves only extend a combo. They do not start one, or running around would.
func _on_trick_done(title: String) -> void:
	if combo.is_running():
		combo.add(title, combo.number("style_points"))


func _on_safehouse_visited(id: String) -> void:
	Save.checkpoint = id
	if id not in Save.found:
		Save.found.append(id)
	_write()
	Events.sound_made.emit(&"checkpoint", _player.chest())


func _on_souls_recovered() -> void:
	add_souls(Save.drop_souls)
	Save.drop_souls = 0
	_write()
	_place_drop()
	Events.sound_made.emit(&"souls", _player.chest())


func _style(hit: Damage) -> float:
	var bonus: float = 0.0
	for tag: String in hit.tags:
		if Tags.matches(tag, "context") or Tags.matches(tag, "hit"):
			bonus += combo.number("style_points")
	return bonus


## The callout for a kill. The first match is the most special one.
static func kill_title(victim: Health, hit: Damage) -> String:
	if hit.has_tag("damage.deflect"):
		return "Return to sender"
	if hit.has_tag("damage.impact"):
		return "Gravity wins"
	if hit.has_tag("damage.slam"):
		return "Pancake"
	if hit.has_tag("damage.knock"):
		return "Hit and run"
	if hit.has_tag("effect.pierce"):
		return "Through and through"
	var npc: Npc = victim.body() as Npc
	if npc != null and npc.state == Npc.State.LAUNCHED:
		return "Airmail"
	if hit.has_tag("hit.headshot"):
		return "Headache"
	if hit.has_tag("damage.melee"):
		return "Bare hands"
	if hit.has_tag("context.close"):
		return "Personal space"
	if hit.has_tag("context.air"):
		return "Drive-by, no car"
	if hit.has_tag("context.slide"):
		return "Slide show"
	return "Civil disagreement"
