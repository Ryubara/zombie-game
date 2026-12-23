# The spawn director's round lifecycle and reserve pool (docs/design/numbers.md, Spawning):
# start_round/round_complete as the round-driven interface lane #8 builds on, the pool that
# keeps the round's count exact (a kill pulls the next), the alive cap throttling without
# eating the pool, and the stuck rule's respawn answered from the pool. The fixtures build
# the marker structure the director reads (a DoorMarker and gated SpawnVolumes) in code over
# the zombie arena; the director is driven by tick() with its _process stopped, so the pool
# accounting is exact and frame-independent.
extends GdUnitTestSuite

const ARENA := "res://tests/fixtures/zombie_arena.tscn"
const DOOR_SCRIPT := "res://world/first_map/door_marker.gd"
const VOLUME_SCRIPT := "res://world/first_map/spawn_volume.gd"


func _director_at(arena: Node3D, player_at: Vector3) -> SpawnDirector:
	var director := SpawnDirector.new()
	arena.add_child(director)
	# The test drives tick() itself; the node's own _process must not double-drive it.
	director.set_process(false)
	director.map_root = arena
	var player := Node3D.new()
	player.position = player_at
	arena.add_child(player)
	auto_free(player)
	director.player = player
	director.rng.seed = 20261223
	return director


## A DoorMarker sibling of the volumes, under `arena`.
func _door(arena: Node3D, door_name: String) -> Node3D:
	var door := Node3D.new()
	door.name = door_name
	door.set_script(load(DOOR_SCRIPT))
	arena.add_child(door)
	auto_free(door)
	return door


## A SpawnVolume gated to `gate` (a NodePath resolvable from the volume), a 2×4×2 box at
## `at` — the box's bottom sits at the arena floor.
func _volume(arena: Node3D, volume_name: String, at: Vector3, gate: NodePath) -> Area3D:
	var volume := Area3D.new()
	volume.name = volume_name
	volume.set_script(load(VOLUME_SCRIPT))
	volume.position = at
	volume.set(&"gates_to", gate)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 4.0, 2.0)
	shape.shape = box
	volume.add_child(shape)
	arena.add_child(volume)
	auto_free(volume)
	return volume


func _arena() -> Node3D:
	var arena: Node3D = auto_free(load(ARENA).instantiate())
	add_child(arena)
	# The arena bakes its navmesh in _ready; let the region reach the navigation map.
	for _frame in 3:
		await get_tree().physics_frame
	return arena


## One gated volume at (5, 0, 5) and its door: the minimal marker structure.
func _opened_round(director: SpawnDirector, arena: Node3D, round_number: int) -> void:
	var door := _door(arena, "Door")
	_volume(arena, "Volume", Vector3(5.0, 2.0, 5.0), NodePath("../Door"))
	director.open_door(door)
	director.start_round(round_number)


func test_a_round_spawns_exactly_its_count_and_completes_when_the_field_is_empty() -> void:
	var arena := await _arena()
	var director := _director_at(arena, Vector3(-5.0, 0.0, -5.0))
	_opened_round(director, arena, 1)
	# Round 1 solo is 4 zombies at the 2 s cadence: one spawn per tick of the delay.
	var spawned: Array = []
	director.zombie_spawned.connect(func(zombie: Zombie) -> void: spawned.append(zombie))
	for _spawn in 4:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.alive_count).is_equal(4)
	assert_int(director.pool_remaining).is_equal(0)
	assert_int(spawned.size()).is_equal(4)
	# The zombies carry the round's figures: the round's health, a tier speed drawn.
	for zombie in spawned:
		assert_int(zombie.health).is_equal(RoundScaling.health_for_round(1))
		assert_float(zombie.speed).is_greater(0.0)
	# The round is not complete while the field holds zombies, however few.
	var completed: Array = []
	director.round_complete.connect(func(round_number: int) -> void: completed.append(round_number))
	(spawned[0] as Zombie).take_hit(999, &"torso")
	assert_int(completed.size()).is_equal(0)
	for zombie in spawned.slice(1):
		(zombie as Zombie).take_hit(999, &"torso")
	assert_int(completed.size()).is_equal(1)
	assert_int(completed[0]).is_equal(1)


func test_the_cap_throttles_and_the_kills_pull_the_next() -> void:
	var arena := await _arena()
	var director := _director_at(arena, Vector3(-5.0, 0.0, -5.0))
	_opened_round(director, arena, 5)
	# Round 5 solo is 26 zombies against the 24 cap: the field holds at 24, the pool keeps 2.
	var spawned: Array = []
	director.zombie_spawned.connect(func(zombie: Zombie) -> void: spawned.append(zombie))
	var delay := SpawnDirector.spawn_delay_for_round(5)
	for _tick in 30:
		director.tick(delay)
		assert_int(director.alive_count).is_less_equal(SpawnDirector.alive_cap_for_players(1))
	assert_int(spawned.size()).is_equal(24)
	assert_int(director.pool_remaining).is_equal(2)
	# A kill pulls the next at the cadence; the pool drains to exact zero.
	(spawned[0] as Zombie).take_hit(999, &"torso")
	director.tick(delay)
	assert_int(spawned.size()).is_equal(25)
	assert_int(director.pool_remaining).is_equal(1)
	(spawned[1] as Zombie).take_hit(999, &"torso")
	director.tick(delay)
	assert_int(spawned.size()).is_equal(26)
	assert_int(director.pool_remaining).is_equal(0)
	# The round ends when the last of the 26 falls: the count was exact, throttle or no.
	var completed: Array = []
	director.round_complete.connect(func(round_number: int) -> void: completed.append(round_number))
	for zombie in spawned:
		if is_instance_valid(zombie):
			(zombie as Zombie).take_hit(999, &"torso")
	assert_int(completed.size()).is_equal(1)
	assert_int(completed[0]).is_equal(5)


func test_two_players_round_one_spawns_six() -> void:
	var arena := await _arena()
	var director := _director_at(arena, Vector3(-5.0, 0.0, -5.0))
	director.player_count = 2
	_opened_round(director, arena, 1)
	# 24 + 6 × (2 − 1) = 30 base; round 1 ramps ×0.2 → floor(6) = 6.
	for _spawn in 6:
		director.tick(SpawnDirector.spawn_delay_for_round(1))
	assert_int(director.alive_count).is_equal(6)
	assert_int(director.pool_remaining).is_equal(0)


func test_a_stuck_respawn_is_replaced_from_the_pool_without_touching_kills() -> void:
	var arena := await _arena()
	var director := _director_at(arena, Vector3(-5.0, 0.0, -5.0))
	_opened_round(director, arena, 2)
	# Round 2 solo is 9 zombies; spawn four, then wedge one out.
	var spawned: Array = []
	director.zombie_spawned.connect(func(zombie: Zombie) -> void: spawned.append(zombie))
	var delay := SpawnDirector.spawn_delay_for_round(2)
	for _spawn in 4:
		director.tick(delay)
	assert_int(director.pool_remaining).is_equal(5)
	# The stuck rule's answer: the wedged zombie leaves, the pool pays a replacement at once.
	var wedged: Zombie = spawned[0]
	wedged.respawn_requested.emit(wedged)
	assert_int(director.alive_count).is_equal(4)
	assert_int(director.pool_remaining).is_equal(4)
	assert_int(spawned.size()).is_equal(5)
	# A replacement that wedges again with an empty pool simply leaves the field.
	for _spawn in 4:
		director.tick(delay)
	assert_int(director.pool_remaining).is_equal(0)
	# Eight on the field: the nine spawned less the one the stuck rule took.
	assert_int(director.alive_count).is_equal(8)
	var completed: Array = []
	director.round_complete.connect(func(round_number: int) -> void: completed.append(round_number))
	for zombie in spawned:
		if is_instance_valid(zombie):
			(zombie as Zombie).take_hit(999, &"torso")
	assert_int(completed.size()).is_equal(1)


func test_a_second_start_round_is_refused_while_one_runs() -> void:
	var arena := await _arena()
	var director := _director_at(arena, Vector3(-5.0, 0.0, -5.0))
	_opened_round(director, arena, 1)
	director.tick(SpawnDirector.spawn_delay_for_round(1))
	director.start_round(3)
	# The refused call leaves the running round's state untouched.
	assert_int(director.round_number).is_equal(1)
	assert_int(director.pool_remaining).is_equal(3)
