class_name Weapon
extends RefCounted
## One carried weapon: its magazine, timers and numbers. It does not know who holds it.
##
## All timers run in game time, so slow motion slows reloading like everything else.

enum ReloadPress {
	STARTED,
	PERFECT,
	MISSED,
	IGNORED,
}

const SHARED: String = "base:player_combat"

var id: String
var title: String
var slot: int
var asset: String
var sound: String
var tags: Array[String]

var rounds: int = 0

## Time until it can fire again.
var cooldown: float = 0.0

## 0 to 1 while reloading, otherwise negative.
var reload_progress: float = -1.0

## 0 to 1 while the alternative fire charges.
var charge: float = 0.0

var _stats: TuningGroup
var _shared: TuningGroup = TuningGroup.new(SHARED)

# Each reload allows one try at the timed press. More would make mashing the best play.
var _has_tried: bool = false


func _init(entry: Dictionary) -> void:
	id = entry["id"]
	title = entry["name"]
	slot = int(entry["slot"] as float)
	asset = entry["asset"]
	sound = entry["sound"]
	tags = ContentRegistry.tags_of(entry)
	_stats = TuningGroup.new(id)
	rounds = magazine()


func stat(key: String) -> float:
	return _stats.number(key)


func magazine() -> int:
	return int(stat("magazine"))


func is_reloading() -> bool:
	return reload_progress >= 0.0


func tick(delta: float, is_held: bool) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if not is_held:
		charge = 0.0
		if rounds < magazine():
			start_reload()
	elif rounds == 0 and cooldown <= 0.0:
		start_reload()
	if is_reloading():
		var rate: float = 1.0 if is_held else _shared.number("holstered_reload")
		reload_progress += delta * rate / maxf(stat("reload_s"), 0.01)
		if reload_progress >= 1.0:
			_finish_reload()


## Builds up the alternative fire while its button is held.
func hold_charge(delta: float) -> void:
	charge = minf(charge + delta / maxf(stat("alt_charge_s"), 0.001), 1.0)


func can_fire(is_alt: bool) -> bool:
	return cooldown <= 0.0 and rounds >= cost(is_alt)


func cost(is_alt: bool) -> int:
	return int(stat("alt_rounds")) if is_alt else 1


## Spends the rounds for one shot. Firing breaks off a reload.
func spend(is_alt: bool) -> void:
	rounds -= cost(is_alt)
	cooldown = stat("alt_interval_s" if is_alt else "interval_s")
	reload_progress = -1.0
	charge = 0.0


func start_reload() -> void:
	if is_reloading() or rounds >= magazine():
		return
	reload_progress = 0.0
	_has_tried = false
	charge = 0.0


## The reload button: starts a reload, or tries to finish one early.
func press_reload() -> ReloadPress:
	if not is_reloading():
		if rounds >= magazine():
			return ReloadPress.IGNORED
		start_reload()
		return ReloadPress.STARTED
	if _has_tried:
		return ReloadPress.IGNORED
	_has_tried = true
	if reload_progress < window_start() or reload_progress > window_end():
		return ReloadPress.MISSED
	_finish_reload()
	return ReloadPress.PERFECT


## Whether the timed press is still available in this reload.
func can_time_reload() -> bool:
	return is_reloading() and not _has_tried


func window_start() -> float:
	return _shared.number("reload_window_start")


func window_end() -> float:
	return _shared.number("reload_window_end")


func refill() -> void:
	_finish_reload()
	cooldown = 0.0
	charge = 0.0


## The share of the damage that is left after [param distance] meters.
func falloff(distance: float) -> float:
	var start: float = stat("falloff_start")
	var way: float = (distance - start) / maxf(stat("falloff_end") - start, 0.001)
	return lerpf(1.0, stat("falloff_share"), clampf(way, 0.0, 1.0))


func _finish_reload() -> void:
	rounds = magazine()
	reload_progress = -1.0
