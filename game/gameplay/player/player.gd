class_name Player
extends CharacterBody3D
## The player rig: a capsule body in the main scene, carried by the physics engine and followed
## by its own `PlayerCamera` (a PhantomCamera3D the host prefers over the menu's ViewCamera).
## The controller's states -- movement, combat, interact -- grow on this skeleton one issue at a
## time (docs/design/controller.md); every constant below is a pinned figure from
## docs/design/numbers.md or the controller plan, used verbatim.

## Walk speed in metres per second.
const WALK_SPEED := 4.0
## Sprint speed in metres per second (about 1.6x the walk).
const SPRINT_SPEED := 6.4
## Seconds of sprint the budget holds before the player drops to walk.
const SPRINT_BUDGET := 5.0
## How fast the budget recharges after the sprint is released, as a multiple of the drain.
const SPRINT_RECHARGE_RATE := 1.0
## Seconds of reduced accuracy after releasing a sprint (the sprint-out tax).
const SPRINT_OUT_TAX := 0.25
## Spread added per shot fired past the first-shot contract, in degrees.
const SPREAD_PER_SHOT_DEG := 0.4
## Spread recovered per second while the player is settled, in degrees.
const SPREAD_RECOVERY_DEG_PER_SEC := 2.0
## The factor on the weapon's base reload time when the magazine was empty (vs tactical).
const RELOAD_EMPTY_FACTOR := 1.4
## Seconds from the start of a reload the player may cancel it.
const RELOAD_CANCEL_WINDOW := 0.3
## Move-speed factor while aiming down sights.
const ADS_MOVE_FACTOR := 0.6
## Spread factor while aiming down sights: ADS reads the shot cone at a quarter of the hip
## spread of the same state.
const ADS_SPREAD_FACTOR := 0.25
## The camera's field of view at rest, in degrees.
const BASE_FOV := 60.0
## The camera's field of view while aiming down sights, in degrees.
const ADS_FOV := 48.0
## Seconds the camera fov takes to tween between the base fov and the ADS fov.
const ADS_FOV_TWEEN_SEC := 0.15
## Seconds a common interact hold takes (ammo pickup, boarding a window).
const INTERACT_HOLD_COMMON := 0.4
## Seconds a priced interact hold takes (wall buy, door): the confirm prevents losing
## currency by accident.
const INTERACT_HOLD_PRICED := 0.5
## Seconds a revive hold takes: the long, cancellable-by-damage tension device.
const INTERACT_HOLD_REVIVE := 1.5
## The player's health at full: the base every run starts and regens back to.
const MAX_HEALTH := 100.0
## Seconds without damage before health starts regenerating; every hit resets the delay.
const REGEN_DELAY := 4.0
## Health regenerated per second once the delay has passed, up to the maximum.
const REGEN_RATE := 50.0
## The speed the downed body crawls at, in metres per second.
const CRAWL_SPEED := 1.0
## Seconds the solo self-revive hold takes: once per run, then a down is death.
const SELF_REVIVE_HOLD := 3.0
## The group the damage entry watches: every Zombie joins it in its `_init`, and the rig
## connects each member's landed swing as it appears (issue #12).
const ZOMBIE_GROUP := &"zombies"
## The group the interact scan watches: every BoardedWindow joins it in its `_init` (the
## map marker convention, as with the zombies group), so the interact press can find the
## window it would repair.
const BOARDED_WINDOW_GROUP := &"boarded_windows"
## The flat reach (in metres) from the body to a boarded window the interact key starts a
## repair on: controller.md pins the hold durations but no reach, so this is a ledgered
## figure — one body-length off the window's wall line, the same reach the map tests use
## for a door mouth.
const BOARD_REPAIR_REACH_M := 2.5
## The largest physics delta one step accepts: the non-negative floor is the wiring contract
## (a negative delta would grow the sprint budget, issue #12), the cap drops a hitch spike.
const MAX_DELTA := 0.1
## The deadzone on the move stick before the body walks (the touch stick carries its own).
const MOVE_DEADZONE := 0.2
## The look source's sensitivity: degrees of view per pixel of mouse motion (issue #12;
## tuned later by playtest feel, not a pinned design figure).
const LOOK_SENSITIVITY_DEG_PER_PIX := 0.2
## How far the rig camera's pitch may turn from level, in degrees.
const PITCH_LIMIT_DEG := 85.0

## Whether the player aims down sights now: the input layer holds and releases it. Setting it
## propagates to the movement state (the slowed walk) and tweens the camera lens fov between the
## pinned base and ADS fovs.
var is_aiming := false:
	set(value):
		if value == is_aiming:
			return
		is_aiming = value
		movement.is_aiming = value
		_tween_fov()

## The fov tween in flight, replaced on every aim change. Public so a test can wait on its
## completion (`is_running()`) instead of guessing a frame count: the tween advances by wall
## time, so any fixed frame count lands mid-tween at frame rates other than 60.
var fov_tween: Tween

## The body this script drives; later systems reach the player through it.
@onready var body: CharacterBody3D = self

## The movement state -- walk, sprint and the sprint budget -- this rig grows first.
@onready var movement := PlayerMovement.new(self)
## The combat state -- hip spread, the sprint-out tax and the deterministic recoil read.
@onready var combat := PlayerCombat.new(self, movement)
## The interact state -- the timed holds, the priced confirm and their cancels.
@onready var interact := PlayerInteract.new(self, movement)
## The health state -- base health, the delayed regen and the downed state -- built last: it
## drives the movement, combat and interact states it gates.
@onready var health := PlayerHealth.new(movement, combat, interact)
## The rig camera the host follows: its lens fov tweens with the aim.
@onready var player_camera: PhantomCamera3D = get_node_or_null("PlayerCamera")


func _ready() -> void:
	# The damage entry: connect the zombies already in the tree, and watch for the ones the
	# spawner (issue #7) adds later.
	get_tree().node_added.connect(_watch_node)
	for node in get_tree().get_nodes_in_group(ZOMBIE_GROUP):
		_watch_zombie(node)
	# A completed board-repair hold places its board through the window in reach (the
	# economy pays from the window's own signal, wired by the round runner).
	interact.interact_completed.connect(_on_interact_completed)


## Tweens the rig camera's lens fov to the ADS or the base fov over the pinned tween time.
func _tween_fov() -> void:
	var lens = null
	if player_camera != null:
		lens = player_camera.camera_3d_resource
	if lens == null:
		return
	if fov_tween != null and fov_tween.is_valid():
		fov_tween.kill()
	var target := ADS_FOV if is_aiming else BASE_FOV
	fov_tween = create_tween()
	fov_tween.tween_property(lens, "fov", target, ADS_FOV_TWEEN_SEC)


func _physics_process(delta: float) -> void:
	_step(delta)


## One full step: the input read sets the states, the movement step moves the body, then the
## combat, interact and health ticks run on the same clamped, non-negative delta (issue #12:
## a negative delta would grow the sprint budget). The clamp lives here, at the step boundary,
## so a hand-driven step is clamped like the engine's; the split also lets a test drive it.
func _step(delta: float) -> void:
	var step := clampf(delta, 0.0, MAX_DELTA)
	_read_input()
	movement.move_direction(_move_direction(), step)
	combat.tick(step)
	interact.tick(step)
	health.tick(step)


## The input layer's per-frame read: each state setter gets the action's state, assigned and
## never read back -- the sprint hold in particular does not round-trip through its getter
## while the budget is exhausted (issue #12 carry (a)).
func _read_input() -> void:
	movement.is_sprinting = Input.is_action_pressed(&"sprint")
	is_aiming = Input.is_action_pressed(&"aim")
	if Input.is_action_just_pressed(&"fire"):
		combat.fire()
	if Input.is_action_just_pressed(&"reload"):
		# A press while a reload runs cancels it inside the pinned window (the window itself
		# is the state's to judge).
		if combat.is_reloading:
			combat.cancel_reload()
		else:
			combat.reload()
	if Input.is_action_just_pressed(&"interact"):
		if health.is_downed:
			health.begin_self_revive()
		elif _boarded_window_in_reach() != null:
			# The common hold's second telling (controller.md: "Pick up ammo, board a
			# window"): the repair places a board on completion.
			interact.begin_interact(&"board_repair", INTERACT_HOLD_COMMON, 0)
		else:
			interact.begin_interact(&"common", INTERACT_HOLD_COMMON, 0)


## The move input in the body's yaw space: the stick vector (x right, y forward) rides the
## player's basis, the body's forward being its -Z.
func _move_direction() -> Vector3:
	var stick := Input.get_vector(
		&"move_left", &"move_right", &"move_back", &"move_forward", MOVE_DEADZONE
	)
	return global_basis * Vector3(stick.x, 0.0, -stick.y)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		turn_look(Vector2(motion.relative.x, motion.relative.y) * LOOK_SENSITIVITY_DEG_PER_PIX)


## The look source (issue #12, carried through #28): the degrees convention is x right, y
## down -- the touch layer's own `look_turned` convention, so it can drive this path
## unchanged. Yaw turns the body and the PlayerCamera node to the same world yaw; pitch
## turns the node, clamped at the pitch limit. Both turns land on the node on purpose:
## the GLUED follow copies the target's position only and the node is top-level, so the
## body's rotation never reaches the camera node or the view it draws (issue #28). The
## lens fov is never touched here: player.gd's aim tween owns it.
func turn_look(degrees: Vector2) -> void:
	rotate_y(-deg_to_rad(degrees.x))
	if player_camera == null:
		return
	var pitch := player_camera.rotation.x - deg_to_rad(degrees.y)
	# One world rotation for the view, YXZ: the body's yaw about the world up, then the
	# clamped pitch -- no roll, because the yaw never rides the pitched basis.
	player_camera.global_rotation = Vector3(
		clampf(pitch, -deg_to_rad(PITCH_LIMIT_DEG), deg_to_rad(PITCH_LIMIT_DEG)), rotation.y, 0.0
	)


## The rig's damage entry (issue #12): a landed zombie swing aimed at the player chips the
## health state, which refuses damage while the player is downed.
func take_damage(amount: float) -> void:
	health.damage(amount)


## The closest boarded window within BOARD_REPAIR_REACH_M that still has a board to place,
## null when none is in reach or every window in reach stands full. The window markers carry
## no class_name (the marker convention), so the scan reads them duck-typed, as the door
## economy reads the doors.
func _boarded_window_in_reach() -> Node3D:
	var best: Node3D = null
	var best_distance := BOARD_REPAIR_REACH_M
	for node in get_tree().get_nodes_in_group(BOARDED_WINDOW_GROUP):
		var window := node as Node3D
		if window == null:
			continue
		if int(window.get(&"boards")) >= int(window.get(&"boards_max")):
			continue
		var offset: Vector3 = window.global_position - global_position
		var distance := Vector2(offset.x, offset.z).length()
		if distance <= best_distance:
			best_distance = distance
			best = window
	return best


## A completed board-repair hold places one board on the closest repairable boarded window
## in reach: movement is blocked while the hold runs, so the window that started the hold
## is the window that finishes it. The window announces the board through its own
## `board_placed` signal; the round runner pays the table's board row from there.
func _on_interact_completed(action: StringName, _cost: int) -> void:
	if action != &"board_repair":
		return
	var window := _boarded_window_in_reach()
	if window != null:
		window.call(&"place_board")


## Whether the horde's targeting must skip the rig now: downed players are ignored (the
## settled design, numbers.md targeting), which is how `ZombieMelee.can_attack` reads it.
func is_downed() -> bool:
	return health.is_downed


func _watch_node(node: Node) -> void:
	if node.is_in_group(ZOMBIE_GROUP):
		_watch_zombie(node)


func _watch_zombie(node: Node) -> void:
	var zombie := node as Zombie
	if zombie != null and not zombie.hit_landed.is_connected(_on_zombie_hit):
		zombie.hit_landed.connect(_on_zombie_hit)


func _on_zombie_hit(target: Node3D, damage: int) -> void:
	if target == self:
		take_damage(float(damage))
