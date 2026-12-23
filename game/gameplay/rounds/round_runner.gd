class_name RoundRunner
extends Node
## The session orchestrator of the rounds-and-economy lane (#8). It drives the spawn
## director's round ladder -- `start_round` -> `round_complete` -> the round-end beat -> the
## next round -- pays the points table from the zombies' landed hits (numbers.md, The economy
## -> Earning), spends the ledger on the player's completed priced interacts and on the
## orchestrator-driven purchases (a wall weapon, an ammo refill, a door), and ends the run when
## the player's health state reports the run's last down.
##
## It carries no priced figure of its own beyond the round-end beat (ledgered: numbers.md pins
## no inter-round pause); every cost is the ledger's data or the map's `DoorMarker.cost`, and
## every board-repair payout is the ledger's board row. The award wiring pays the headshot kill
## and the torso kill from the hit event's headshot flag -- the limb kill (50) waits for a
## limb-carrying event (ledgered in the plan), so a non-headshot kill pays the torso value 60
## for now -- and pays the boarded window's board row from the window's own `board_placed`
## signal (the player's completed repair hold places the board; player.gd).

## Emitted when a round begins, carrying its number (round 1 from `begin`).
signal round_started(round_number: int)
## Emitted when the director reports a round over, carrying its number -- the round-end beat.
signal round_ended(round_number: int)
## Emitted when the player's last down ends the run, carrying the round it ended on.
signal run_ended(round_number: int)

## The pause between one round's end and the next round's start, in seconds. numbers.md pins no
## inter-round figure; 2.0 s is this lane's design choice (ledgered). The headless proof sets
## `round_beat_seconds` to 0 for a deterministic transition.
const ROUND_BEAT_SECONDS := 2.0

## The first map's marker collectors: the boarded windows the repair payouts ride are found
## by their script here, as the director finds the spawn volumes.
const MARKERS := preload("res://world/first_map/map_markers.gd")

## The spawn director this runner drives; injected before `begin`.
var director: SpawnDirector
## The points ledger this runner spends and awards through; injected before `begin`, or the
## runner builds its own (the main-scene wiring injects none).
var ledger: PointsLedger
## The player rig this runner reads and buys for; injected before `begin`.
var player: Player

## The beat the runner waits between rounds; 0 starts the next round at once.
var round_beat_seconds := ROUND_BEAT_SECONDS
## The round running now; 0 before `begin`.
var current_round := 0
## Whether the run is live: a player's last down clears it and no further round starts.
var run_active := false
## The points earned since the current round began.
var points_this_round := 0
## The points earned per round, by round number, rolled up at each `round_ended`.
var points_by_round := {}


## Wires the director, the ledger and the player, then starts round 1. Call once. A ledger
## that was not injected is built here, so the main-scene wiring only injects the rest.
func begin() -> void:
	if ledger == null:
		ledger = PointsLedger.new()
	director.round_complete.connect(_on_round_complete)
	director.zombie_spawned.connect(_on_zombie_spawned)
	player.health.died.connect(_on_player_died)
	# The interact state's priced confirm vouches against the real ledger; the deduction
	# rides the completion (player_interact.gd's contract).
	player.interact.points_source = ledger.points_source()
	player.interact.interact_completed.connect(_on_interact_completed)
	# The map's boarded windows pay the board row through their own signal: the player's
	# completed repair hold places a board (player.gd), the window announces it, the
	# ledger awards.
	if director.map_root != null:
		for window in MARKERS.boarded_windows(director.map_root):
			window.connect(&"board_placed", _on_board_placed)
	run_active = true
	_start_round(1)


## Starts a round on the director and announces it.
func _start_round(round_number: int) -> void:
	director.start_round(round_number)
	current_round = round_number
	points_this_round = 0
	round_started.emit(round_number)


## The director reports the round over: announce the beat, roll the round's points up, and
## start the next round after the beat (at once when the beat is 0). A dead run starts nothing.
func _on_round_complete(round_number: int) -> void:
	if not run_active:
		return
	round_ended.emit(round_number)
	points_by_round[round_number] = points_this_round
	var next_round := round_number + 1
	if round_beat_seconds <= 0.0:
		_start_round(next_round)
	else:
		get_tree().create_timer(round_beat_seconds).timeout.connect(
			_on_beat_timeout.bind(next_round)
		)


## The beat elapsed: start the next round unless the run ended during the pause.
func _on_beat_timeout(next_round: int) -> void:
	if not run_active:
		return
	_start_round(next_round)


## A zombie landed: watch its hits so the points table pays from them.
func _on_zombie_spawned(zombie: Zombie) -> void:
	zombie.hit_registered.connect(_on_zombie_hit.bind(zombie))


## One landed hit pays the table: a hit on a zombie still standing pays the non-lethal hit,
## the killing hit pays the kill value -- the headshot kill on the head, every other kill the
## torso value until a limb-carrying event lands (ledgered).
func _on_zombie_hit(_damage: int, headshot: bool, zombie: Zombie) -> void:
	var amount: int
	if zombie.health <= 0:
		if headshot:
			amount = PointsLedger.POINTS_TABLE["headshot_kill"]
		else:
			amount = PointsLedger.POINTS_TABLE["torso_kill"]
	else:
		amount = PointsLedger.POINTS_TABLE["hit"]
	ledger.award(amount)
	points_this_round += amount


## A completed priced interact pays its cost from the ledger (a common or revive hold costs
## nothing, so its spend is a no-op).
func _on_interact_completed(_action: StringName, cost: int) -> void:
	ledger.spend(cost)


## One boarded window placed a board: the table's board row pays (numbers.md, The economy
## -> Earning: "a boarded window repaired 10 per board") and rolls into the round's points.
func _on_board_placed(_board_count: int) -> void:
	var amount: int = PointsLedger.POINTS_TABLE["board_repair"]
	ledger.award(amount)
	points_this_round += amount


## The player's last down: the run is over; no further round starts.
func _on_player_died() -> void:
	run_active = false
	run_ended.emit(current_round)


## Buys a wall weapon: spends its roster cost, then equips the class on the combat state at a
## full magazine and reserve. False and unchanged when the ledger cannot pay.
func buy_weapon(weapon_class: StringName) -> bool:
	if not ledger.spend(ledger.weapon_cost(weapon_class)):
		return false
	var weapon := _weapon_for(weapon_class)
	player.combat.weapon = weapon
	player.combat.rounds_in_mag = weapon.mag_size
	player.combat.reserve_ammo = weapon.reserve
	return true


## Refills a weapon's reserve to full for half its roster price. False and unchanged when the
## ledger cannot pay.
func refill_ammo(weapon_class: StringName) -> bool:
	if not ledger.spend(ledger.ammo_refill_cost(weapon_class)):
		return false
	player.combat.reserve_ammo = _weapon_for(weapon_class).reserve
	return true


## Buys a door open: spends the map's priced cost, writes the door's `bought` flag (the #25
## escape gate reads it) and opens the zone on the director. False and unchanged when the
## ledger cannot pay.
func buy_door(door: Node3D) -> bool:
	var cost: int = door.get(&"cost")
	if not ledger.spend(cost):
		return false
	door.set(&"bought", true)
	director.open_door(door)
	return true


## The weapon data of a roster class; an unknown class pushes and falls back to the pistol.
static func _weapon_for(weapon_class: StringName) -> WeaponData:
	match weapon_class:
		&"pistol":
			return WeaponData.pistol()
		&"smg":
			return WeaponData.smg()
		&"ar":
			return WeaponData.ar()
		&"shotgun":
			return WeaponData.shotgun()
		&"lmg":
			return WeaponData.lmg()
		_:
			push_error("RoundRunner: unknown weapon class '%s'" % weapon_class)
			return WeaponData.pistol()
