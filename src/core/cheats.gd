class_name Cheats
## Switches set by the debug tools and read by the systems they affect.

## The player flies through geometry.
static var noclip: bool = false

## The damage pipeline ignores hits on the player.
static var god_mode: bool = false

## The heat director holds this level. -1 leaves heat alone.
static var forced_heat: int = -1


static func reset() -> void:
	noclip = false
	god_mode = false
	forced_heat = -1
