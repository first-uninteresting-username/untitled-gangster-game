class_name Combo
extends RefCounted
## The combo score. It is only a score: it never pays souls, damage or slow motion.
##
## Variety raises the multiplier, repetition shrinks the points, and time drains the combo.

## The points each rank needs.
const RANKS: Dictionary[int, String] = {
	0: "",
	250: "Loitering",
	700: "Nuisance",
	1500: "Menace",
	3000: "Public hazard",
	5500: "Breaking news",
	9000: "Natural disaster",
	15000: "Act of God",
}

var score: int = 0
var time_left: float = 0.0
var multiplier: float = 1.0

## What the last points were for.
var last_title: String = ""
var last_points: int = 0

## Score of the last combo that ended, and whether it was a record.
var final_score: int = 0
var was_best: bool = false

var _recent: Array[String] = []
var _numbers: TuningGroup = TuningGroup.new("base:combo")


func number(key: String) -> float:
	return _numbers.number(key)


func is_running() -> bool:
	return time_left > 0.0


## Adds points under a title, and restarts the timer. Returns the points gained.
func add(title: String, points: float) -> int:
	var share: float = pow(number("repeat_share"), _recent.count(title))
	_recent.append(title)
	while _recent.size() > int(number("memory")):
		_recent.pop_front()
	var kinds: Dictionary[String, bool] = { }
	for each: String in _recent:
		kinds[each] = true
	multiplier = 1.0 + (kinds.size() - 1) * number("variety_step")
	multiplier = minf(multiplier, number("max_multiplier"))
	last_title = title
	last_points = roundi(points * share * multiplier)
	score += last_points
	time_left = number("drain_s")
	return last_points


func tick(delta: float, best: int) -> bool:
	if not is_running():
		return false
	time_left -= delta
	return time_left <= 0.0 and end(best)


## Taking damage shortens it.
func hurt() -> void:
	if is_running():
		time_left = maxf(time_left - number("hurt_s"), 0.01)


## Ends the combo. Returns whether it beat [param best].
func end(best: int) -> bool:
	final_score = score
	was_best = score > best
	score = 0
	time_left = 0.0
	multiplier = 1.0
	last_title = ""
	last_points = 0
	_recent.clear()
	return was_best


func rank() -> String:
	return rank_of(score)


static func rank_of(points: int) -> String:
	var found: String = ""
	for needed: int in RANKS:
		if points >= needed:
			found = RANKS[needed]
	return found
