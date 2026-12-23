extends Node3D
## Entry point: the playground, the player, the law and the interface.

var _playground: Playground
var _session: Session

@onready var _player: PlayerBody = $Player


func _ready() -> void:
	_playground = Playground.new()
	add_child(_playground)
	add_child(Projectiles.new())
	add_child(CombatEffects.new())
	add_child(CombatAudio.new())
	add_child(
		Law.create(Playground.PATROL_POSTS, Playground.spawn_points(), Playground.cover_points())
	)
	_session = Session.new()
	add_child(_session)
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
	_session.restart()


func _cmd_restart(_args: PackedStringArray) -> String:
	restart()
	return "restarted"
