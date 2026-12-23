# Face the Zombie Plan (issue #11)

**Goal:** the zombie never rotates today, so its pinned 60° yaw melee cone (`zombie_melee.gd`,
numbers.md) is judged against the spawn forward and melee is near-unreachable. Add facing so the
cone is reachable in play: face the movement direction while chasing; once the target is within
melee reach (1.6 m), face the target.

**Coordinator ruling (settled):** both behaviours, and the turn is at a **bounded rate** — the
reference does not pin one, so this plan is the ledger entry for it:

- `TURN_SPEED_DEGREES := 540.0` in `zombie.gd` — a full 180° flip takes 1/3 s, fast enough that
  a swing lands promptly once the zombie orients, slow enough that a flanking approach turns
  visibly instead of snapping. (Issue #11's earlier comment said "snaps to face the target"; the
  coordinator settled on a bounded rate for feel, ledgered here.)

**Design:**

- In `zombie.gd`'s `_physics_process`, after the chase step computes the travel direction:
  while chasing and farther than `ZombieMelee.RANGE` from the target, turn toward the travel
  direction; within `ZombieMelee.RANGE`, turn toward the target (an arrived zombie, which stops
  moving, keeps turning toward its target). The turn rotates the body's yaw around global UP by
  at most `TURN_SPEED_DEGREES * delta` per physics step. A zombie with no valid target returns
  early as today, so it keeps whatever facing it has.
- `zombie_melee.gd` is untouched: the cone check keeps reading the body's forward, so the pinned
  60° cone stays exactly as numbers.md fixes it. Damage, cooldown and speed figures do not move.
- No flocking/formation script: separation stays emergent (kit rule); facing changes only the
  body's yaw, never the steering.

**Tests** (`game/tests/gameplay/test_zombie_facing.gd`, plus the melee cone geometry tests
reworked in `test_zombie_melee.gd`, which assumed the never-rotating zombie):

- a chasing zombie turns to face its travel direction;
- a zombie within reach faces its target and lands the hit (cone reachable in play);
- the turn is bounded: a 180° flip is not instant, it takes the ledgered rate;
- a stationary zombie (no target) keeps its facing;
- the 60° cone geometry (inside half-angle, past half-angle, behind) is still verified — judged
  off the tree via `can_attack()` with an explicit facing, the pattern the range test already
  uses, so the geometry no longer depends on the zombie refusing to turn.

**Verification:** the full gdUnit4 suite from the worktree root ends exit 0, zero errors or
failures, no `leaked at exit` / `still in use` lines.

**Constraints:** never push or open a PR; `game/addons/gdUnit4` is never committed or deleted;
commit titles `area: Verb the rest`, trailer `Co-Authored-By: qwen4-35b-a3b <noreply@anthropic.com>`.
