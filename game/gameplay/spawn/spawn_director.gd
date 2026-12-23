class_name SpawnDirector
extends Node
## The round spawn director of docs/design/numbers.md (Spawning) and docs/design/map.md
## (Spawns): the alive cap, the per-round count curve and the spawn-delay decay as pure
## statics; the round lifecycle and the spawn-point rules on the node. Pinned figures live
## here verbatim — the numbers page is their source. Spawn points are the scene's tagged
## SpawnVolume nodes whose gate is open: a DoorMarker gate opens when the economy (#8)
## buys the door through open_door, while a BoardedWindow gate is open from run start —
## the window route needs no purchase (docs/design/map.md, Spawns; the maintainer's
## session-9 ruling on #33: "zombies only enter where a window or board exists").
## EmergencyRoute tags and escape gaps are never spawn points (coordinator ruling on #14,
## 2026-12-23: they are exit-only). A candidate is refused inside the player's line of
## sight (view cone plus an unobstructed ray) or inside a camp loop.

## Emitted once, when the round's pool is empty and the field is empty: the round is over.
signal round_complete(round_number: int)
## Emitted once per landed spawn, with the zombie the director configured and placed.
signal zombie_spawned(zombie: Zombie)

## The simultaneously-alive cap: 24 solo, +6 per extra player.
const ALIVE_CAP_BASE := 24
## The cap's step per extra player.
const ALIVE_CAP_PER_EXTRA_PLAYER := 6
## The spawn delay at round 1, in seconds.
const DELAY_ROUND_ONE := 2.0
## The delay's decay per round: each round multiplies the previous round's delay.
const DELAY_DECAY := 0.95
## The delay's floor, in seconds.
const DELAY_FLOOR := 0.08
## The base pool's ramp in rounds 1–4: ×0.2/0.4/0.6/0.8.
const RAMP_FACTORS := [0.2, 0.4, 0.6, 0.8]
## The growth curve's coefficient: the page's solo anchors are exactly 24 + 0.09 × round²
## (33 at round 10, 60 at 20, 105 at 30), so the per-player curve scales that shape by the
## base pool: floor(base × (1 + 0.09 × round² / 24)). Rounds 5–9 carry the same curve — the
## page pins no figure there (this lane's reading, in the plan's decisions); it hits every
## anchor and stays monotone from the round-4 ramp value.
const GROWTH_COEFFICIENT := 0.09
## The growth curve's anchor: the base pool the page's anchors are measured against.
const GROWTH_ANCHOR := 24.0
## The zombie scene this director instantiates and sets up (the zombie lane, #15, owns it).
const ZOMBIE_SCENE := preload("res://gameplay/zombie/zombie.tscn")
## The first map's marker collectors: tagged spawn volumes are found by their script here.
const MARKERS := preload("res://world/first_map/map_markers.gd")
## The sight ray's tolerance at the target: a hit at the point itself is not an obstruction.
const SIGHT_EPSILON_M := 0.05

## The player the zombies chase and the director reads (the zone and the view cone, #7's
## rules); injected before start_round.
var player: Node3D
## The scene root the tagged markers (spawn volumes, camp points) are collected from.
var map_root: Node3D
## The players in this run: the alive cap and the count curve scale by it (lane #8 sets it).
var player_count := 1
## The director's random source: spawn picks and the zombie's speed roll draw from it.
var rng := RandomNumberGenerator.new()
## Whether every landed spawn prints its line: the headless proof reads the run's log.
var log_spawns := false
## Every spawn the round landed, as {position, volume} Dictionaries; reset at start_round.
var spawn_events: Array[Dictionary] = []
## Every refused candidate this round, as {position, volume, reason} Dictionaries; reset
## at start_round. The refusal is the rule's proof: the point never became a spawn.
var spawn_refusals: Array[Dictionary] = []

## The round the director runs; 0 before the first start_round.
var round_number: int:
	get:
		return _round_number

## The zombies on the field right now.
var alive_count: int:
	get:
		return _alive

## The reserve pool: the round's count minus what has spawned.
var pool_remaining: int:
	get:
		return _pool

## The round the director runs; 0 before the first start_round.
var _round_number := 0
## The reserve pool: the round's count minus what has spawned.
var _pool := 0
## The zombies on the field right now.
var _alive := 0
## Seconds until the next spawn attempt (the round's delay, armed at start_round).
var _delay_left := 0.0
## The round's spawns landed so far: the log's index counts up, never the field's regress.
var _spawned_this_round := 0
## Whether a round is running.
var _running := false
## The field's zombies, in spawn order.
var _zombies: Array[Zombie] = []
## The doors the economy (#8) has opened: a zone opens when its door opens.
var _open_doors: Array[Node] = []
## The camp loops' footprints, measured once per round from the tagged camp points.
var _camp_boxes: Array[AABB] = []
## Whether the missing-camera warning already fired (once per director).
var _warned_no_camera := false


## The simultaneously-alive cap for `players`: 24 + 6 × (players − 1).
static func alive_cap_for_players(players: int) -> int:
	return ALIVE_CAP_BASE + ALIVE_CAP_PER_EXTRA_PLAYER * (players - 1)


## The round's zombie count: the base pool ramped ×0.2/0.4/0.6/0.8 in rounds 1–4, the
## growth curve from round 5 on, always floored. A round under 1 is a caller error: it
## pushes and yields 0.
static func count_for_round(for_round: int, for_players: int = 1) -> int:
	if for_round < 1:
		push_error("SpawnDirector.count_for_round: round %d is under 1" % for_round)
		return 0
	var base := alive_cap_for_players(for_players)
	if for_round <= RAMP_FACTORS.size():
		return floori(base * RAMP_FACTORS[for_round - 1])
	return floori(base * (1.0 + GROWTH_COEFFICIENT * for_round * for_round / GROWTH_ANCHOR))


## The round's spawn delay in seconds: 2 × 0.95^(round − 1), floored at 0.08 s. The floor
## bites at round 64, where the curve falls to ≈0.079 s.
static func spawn_delay_for_round(for_round: int) -> float:
	return maxf(DELAY_FLOOR, DELAY_ROUND_ONE * pow(DELAY_DECAY, for_round - 1))


## Marks a door open: the spawn volumes it gates become candidates. The economy (#8) calls
## this when a door is bought; the zone stays shut until then.
func open_door(door: Node3D) -> void:
	if not _open_doors.has(door):
		_open_doors.append(door)


## Starts the round: fills the pool with the round's count and arms the delay. A round
## under 1 is a caller error (it pushes and ignores); a second start while one runs is
## ignored with a warning — the running round keeps its state.
func start_round(starting_round: int) -> void:
	if _running:
		push_warning(
			(
				"SpawnDirector.start_round: round %d ignored, round %d is running"
				% [starting_round, _round_number]
			)
		)
		return
	if starting_round < 1:
		push_error("SpawnDirector.start_round: round %d is under 1" % starting_round)
		return
	_round_number = starting_round
	_pool = count_for_round(_round_number, player_count)
	_delay_left = spawn_delay_for_round(_round_number)
	_running = true
	spawn_events.clear()
	spawn_refusals.clear()
	_spawned_this_round = 0
	_measure_camps()


## The director's clock: counts the delay down and spawns at the cadence while the pool
## holds and the field stays under the cap. _process delegates here; tests drive it with
## the node's processing stopped, so the pool accounting is frame-independent.
##
## Two debts behave differently on purpose. A refusal break clamps the debt to zero: the
## next tick retries at one tick's distance, and a stare that refuses for a minute never
## spends its streak in the first legal frame. The cap's debt is held: while the field
## sits at the cap the timer keeps counting down, so a slot a kill frees pulls the next
## zombie of the pool at once — "a kill pulls the next" is the page's rule.
func tick(delta: float) -> void:
	if not _running:
		return
	_delay_left -= delta
	var cap := alive_cap_for_players(player_count)
	while _pool > 0 and _alive < cap and _delay_left <= 0.0:
		if not _try_spawn():
			_delay_left = maxf(_delay_left, 0.0)
			break
		_delay_left += spawn_delay_for_round(_round_number)
	_complete_if_done()


func _process(delta: float) -> void:
	tick(delta)


## Spawns one zombie of the pool, if a legal candidate point exists. The candidates are
## walked in shuffled order — the player's zone first — and a candidate whose sampled
## point sits in line of sight or in a camp loop is refused and logged; the next tick
## retries with fresh samples. Returns false (and keeps the pool) when none is legal yet.
func _try_spawn() -> bool:
	var camera := _current_camera()
	if camera == null and not _warned_no_camera:
		_warned_no_camera = true
		push_warning(
			"SpawnDirector: no current camera; the view-cone rule cannot read a sight line"
		)
	for volume in _candidates():
		var point := _sample_point(volume)
		var reason := _refusal_for(point, camera)
		if reason != "":
			spawn_refusals.append({"position": point, "volume": str(volume.name), "reason": reason})
			continue
		_spawn_zombie(volume, point)
		return true
	return false


## The candidate volumes: the tagged spawn volumes under map_root whose gate is open —
## a bought door or the always-open boarded window — the player's zone first when it
## holds any, shuffled for the draw.
func _candidates() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if map_root == null:
		push_error("SpawnDirector: map_root is not set; no spawn volume can be found")
		return found
	for node in MARKERS.spawn_volumes(map_root):
		var volume := node as Node3D
		var gate: Node = volume.get_node_or_null(volume.get(&"gates_to"))
		if gate != null and _gate_is_open(gate):
			found.append(volume)
	if is_instance_valid(player):
		var zone: Array[Node3D] = []
		for volume in found:
			if _volume_in_players_zone(volume):
				zone.append(volume)
		if not zone.is_empty():
			found = zone
	for i in range(found.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped := found[i]
		found[i] = found[j]
		found[j] = swapped
	return found


## Whether a volume's gate is open: a boarded window's route is open from run start (the
## dead enter where a window or board exists — docs/design/map.md, Doors; no purchase
## gates it), a door's zone opens only when the economy buys it.
func _gate_is_open(gate: Node) -> bool:
	return _open_doors.has(gate) or MARKERS.is_boarded_window(gate)


## Whether the volume's gate opens to the room that holds the player: the player's
## zone (docs/design/map.md, Spawns: volumes are chosen within the player's zone). The
## gate is a DoorMarker or a BoardedWindow; both name their room through `opens_to`.
func _volume_in_players_zone(volume: Node3D) -> bool:
	var gate: Node = volume.get_node_or_null(volume.get(&"gates_to"))
	if gate == null:
		return false
	var room: Node = gate.get_node_or_null(gate.get(&"opens_to"))
	if room == null or not (room is Node3D):
		return false
	var aabb := _room_floor_aabb(room as Node3D)
	if aabb.size == Vector3.ZERO:
		return false
	var point: Vector3 = player.global_position
	return (
		point.x >= aabb.position.x
		and point.x <= aabb.end.x
		and point.z >= aabb.position.z
		and point.z <= aabb.end.z
	)


## The refusal reason for a sampled point, "" when the point is legal: the camp loop
## first (the point never leaves the room), then the line of sight.
func _refusal_for(point: Vector3, camera: Camera3D) -> String:
	if _point_in_camp_loop(point):
		return "camp-loop"
	if (
		camera != null
		and _in_view_cone(point, camera)
		and not _line_is_blocked(camera.global_position, point)
	):
		return "view-cone"
	return ""


## The camp loops' footprints: every tagged camp point's room floor, measured once per
## round. A camp whose room has no measurable floor is a scene error: it pushes and is
## left unenforced rather than guessed at.
func _measure_camps() -> void:
	_camp_boxes.clear()
	if map_root == null:
		return
	for camp in MARKERS.camp_points(map_root):
		var room: Node = camp.get_parent()
		var aabb := _room_floor_aabb(room as Node3D)
		if aabb.size == Vector3.ZERO:
			push_error(
				"SpawnDirector: camp %s stands in a room with no measurable floor" % str(camp.name)
			)
			continue
		_camp_boxes.append(aabb)


## Whether the point stands inside any camp loop's footprint: a spawn there drops the
## dead into a hold the player is meant to own (docs/design/map.md, Spawns).
func _point_in_camp_loop(point: Vector3) -> bool:
	for aabb in _camp_boxes:
		if (
			point.x >= aabb.position.x
			and point.x <= aabb.end.x
			and point.z >= aabb.position.z
			and point.z <= aabb.end.z
		):
			return true
	return false


## The current camera the view-cone rule reads, null when the tree holds none.
func _current_camera() -> Camera3D:
	if not is_inside_tree():
		return null
	return get_viewport().get_camera_3d()


## Whether the point sits inside the camera's view cone: the wider of the two fov
## half-angles, so a candidate is judged by what the player actually sees.
func _in_view_cone(point: Vector3, camera: Camera3D) -> bool:
	var to_point := point - camera.global_position
	if to_point.length() < SIGHT_EPSILON_M:
		return false
	var forward: Vector3 = -camera.global_transform.basis.z
	var angle := rad_to_deg(acos(clampf(forward.dot(to_point.normalized()), -1.0, 1.0)))
	return angle <= _cone_half_angle_deg(camera)


static func _cone_half_angle_deg(camera: Camera3D) -> float:
	var vertical := camera.fov / 2.0
	var aspect := 1.0
	var viewport := camera.get_viewport()
	if viewport != null and viewport.size.y > 0.0:
		aspect = viewport.size.x / viewport.size.y
	var horizontal := rad_to_deg(atan(tan(deg_to_rad(camera.fov) / 2.0) * aspect))
	return maxf(vertical, horizontal)


## Whether a world body stands between the camera and the point: a cone candidate with
## an unobstructed ray is line of sight; an obstructed one is not, and may spawn. A
## missing physics space fails closed: the candidate is treated as unobstructed (refused).
func _line_is_blocked(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	# The world layer only: characters and areas never block a line of sight.
	query.collision_mask = PhysicsLayers.WORLD
	var hit: Dictionary = get_viewport().world_3d.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	# The result carries no distance key: the hit point measures the travel.
	return Vector3(hit["position"]).distance_to(from) < from.distance_to(to) - SIGHT_EPSILON_M


## The room's floor footprint, a zero AABB when the room holds no measurable floor mesh.
static func _room_floor_aabb(room: Node3D) -> AABB:
	if room == null:
		return AABB()
	for child in room.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Floor"):
			return MARKERS.world_aabb(child)
	return AABB()


## Configures the zombie, places it on the point, logs the event and announces it.
func _spawn_zombie(volume: Node3D, point: Vector3) -> void:
	var zombie: Zombie = ZOMBIE_SCENE.instantiate()
	add_child(zombie)
	zombie.global_position = point
	zombie.setup(_round_number, rng)
	if is_instance_valid(player):
		zombie.target = player
	zombie.died.connect(_on_zombie_died.bind(zombie))
	zombie.respawn_requested.connect(_on_respawn_requested)
	_zombies.append(zombie)
	_alive += 1
	_pool -= 1
	_spawned_this_round += 1
	spawn_events.append({"position": point, "volume": str(volume.name)})
	if log_spawns:
		print(
			(
				"SpawnDirector: round %d spawn #%d at %s from %s"
				% [_round_number, _spawned_this_round, point, volume.name]
			)
		)
	zombie_spawned.emit(zombie)


## A random point inside the volume's footprint, on its floor level: the volume sits
## outside the walkable ring, and the zombie walks in from there.
func _sample_point(volume: Node3D) -> Vector3:
	var aabb := MARKERS.world_aabb(volume)
	return Vector3(
		rng.randf_range(aabb.position.x, aabb.end.x),
		aabb.position.y,
		rng.randf_range(aabb.position.z, aabb.end.z)
	)


## A zombie fell: the field shrinks; the round ends when the pool is empty with it.
func _on_zombie_died(zombie: Zombie) -> void:
	_retire(zombie)
	_complete_if_done()


## The stuck rule's answer: the wedged zombie left the field; the pool pays a replacement
## at once (a stuck zombie is not a kill, so the kill accounting never moves). A zombie
## that died the same frame is already retired, and is never counted twice. The signal
## carries the zombie as a Node (zombie.gd declares it so); the cast guards a foreign emitter.
func _on_respawn_requested(emitted: Node) -> void:
	var zombie := emitted as Zombie
	if zombie == null:
		return
	if not _retire(zombie):
		return
	if _pool > 0 and _alive < alive_cap_for_players(player_count):
		_try_spawn()
	_complete_if_done()


## Takes the zombie off the field. False when it was already retired (a death the same
## frame as a stuck despawn): the field count moves once per zombie.
func _retire(zombie: Zombie) -> bool:
	if not _zombies.has(zombie):
		return false
	_zombies.erase(zombie)
	_alive -= 1
	return true


## The round's end, once: the pool is empty and the field is empty.
func _complete_if_done() -> void:
	if _running and _pool == 0 and _alive == 0:
		_running = false
		round_complete.emit(_round_number)
