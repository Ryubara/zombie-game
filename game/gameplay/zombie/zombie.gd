# The chasing agent of docs/design/numbers.md: it walks the navmesh to its target at the tier
# speed drawn in setup(), steered by the physics engine's crowd avoidance (never a flocking
# script of our own), and melees what it reaches with ZombieMelee. The spawner (issue #7)
# instantiates zombie.tscn and calls setup(); the tests instantiate it directly against a
# stub target.
class_name Zombie
extends CharacterBody3D

## Emitted once per landed swing, with the target and the damage; the HUD (issue #9) consumes
## it for hit feedback.
signal hit_landed(target: Node3D, damage: int)
## Emitted once per registered hit, with the damage and whether the struck limb was the head;
## the HUD (issue #9) consumes it for hit feedback.
signal hit_registered(damage: int, headshot: bool)
## Emitted once, when the zombie's health drops to zero; the body is queued for free right after.
signal died
## Emitted once, when the zombie comes within ARRIVE_DISTANCE of its target.
signal arrived_at_target
## Emitted once, when the stuck rule despawns the zombie; the spawner (issue #7) answers it
## with a fresh zombie.
signal respawn_requested(zombie: Node)

## The brief's arrival radius: within 1.0 m of the target counts as arrived.
const ARRIVE_DISTANCE := 1.0
## Gravity keeps the body on the floor: the baked navmesh sits above the floor (the baker
## rounds the surface up to whole cells), so steering reads the path in x and z only.
const GRAVITY := 9.8
## The hit-feedback convention: the headshot flag of hit_registered is true exactly when the
## struck limb is this one.
const HEAD_LIMB := &"head"
## A registered hit slows the zombie for this many seconds...
const STAGGER_SECONDS := 0.4
## ...to this fraction of its tier speed. Hits register through the stagger (no stun-lock).
const STAGGER_SPEED_FACTOR := 0.5
## The stuck rule's progress floor: a position change under this many metres over
## STUCK_SECONDS counts as no progress.
const STUCK_MIN_PROGRESS := 0.1
## The stuck rule's window: five seconds of no progress despawns the zombie.
const STUCK_SECONDS := 5.0

## The node the zombie chases; the spawner injects the nearest living player.
var target: Node3D
## The health for the spawn's round, drawn from RoundScaling in setup().
var health := 0
## The tier speed in m/s, drawn from the round's speed roll in setup().
var speed := 0.0
## The melee check and cooldown for this zombie; built in _init with the zombie as attacker.
var melee: ZombieMelee

var _arrived := false
## Seconds of stagger left; above zero the zombie moves at half speed.
var _stagger := 0.0
## The stuck watch: the position progress is measured from and the seconds the zombie has
## stayed within STUCK_MIN_PROGRESS of it. Real progress restarts it; the melee reach,
## arrival and death cancel it.
var _stuck_from := Vector3.INF
var _stuck_seconds := 0.0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _init() -> void:
	melee = ZombieMelee.new(self)
	# The rig's damage entry (issue #12) watches this group: it connects every member's
	# landed swing and routes the hits aimed at itself to its health state.
	add_to_group(&"zombies")


# Draws the round's speed roll, falls into its tier and takes that tier's speed. An unknown
# tier would make RoundScaling.tier_speed() return a silent 0.0, so the call site guards it.
func setup(round_number: int, rng: RandomNumberGenerator) -> void:
	health = RoundScaling.health_for_round(round_number)
	var tier := RoundScaling.tier_for_roll(RoundScaling.speed_roll(round_number, rng))
	speed = RoundScaling.tier_speed(tier)
	if speed <= 0.0:
		push_error("Zombie: tier '%s' has no speed; falling back to walk" % tier)
		speed = RoundScaling.tier_speed(&"walk")


# Applies one landed hit: chips the health drawn from the round, emits hit_registered (the
# headshot flag is the limb == HEAD_LIMB convention) and staggers the zombie. Health at or
# below zero emits died once and queues the body for free; queue_free is deferred, so the
# health guard is what keeps a hit on the falling body from emitting died a second time.
func take_hit(damage: int, limb: StringName) -> void:
	if health <= 0:
		return
	health -= damage
	hit_registered.emit(damage, limb == HEAD_LIMB)
	if health <= 0:
		died.emit()
		queue_free()
		return
	_stagger = STAGGER_SECONDS


func _physics_process(delta: float) -> void:
	melee.tick(delta)
	# The stagger counts down through everything, including a chase that has not started yet;
	# it only ever scales the speed, never gates a hit.
	_stagger = maxf(0.0, _stagger - delta)
	# A freed target must not be dereferenced: is_instance_valid covers both null and freed.
	if not is_instance_valid(target):
		return
	if melee.can_attack():
		hit_landed.emit(target, ZombieMelee.DAMAGE)
		melee.swing()
	if _arrived:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	_agent.target_position = target.global_position
	# The agent steers along its path; once the path is finished (or not yet computed) the
	# zombie walks the straight line to the target, which stands on the same floor.
	var next_point := target.global_position
	if not _agent.is_navigation_finished():
		next_point = _agent.get_next_path_position()
	var direction := global_position.direction_to(next_point)
	var step_speed := speed * STAGGER_SPEED_FACTOR if _stagger > 0.0 else speed
	velocity.x = direction.x * step_speed
	velocity.z = direction.z * step_speed
	# The agent reads its velocity to predict and steer around neighbours.
	_agent.velocity = velocity
	move_and_slide()
	if global_position.distance_to(target.global_position) <= ARRIVE_DISTANCE:
		_arrived = true
		arrived_at_target.emit()
	else:
		_watch_stuck(delta)


# The stuck rule's watch: a zombie with no path progress toward a target outside the melee
# reach — under STUCK_MIN_PROGRESS metres over STUCK_SECONDS — despawns and asks for a
# respawn. This is the recovery for a zombie wedged in geometry: it despawns cleanly instead
# of grinding forever. Progress restarts the clock; standing inside the reach to swing and
# being queued for free cancel it, so a despawning zombie never leaves a half-applied
# attack behind.
func _watch_stuck(delta: float) -> void:
	# A body already queued for free by take_hit() must not start a respawn race in the gap
	# before it leaves the tree: the dead do not ask for a respawn.
	if health <= 0:
		return
	if global_position.distance_to(target.global_position) <= ZombieMelee.RANGE:
		_restart_stuck_watch()
		return
	if global_position.distance_to(_stuck_from) >= STUCK_MIN_PROGRESS:
		_restart_stuck_watch()
		return
	_stuck_seconds += delta
	if _stuck_seconds >= STUCK_SECONDS:
		respawn_requested.emit(self)
		queue_free()


func _restart_stuck_watch() -> void:
	_stuck_from = global_position
	_stuck_seconds = 0.0
