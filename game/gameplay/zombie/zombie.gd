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
## Emitted once, when the zombie comes within ARRIVE_DISTANCE of its target.
signal arrived_at_target

## The brief's arrival radius: within 1.0 m of the target counts as arrived.
const ARRIVE_DISTANCE := 1.0
## Gravity keeps the body on the floor: the baked navmesh sits above the floor (the baker
## rounds the surface up to whole cells), so steering reads the path in x and z only.
const GRAVITY := 9.8

## The node the zombie chases; the spawner injects the nearest living player.
var target: Node3D
## The tier speed in m/s, drawn from the round's speed roll in setup().
var speed := 0.0
## The melee check and cooldown for this zombie; built in _init with the zombie as attacker.
var melee: ZombieMelee

var _arrived := false

@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _init() -> void:
	melee = ZombieMelee.new(self)


# Draws the round's speed roll, falls into its tier and takes that tier's speed. An unknown
# tier would make RoundScaling.tier_speed() return a silent 0.0, so the call site guards it.
func setup(round_number: int, rng: RandomNumberGenerator) -> void:
	var tier := RoundScaling.tier_for_roll(RoundScaling.speed_roll(round_number, rng))
	speed = RoundScaling.tier_speed(tier)
	if speed <= 0.0:
		push_error("Zombie: tier '%s' has no speed; falling back to walk" % tier)
		speed = RoundScaling.tier_speed(&"walk")


func _physics_process(delta: float) -> void:
	melee.tick(delta)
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
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	# The agent reads its velocity to predict and steer around neighbours.
	_agent.velocity = velocity
	move_and_slide()
	if global_position.distance_to(target.global_position) <= ARRIVE_DISTANCE:
		_arrived = true
		arrived_at_target.emit()
