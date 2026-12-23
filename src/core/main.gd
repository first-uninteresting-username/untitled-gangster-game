extends Node3D
## Entry point: the M1 playground, the player and the interface.

var _playground: Playground
var _start: Transform3D

@onready var _player: PlayerBody = $Player


func _ready() -> void:
	_start = _player.global_transform
	_playground = Playground.new()
	add_child(_playground)
	($PauseMenu as PauseMenu).restart_requested.connect(restart)
	Debug.register_command("restart", "restart: rebuild the playground", _cmd_restart)
	# The smoke tests look for this line.
	print(
		"Started %s %s with %d content entries"
		% [
			ProjectSettings.get_setting("application/config/name"),
			ProjectSettings.get_setting("application/config/version"),
			Content.size(),
		],
	)


## Puts every prop and the player back.
func restart() -> void:
	_playground.queue_free()
	_playground = Playground.new()
	add_child(_playground)
	_player.teleport(_start.origin)
	_player.refill()


func _cmd_restart(_args: PackedStringArray) -> String:
	restart()
	return "restarted"
