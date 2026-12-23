class_name Health
extends Node
## Hit points of the parent node. Players, people and breakable props all use this.

signal damaged(hit: Damage)
signal died(hit: Damage)

const NAME: String = "Health"

var maximum: float = 100.0
var current: float = 100.0

## What the player earns for killing this.
var souls: int = 0

## Tags of the content entry this belongs to.
var tags: Array[String] = []

## Optional. Takes the [Damage] and returns true to ignore it.
var ignores: Callable = Callable()


static func create(hit_points: float) -> Health:
	var health: Health = Health.new()
	health.name = NAME
	health.maximum = hit_points
	health.current = hit_points
	return health


## Returns the health of a node, or null if it cannot be hurt.
static func of(node: Node) -> Health:
	return node.get_node_or_null(NAME) as Health if node != null else null


func is_dead() -> bool:
	return current <= 0.0


## The node that has this health.
func body() -> Node3D:
	return get_parent() as Node3D


## Returns whether the hit took anything.
func apply(hit: Damage) -> bool:
	if is_dead() or hit.amount <= 0.0:
		return false
	if ignores.is_valid() and ignores.call(hit):
		return false
	hit.amount = minf(hit.amount, current)
	current -= hit.amount
	damaged.emit(hit)
	Events.damaged.emit(self, hit)
	if is_dead():
		died.emit(hit)
		Events.killed.emit(self, hit)
	return true


## Returns how much was really restored.
func restore(amount: float) -> float:
	if is_dead():
		return 0.0
	var before: float = current
	current = minf(current + amount, maximum)
	return current - before


func refill() -> void:
	current = maximum
