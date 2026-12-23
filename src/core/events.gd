extends Node
## Autoload `Events`: signals that cross system boundaries (SPEC.md section 13).
##
## Declare a signal here when its sender and receiver live in different `src/` folders. Give every
## parameter a type; a test enforces it. Signals within one system stay on its own nodes.

@warning_ignore_start("unused_signal")

## The player switched between keyboard and mouse, and a controller.
signal input_device_changed(is_gamepad: bool)

## The effective game speed changed. Only `Clock` emits this.
signal time_scale_changed(scale: float)

## A tuning value was edited while the game runs. See `Tuning` for the path format.
signal tuning_changed(path: String, value: float)

## The player changed an option. See `Settings` for the names.
signal setting_changed(key: String)

## The player changed a key or button binding.
signal controls_changed

## Something with health was hit. The amount is what it really lost.
signal damaged(victim: Health, hit: Damage)

## Something with health ran out of it. The player's own death is reported here too.
signal killed(victim: Health, hit: Damage)

## A shot flew from one point to another. Only for showing it.
signal shot_traced(from: Vector3, to: Vector3, is_heavy: bool)

## A shot hit something without health.
signal surface_hit(at: Vector3, normal: Vector3)

## Someone other than the player fired from here.
signal muzzle_flashed(at: Vector3, direction: Vector3)

## Something blew up. The damage is dealt by `Blast`; this is for showing it.
signal exploded(at: Vector3, radius: float)

## A sound in the world, by its name in `CombatAudio`.
signal sound_made(sound: StringName, at: Vector3)

## The player did something that a running combo rewards.
signal trick_done(title: String)

## The player walked into a safehouse.
signal safehouse_visited(id: String)

## The player touched the souls dropped at the last death.
signal souls_recovered

## The player is back at a checkpoint, or the playground was rebuilt.
signal player_respawned
