class_name PlayerCombat
extends Node
## What the player does and suffers in a fight: health, healing, weapons, melee and the damage that
## movement deals.
##
## [method simulate] advances one tick from an [InputFrame], after [PlayerBody] moved. Movement does
## not depend on it, except for the push of a blast.

signal fired(weapon: Weapon, is_alt: bool)
signal switched(weapon: Weapon)
signal reload_pressed(result: Weapon.ReloadPress)
signal swung
signal healed

## The player hurt or killed something.
signal hit_landed(is_kill: bool, is_headshot: bool)

const BUTTONS: Dictionary = Controls.GameButton
const HEADSHOT: String = "hit.headshot"

## Shots closer than this are point blank.
const CLOSE_RANGE: float = 3.5
const MELEE_HEIGHT: float = 1.1
const MELEE_LIFT: float = 0.45

## Melee gives a body of this mass its full speed, and heavier ones less.
const SWING_MASS_KG: float = 80.0


## Where a shot would go right now.
class Aim:
	extends RefCounted

	## What the crosshair points at.
	var point: Vector3 = Vector3.ZERO

	## Something is between the player and that point, so the shot stops at [member stop].
	var is_blocked: bool = false
	var stop: Vector3 = Vector3.ZERO
	var target: Health = null

	## The shot bends to a target next to the crosshair.
	var is_assisted: bool = false


var health: Health
var weapons: Array[Weapon] = []
var weapon: Weapon
var aim: Aim = Aim.new()
var assist: AimAssist = AimAssist.new()

## Time until the heal ability is ready.
var heal_cooldown: float = 0.0

var _numbers: TuningGroup = TuningGroup.new(Weapon.SHARED)
var _input: InputFrame = InputFrame.new()
var _random: RandomNumberGenerator = RandomNumberGenerator.new()

var _last_end: Vector3 = Vector3.ZERO
var _since_hurt: float = 100.0
var _fire_buffer: float = 0.0
var _switch_left: float = 0.0
var _melee_cooldown: float = 0.0
var _deflect_left: float = 0.0

@onready var body: PlayerBody = get_parent()


func _ready() -> void:
	health = Health.create(number("max_health"))
	health.ignores = _ignores
	health.damaged.connect(_on_damaged)
	# The body is still adding its children.
	body.add_child.call_deferred(health)
	for entry: Dictionary in Content.of_type("weapon"):
		weapons.append(Weapon.new(entry))
	weapons.sort_custom(
		func(a: Weapon, b: Weapon) -> bool:
			return a.slot < b.slot,
	)
	weapon = weapons[0]
	body.slammed.connect(_on_slammed)
	body.knocked.connect(_on_knocked)
	body.hook_attached.connect(_on_hook_attached)
	body.bounced.connect(
		func(_height: float) -> void:
			Events.trick_done.emit("Slam bounce"),
	)
	body.wall_jumped.connect(Events.trick_done.emit.bind("Wall jump"))
	Events.damaged.connect(_on_anything_damaged)
	Events.killed.connect(_on_anything_killed)


func _physics_process(_delta: float) -> void:
	simulate(PlayerInput.current, 1.0 / Engine.physics_ticks_per_second)
	PlayerInput.is_near_target = PlayerInput.is_near_target or assist.target != null


func number(key: String) -> float:
	return _numbers.number(key)


## Advances one tick. [param real_delta] is unscaled, as in [method PlayerBody.simulate].
func simulate(input: InputFrame, real_delta: float) -> void:
	_input = input
	var delta: float = real_delta * Engine.time_scale
	for each: Weapon in weapons:
		each.tick(delta, each == weapon)
	heal_cooldown = maxf(heal_cooldown - delta, 0.0)
	_melee_cooldown = maxf(_melee_cooldown - delta, 0.0)
	_switch_left = maxf(_switch_left - delta, 0.0)
	_fire_buffer = maxf(_fire_buffer - real_delta, 0.0)
	health.maximum = number("max_health")
	health.current = minf(health.current, health.maximum)
	if health.is_dead():
		return
	_since_hurt += delta
	if _since_hurt >= number("regen_delay_s"):
		health.restore(number("regen_per_s") * delta)
	assist.tick(body, _numbers, real_delta)
	aim = _find_aim(weapon.stat("range"))
	if input.is_just_pressed(BUTTONS.HEAL):
		heal()
	_handle_switching()
	if input.is_just_pressed(BUTTONS.RELOAD):
		_press_reload()
	_handle_melee(delta)
	_handle_fire(delta)


## Everything back to how a life starts.
func refill() -> void:
	health.maximum = number("max_health")
	health.refill()
	heal_cooldown = 0.0
	_since_hurt = 100.0
	for each: Weapon in weapons:
		each.refill()


## The heal ability. Returns false while it is on cooldown.
func heal() -> bool:
	if heal_cooldown > 0.0 or health.is_dead():
		return false
	heal_cooldown = number("heal_cooldown_s")
	health.restore(number("heal_amount"))
	for target: Node3D in _targets_within(number("heal_radius")):
		var out: Vector3 = _away(target)
		var rigid: RigidBody3D = target as RigidBody3D
		if rigid != null and rigid.is_in_group(GrappleHook.YANK_GROUP):
			var push: Vector3 = (out + Vector3.UP * 0.6) * number("heal_push") * rigid.mass
			Damage.deal(rigid, Damage.create(body, 0.0, rigid.global_position, push, []))
	Events.sound_made.emit(&"heal", body.chest())
	healed.emit()
	return true


func select(slot: int) -> void:
	for each: Weapon in weapons:
		if each.slot == slot and each != weapon:
			_switch_to(each)


## 0 to 1: how far the reload of the held weapon is, or negative.
func reload_progress() -> float:
	return weapon.reload_progress


func is_switching() -> bool:
	return _switch_left > 0.0

# --- Buttons ---


func _handle_switching() -> void:
	for slot: int in range(1, 9):
		if _input.is_just_pressed(BUTTONS.WEAPON_1 + slot - 1):
			select(slot)
	var step: int = int(_input.is_just_pressed(BUTTONS.WEAPON_NEXT))
	step -= int(_input.is_just_pressed(BUTTONS.WEAPON_PREVIOUS))
	if step != 0:
		_switch_to(weapons[posmod(weapons.find(weapon) + step, weapons.size())])


func _switch_to(next: Weapon) -> void:
	if next == weapon:
		return
	weapon = next
	# The old weapon keeps its own recovery, so switching never waits for it.
	_switch_left = number("switch_s")
	Events.sound_made.emit(&"switch", body.chest())
	switched.emit(weapon)


func _press_reload() -> void:
	var result: Weapon.ReloadPress = weapon.press_reload()
	match result:
		Weapon.ReloadPress.STARTED:
			Events.sound_made.emit(&"reload", body.chest())
		Weapon.ReloadPress.PERFECT:
			Events.sound_made.emit(&"reload_perfect", body.chest())
		Weapon.ReloadPress.MISSED:
			Events.sound_made.emit(&"reload_missed", body.chest())
	reload_pressed.emit(result)


func _handle_fire(delta: float) -> void:
	if _input.is_just_pressed(BUTTONS.FIRE):
		_fire_buffer = number("fire_buffer_s")
		if weapon.rounds == 0 and not weapon.is_reloading():
			Events.sound_made.emit(&"empty", body.chest())
	if _switch_left > 0.0:
		return
	if _handle_alt_fire(delta):
		return
	# Holding only keeps automatic weapons firing, and only a fresh press breaks off a reload.
	var wants: bool = _fire_buffer > 0.0
	if weapon.stat("automatic") > 0.0 and not weapon.is_reloading():
		wants = wants or _input.is_held(BUTTONS.FIRE)
	if wants and weapon.can_fire(false):
		_fire_buffer = 0.0
		_shoot(false)


## Returns whether the alternative fire keeps the weapon busy.
func _handle_alt_fire(delta: float) -> bool:
	var is_held: bool = _input.is_held(BUTTONS.ALT_FIRE)
	if weapon.stat("alt_charge_s") <= 0.0:
		if (
			is_held and weapon.can_fire(true)
			and (not weapon.is_reloading() or _input.is_just_pressed(BUTTONS.ALT_FIRE))
		):
			_shoot(true)
			return true
		return false
	if is_held and weapon.can_fire(true):
		weapon.hold_charge(delta)
		return true
	if weapon.charge >= 1.0 and weapon.can_fire(true):
		_shoot(true)
		return true
	weapon.charge = 0.0
	return false


func _handle_melee(delta: float) -> void:
	if _input.is_just_pressed(BUTTONS.MELEE) and _melee_cooldown <= 0.0:
		_melee_cooldown = number("melee_interval_s")
		_deflect_left = number("deflect_window_s")
		swung.emit()
		_swing()
	if _deflect_left <= 0.0:
		return
	_deflect_left -= delta
	var shots: Projectiles = Projectiles.of(get_tree())
	if shots == null:
		return
	var count: int = shots.deflect(
		body.eye(),
		number("melee_range"),
		aim.point,
		body,
		number("deflect_damage"),
		number("deflect_speed"),
	)
	if count > 0:
		Events.sound_made.emit(&"deflect", body.chest())
		Events.trick_done.emit("Return to sender")

# --- Attacks ---


func _shoot(is_alt: bool) -> void:
	var prefix: String = "alt_" if is_alt else ""
	weapon.spend(is_alt)
	var from: Vector3 = body.eye()
	var forward: Vector3 = from.direction_to(aim.point)
	var hits: Dictionary[Node3D, Damage] = { }
	var muzzle: Vector3 = _muzzle()
	var spread: float = weapon.stat(prefix + "spread_deg")
	spread *= lerpf(1.0, number("aim_spread"), body.aim_share)
	for i: int in int(weapon.stat(prefix + "pellets")):
		var direction: Vector3 = _spread(forward, spread)
		var pierce: int = int(weapon.stat("alt_pierce")) if is_alt else 0
		var end: Vector3 = _trace(from, direction, prefix, pierce, hits)
		Events.shot_traced.emit(muzzle, end, pierce > 0)
		_last_end = end
	var blast_at: Vector3 = Vector3.INF
	if is_alt and weapon.stat("alt_blast_radius") > 0.0:
		blast_at = _last_end - forward * 0.3
	Events.sound_made.emit(StringName(weapon.sound + ("_alt" if is_alt else "")), muzzle)
	# One hit per target, however many pellets it took.
	for target: Node3D in hits:
		Damage.deal(target, hits[target])
	# A shot into the sky does not burst.
	if blast_at.is_finite() and from.distance_to(blast_at) < weapon.stat("range") - 1.0:
		_burst(blast_at)
	if is_alt and weapon.stat("alt_push") > 0.0:
		body.push(-forward * weapon.stat("alt_push"))
	fired.emit(weapon, is_alt)


## The charged shot explodes where it stops.
func _burst(at: Vector3) -> void:
	var tags: Array[String] = ["damage.blast"]
	tags.append_array(_context())
	Blast.go(
		body.get_world_3d(),
		body,
		at,
		weapon.stat("alt_blast_radius"),
		weapon.stat("alt_blast_damage"),
		weapon.stat("alt_blast_push"),
		tags,
	)


## Follows one pellet and adds what it does to [param hits]. Returns where it stopped.
func _trace(
	from: Vector3,
	direction: Vector3,
	prefix: String,
	pierce: int,
	hits: Dictionary[Node3D, Damage],
) -> Vector3:
	var end: Vector3 = from + direction * weapon.stat("range")
	var ignored: Array[RID] = body.ignored_bodies()
	for i: int in pierce + 1:
		var found: Dictionary = _ray(from, end, ignored)
		if found.is_empty():
			return end
		var at: Vector3 = found["position"]
		var target: Node3D = found["collider"]
		var amount: float = weapon.stat(prefix + "damage") * weapon.falloff(from.distance_to(at))
		var push: Vector3 = direction * weapon.stat(prefix + "impulse")
		if not hits.has(target):
			hits[target] = Damage.create(body, 0.0, at, Vector3.ZERO, _shot_tags(pierce > 0))
			if from.distance_to(at) < CLOSE_RANGE:
				hits[target].tags.append("context.close")
		var hit: Damage = hits[target]
		if target is Npc and (target as Npc).is_head(at):
			amount *= weapon.stat("headshot")
			if not hit.has_tag(HEADSHOT):
				hit.tags.append(HEADSHOT)
		hit.amount += amount
		hit.impulse += push
		if Health.of(target) == null:
			Events.surface_hit.emit(at, found["normal"])
			return at
		if i == pierce:
			return at
		ignored.append(found["rid"])
	return end


func _swing() -> void:
	Events.sound_made.emit(&"swing", body.chest())
	var forward: Vector3 = -body.view_basis().z
	var has_hit: bool = false
	for target: Node3D in _targets_within(number("melee_range")):
		var center: Vector3 = target.global_position
		if target is Npc:
			center = (target as Npc).chest()
		var to: Vector3 = body.eye().direction_to(center)
		var angle: float = rad_to_deg(to.angle_to(forward))
		if angle > number("melee_angle_deg") or not _sees(target, center):
			continue
		var mass: float = minf((target as RigidBody3D).mass, SWING_MASS_KG)
		var push: Vector3 = (forward + Vector3.UP * MELEE_LIFT) * mass
		push *= number("melee_push")
		var tags: Array[String] = ["damage.melee"]
		tags.append_array(_context())
		var amount: float = number("melee_damage")
		var prop: Prop = target as Prop
		if prop != null and prop.is_explosive():
			# Kicked barrels go off where they land.
			prop.arm(body)
			amount = 0.0
		Damage.deal(target, Damage.create(body, amount, center, push, tags))
		has_hit = true
	if has_hit:
		Events.sound_made.emit(&"punch", body.chest())


func _on_slammed(at: Vector3, fall: float) -> void:
	var radius: float = body.slam_radius(fall)
	var strength: float = clampf(fall / number("slam_full_fall"), 0.2, 1.0)
	for target: Node3D in _targets_within(radius):
		if Health.of(target) == null:
			continue
		var near: float = 1.0 - 0.6 * at.distance_to(target.global_position) / radius
		var amount: float = number("slam_damage") * strength * maxf(near, 0.2)
		# The body already pushed it.
		var hit: Damage = Damage.create(
			body,
			amount,
			target.global_position,
			Vector3.ZERO,
			["damage.slam"],
		)
		Damage.deal(target, hit)


func _on_knocked(target: RigidBody3D, speed: float) -> void:
	var amount: float = number("knock_damage") * speed
	var tags: Array[String] = ["damage.knock"]
	Damage.deal(target, Damage.create(body, amount, target.global_position, Vector3.ZERO, tags))
	Events.sound_made.emit(&"punch", target.global_position)


## Whatever happens to a yanked person from now on is the player's doing.
func _on_hook_attached(kind: GrappleHook.Kind) -> void:
	var npc: Npc = body.hook.yanked() as Npc
	if kind == GrappleHook.Kind.YANK and npc != null:
		npc.launch(body)
		Events.trick_done.emit("Come here")

# --- Being hurt, and hurting ---


func _ignores(_hit: Damage) -> bool:
	if body.is_invulnerable():
		Events.trick_done.emit("Not today")
		return true
	return Cheats.god_mode or Cheats.noclip


func _on_damaged(hit: Damage) -> void:
	_since_hurt = 0.0
	body.camera.shake(clampf(hit.amount / 25.0, 0.2, 1.0))
	Events.sound_made.emit(&"hurt", body.chest())


func _on_anything_damaged(victim: Health, hit: Damage) -> void:
	if victim == health or not hit.is_by_player():
		return
	var is_headshot: bool = hit.has_tag(HEADSHOT)
	Events.sound_made.emit(&"headshot" if is_headshot else &"hit", body.chest())
	hit_landed.emit(victim.is_dead(), is_headshot)


func _on_anything_killed(victim: Health, hit: Damage) -> void:
	if victim == health or not hit.is_by_player() or not Tags.any_match(victim.tags, "npc"):
		return
	body.slow_motion.add_kill()
	# Killing keeps you moving.
	body.dash_charge = minf(body.dash_charge + number("kill_dash"), body.values.dash_charges)
	Events.sound_made.emit(&"splat", hit.position)

# --- Helpers ---


func _find_aim(reach: float) -> Aim:
	var found: Aim = Aim.new()
	var forward: Vector3 = -body.view_basis().z
	var origin: Vector3 = body.view_origin()
	# In third person, ignore what is between the camera and the player.
	origin += forward * maxf((body.eye() - origin).dot(forward), 0.0)
	found.point = origin + forward * reach
	var hit: Dictionary = _ray(origin, found.point, body.ignored_bodies())
	if not hit.is_empty():
		found.point = hit["position"]
		found.target = Health.of(hit["collider"] as Node3D)
	if found.target == null and assist.bends(_numbers):
		found.point = assist.point
		found.target = assist.target.health
		found.is_assisted = true
	if body.third_person:
		var past: Vector3 = found.point + body.eye().direction_to(found.point) * 0.05
		var blocker: Dictionary = _ray(body.eye(), past, body.ignored_bodies())
		if not blocker.is_empty():
			var at: Vector3 = blocker["position"]
			found.is_blocked = at.distance_to(found.point) > 0.5
			found.stop = at
			if found.is_blocked:
				found.target = Health.of(blocker["collider"] as Node3D)
	return found


func _shot_tags(is_piercing: bool) -> Array[String]:
	var tags: Array[String] = weapon.tags.duplicate()
	if is_piercing:
		tags.append("effect.pierce")
	tags.append_array(_context())
	return tags


## What the player was doing. Only the combo reads this.
func _context() -> Array[String]:
	if body.vehicle != null:
		return ["context.ride"]
	if body.state == PlayerBody.State.SLIDE:
		return ["context.slide"]
	return [] if body.grounded else ["context.air"]


func _targets_within(radius: float) -> Array[Node3D]:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = radius
	query.shape = sphere
	query.transform.origin = body.global_position + Vector3.UP * MELEE_HEIGHT
	query.exclude = body.ignored_bodies()
	var found: Array[Node3D] = []
	for hit: Dictionary in body.get_world_3d().direct_space_state.intersect_shape(query, 64):
		if hit["collider"] is RigidBody3D and hit["collider"] not in found:
			found.append(hit["collider"])
	return found


func _sees(target: Node3D, at: Vector3) -> bool:
	var hit: Dictionary = _ray(body.eye(), at, body.ignored_bodies())
	return hit.is_empty() or hit["collider"] == target or hit["collider"] is RigidBody3D


func _away(target: Node3D) -> Vector3:
	var out: Vector3 = target.global_position - body.global_position
	out.y = 0.0
	return out.normalized()


func _spread(forward: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return forward
	# The square root spreads pellets evenly over the circle.
	var angle: float = deg_to_rad(degrees) * sqrt(_random.randf())
	var side: Vector3 = forward.cross(Vector3.UP if absf(forward.y) < 0.99 else Vector3.RIGHT)
	side = side.normalized().rotated(forward, _random.randf() * TAU)
	return forward.rotated(side, angle)


func _muzzle() -> Vector3:
	var view: WeaponView = body.get_node_or_null("Weapon") as WeaponView
	return body.eye() if view == null else view.muzzle()


func _ray(from: Vector3, to: Vector3, ignored: Array[RID]) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = ignored
	return body.get_world_3d().direct_space_state.intersect_ray(query)
