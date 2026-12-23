# The zombie's melee attack from docs/design/numbers.md: 50 damage to a living target within
# a 1.6 m reach and a 60° yaw cone, at most one swing per 1.0 s. The cooldown is per zombie —
# the plan's ruling (ledger F1): two zombies flanking one target may each land a hit on the
# same frame, and no global serialization exists.
class_name ZombieMelee
extends RefCounted

## Damage per landed swing.
const DAMAGE := 50
## The reach in metres.
const RANGE := 1.6
## The full width of the yaw cone: each side is half of this around the zombie's forward.
const CONE_DEGREES := 60.0
## One swing per animation cycle: the shortest gap between two landed hits.
const COOLDOWN := 1.0

## The attacking zombie: can_attack() reads its position, forward and target.
var _zombie: Zombie
## Seconds until the next swing is allowed; tick() counts it down each physics step.
var _cooldown := 0.0


func _init(zombie: Zombie) -> void:
	_zombie = zombie


## Counts the cooldown down by one physics step.
func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)


## True when a swing may land: the cooldown has elapsed, the target is alive (a target whose
## is_downed() reports true is skipped), lies within RANGE and the yaw cone. The cone is a
## YAW cone (numbers.md: "60° yaw cone"): judged on the horizontal plane, because the rig's
## origin rides at hip height while the zombie's rides at its feet -- a 3D bearing would
## tilt every ground zombie's cone off a standing player and no swing could ever land.
func can_attack() -> bool:
	if _cooldown > 0.0:
		return false
	var target := _zombie.target
	if not is_instance_valid(target):
		return false
	if target.has_method(&"is_downed") and target.is_downed():
		return false
	var to_target: Vector3 = target.global_position - _zombie.global_position
	if to_target.length() > RANGE:
		return false
	var flat := Vector3(to_target.x, 0.0, to_target.z)
	if flat.length_squared() < 0.000001:
		return false
	var forward: Vector3 = -_zombie.global_transform.basis.z
	return forward.dot(flat.normalized()) >= cos(deg_to_rad(CONE_DEGREES / 2.0))


## Records a landed swing: can_attack() stays false for one full cooldown.
func swing() -> void:
	_cooldown = COOLDOWN
