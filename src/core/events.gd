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
