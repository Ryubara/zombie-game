extends Node
## The main scene's runtime wiring (rounds and economy, issue #8): it connects the session's
## three parts — the SpawnDirector over the first map, the RoundRunner that drives it, and
## the player rig — and starts the round loop. The ledger belongs to the runner (it builds
## its own when none is injected); every priced figure stays in the ledger's data.


func _ready() -> void:
	var level := get_node("Level") as Node3D
	var player := get_node("Player") as Player
	var director := get_node("SpawnDirector") as SpawnDirector
	var runner := get_node("RoundRunner") as RoundRunner
	director.map_root = level
	director.player = player
	runner.director = director
	runner.player = player
	runner.begin()
