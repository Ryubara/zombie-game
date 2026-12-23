class_name SpawnDirector
extends Node
## The round spawn director of docs/design/numbers.md (Spawning): the alive cap, the
## per-round count curve and the spawn-delay decay, as pure statics beside the round
## lifecycle the node grows on top of them. The pinned figures live here verbatim; the
## numbers page is their source, and a change to one lands here in the same commit.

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

## The player the zombies chase and the director reads (the zone and the view cone, #7's
## rules); injected before start_round.
var player: Node3D
## The scene root the tagged markers (spawn volumes, camp points) are collected from.
var map_root: Node3D
## The players in this run: the alive cap and the count curve scale by it (lane #8 sets it).
var player_count := 1
## The director's random source: spawn picks and the zombie's speed roll draw from it.
var rng := RandomNumberGenerator.new()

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
## Whether a round is running.
var _running := false
## The field's zombies, in spawn order.
var _zombies: Array[Zombie] = []
## The doors the economy (#8) has opened: a zone opens when its door opens.
var _open_doors: Array[Node] = []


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


## The director's clock: counts the delay down and spawns at the cadence while the pool
## holds and the field stays under the cap. _process delegates here; tests drive it with
## the node's processing stopped, so the pool accounting is frame-independent.
##
## While the field sits at the cap the timer holds its debt, so a slot a kill frees pulls
## the next zombie of the pool at once — "a kill pulls the next" is the page's rule.
func tick(delta: float) -> void:
	if not _running:
		return
	_delay_left -= delta
	var cap := alive_cap_for_players(player_count)
	while _pool > 0 and _alive < cap and _delay_left <= 0.0:
		if not _try_spawn():
			break
		_delay_left += spawn_delay_for_round(_round_number)
	_complete_if_done()


func _process(delta: float) -> void:
	tick(delta)


## Spawns one zombie of the pool, if a candidate volume exists. Returns false (and keeps
## the pool) when no legal point exists yet: the next tick retries.
func _try_spawn() -> bool:
	var volume := _pick_volume()
	if volume == null:
		return false
	var zombie: Zombie = ZOMBIE_SCENE.instantiate()
	add_child(zombie)
	zombie.global_position = _sample_point(volume)
	zombie.setup(_round_number, rng)
	if is_instance_valid(player):
		zombie.target = player
	zombie.died.connect(_on_zombie_died.bind(zombie))
	zombie.respawn_requested.connect(_on_respawn_requested)
	_zombies.append(zombie)
	_alive += 1
	_pool -= 1
	zombie_spawned.emit(zombie)
	return true


## A candidate volume: one of the tagged spawn volumes under map_root whose gated door is
## open. Without zone preference or the sight and camp rules yet (Task 3 grows this).
func _pick_volume() -> Node3D:
	if map_root == null:
		push_error("SpawnDirector: map_root is not set; no spawn volume can be found")
		return null
	var candidates: Array[Node3D] = []
	for found in MARKERS.spawn_volumes(map_root):
		var volume := found as Node3D
		var door: Node = volume.get_node_or_null(volume.get(&"gates_to"))
		if door != null and _open_doors.has(door):
			candidates.append(volume)
	if candidates.is_empty():
		return null
	return candidates[rng.randi_range(0, candidates.size() - 1)]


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
