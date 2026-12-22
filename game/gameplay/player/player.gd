class_name Player
extends CharacterBody3D
## The player rig: a capsule body in the main scene, carried by the physics engine and followed
## by its own `PlayerCamera` (a PhantomCamera3D the host prefers over the menu's ViewCamera).
## The controller's states -- movement, combat, interact -- grow on this skeleton one issue at a
## time (docs/design/controller.md); every constant below is a pinned figure from
## docs/design/numbers.md, used verbatim.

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
## Move-speed factor while aiming down sights.
const ADS_MOVE_FACTOR := 0.6
## The camera's field of view at rest, in degrees.
const BASE_FOV := 60.0
## The camera's field of view while aiming down sights, in degrees.
const ADS_FOV := 48.0

## The body this script drives; later systems reach the player through it.
@onready var body: CharacterBody3D = self

## The movement state -- walk, sprint and the sprint budget -- this rig grows first.
@onready var movement := PlayerMovement.new(self)
## The combat state -- hip spread, the sprint-out tax and the deterministic recoil read.
@onready var combat := PlayerCombat.new(self, movement)
