class_name MovementValues
extends RefCounted
## The movement numbers as typed fields, kept in step with live edits in `Tuning`.
##
## Each field is named after a value of `base:player_movement`; a test compares the two lists.
## Speeds are in m/s, accelerations in m/s², lengths in meters.

const ENTRY: String = "base:player_movement"

var noclip_speed: float
var run_speed: float
var ground_acceleration: float
var ground_stop: float
var overspeed_decay: float
var air_control: float
var air_drag: float
var gravity: float
var max_fall_speed: float
var jump_height: float
var jump_cut: float
var coyote_time_s: float
var jump_buffer_s: float
var floor_max_angle_deg: float
var snap_distance: float
var ground_release_speed: float
var step_height: float
var wall_jumps: float
var wall_jump_push: float
var wall_jump_up: float
var wall_jump_reach: float
var wall_jump_bounce: float
var dash_charges: float
var dash_speed: float
var dash_boost: float
var dash_soft_cap: float
var dash_lift_deg: float
var dash_rise_keep: float
var dash_duration_s: float
var dash_recharge_s: float
var dash_decay: float
var crouch_speed: float
var slide_min_speed: float
var slide_boost: float
var slide_soft_cap: float
var slide_boost_recharge_s: float
var slide_glide_s: float
var slide_glide_friction: float
var slide_end_friction: float
var slide_turn_rate: float
var slide_slope_pull: float
var slam_speed: float
var slam_min_height: float
var slam_slide_bonus: float
var slam_radius_min: float
var slam_radius_max: float
var slam_push: float
var slam_bounce_window_s: float
var slam_bounce_share: float
var slam_bounce_max: float
var hook_range: float
var hook_refire_s: float
var hook_blocked_s: float
var hook_kick: float
var hook_pull: float
var hook_reel_speed: float
var hook_min_reel: float
var hook_soft_cap: float
var hook_gravity: float
var hook_steer: float
var hook_jump_boost: float
var hook_assist_deg: float
var hook_yank_speed: float
var mantle_height: float
var mantle_speed: float
var knock_min_speed: float
var slow_motion_scale: float
var slow_motion_duration_s: float
var slow_motion_refill_s: float
var slow_motion_kill_gain: float

var aim_time_s: float
var aim_zoom: float
var aim_look: float


func _init() -> void:
	for path: String in Tuning.paths():
		_on_tuning_changed(path, Tuning.get_value(path))
	Events.tuning_changed.connect(_on_tuning_changed)


func jump_speed() -> float:
	return sqrt(2.0 * gravity * jump_height)


func _on_tuning_changed(path: String, value: float) -> void:
	if path.begins_with(ENTRY + "."):
		set(path.get_slice(".", 1), value)
