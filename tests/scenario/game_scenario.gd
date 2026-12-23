class_name GameScenario
extends GutTest
## Base for tests that play the whole game from its main scene, with an empty save.

var _main: Node3D
var _player: PlayerBody
var _session: Session
var _law: Law


func before_each() -> void:
	Save.reset()
	await _start_game()


func after_each() -> void:
	Tuning.reload()
	PlayerInput.stop_replay()
	Cheats.reset()
	await _quit_game()
	Save.reset()


func _start_game() -> void:
	_main = (load("res://src/core/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	_player = _main.get_node("Player")
	_session = get_tree().get_first_node_in_group(Session.GROUP)
	_law = get_tree().get_first_node_in_group(Law.GROUP)
	await wait_physics_frames(5)


func _quit_game() -> void:
	_main.free()
	await wait_physics_frames(2)


func _stand_at(at: Vector3) -> void:
	_player.teleport(at)
	await wait_physics_frames(20)


func _die() -> void:
	var hit: Damage = Damage.create(null, 1000.0, _player.chest(), Vector3.ZERO, [])
	Damage.deal(_player, hit)
	await wait_physics_frames(2)
	assert_true(_player.is_down)


func _wait_for_respawn() -> void:
	for i: int in 600:
		if not _player.is_down:
			break
		await wait_physics_frames(1)
	await wait_physics_frames(3)
