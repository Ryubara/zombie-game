# Controller

How the game feels in the hands: the conventions every system obeys, and the states they combine into. The
reference game is studied for its conventions; the values live on [Numbers](numbers.md).

## Movement and sprint

- Hold-to-sprint. Sprinting raises speed (~1.6× walk) but blocks firing, and a short "weapon raise" delay after
  releasing sprint costs full accuracy until it passes — the sprint-out tax. Kiting is safe *because* you cannot
  shoot while sprinting, so escaping the horde must cost offense; the tax keeps escaping a real decision, not a
  free reset (researched convention; the critique of sprint-with-no-downside is the reason for the tax).
- Weapon weight changes move speed: 100% pistol/SMG, 95% AR, slower with the LMG (the roster table on
  [Numbers](numbers.md)). Aiming slows movement further — see below.
- Stamina is not a second meter: the sprint budget is duration plus recharge, nothing else drains it.

## Aiming and fire

Two firing modes create a real decision only if hip fire is worse but usable:

- **Hip fire** is the on-the-move, backward-shooting mode kiting demands: a moderate, visible crosshair bloom that
  recovers quickly. Random spread punishes behaviour — spraying past the fifth bullet, firing while running — never
  an aimed, settled, correctly-ranged shot. The first shot from a settled state always hits where the crosshair is
  (the first-shot contract).
- **Aiming down sights** tightens spread and makes recoil deterministic (learnable per weapon), at the cost of move
  speed and field of view: you aim better but see less. With 24 zombies close behind, that trade is the tension.
- Camera kick is visual only and signposted (tracer, hitmarker) so it never reads as inaccuracy; bullet math, aim
  movement and camera kick are separate systems.

## Interact

| Action | Hold | Why |
| --- | --- | --- |
| Pick up ammo, board a window | ~0.3–0.6 s | Common, low risk; a beat, not a barrier |
| Buy a wall weapon, open a door | ~0.5 s confirm-hold | A priced action: a confirm prevents losing currency by accident |
| Revive a downed teammate | Long hold, cancellable by damage | The tension device: eating horde pressure on a timer is the risk |

Expensive or risky actions are never instant-mash. Prompts show the cost and the hold before the player commits.

## Camera

Crosshair fixed at screen centre; dynamic, spread-driven bloom communicates accuracy better than a static ring.
Base field of view sits in the 90–103° horizontal band for peripheral threat awareness; aiming narrows it. Because
zombies attack from behind, FOV is paired with strong 3D audio ([Sound](sound.md)) — peripheral vision cannot cover
360°.

## Hit feedback

A layered confirmation stack, cheapest layer first:

1. Hitmarker: a brief crosshair flash, 50–100 ms.
2. A distinct headshot variant: different shape *and* a distinct sound.
3. Kill confirmation: a larger marker plus a punctuation sound.
4. Target side: hit flash, blood decals, stagger on limb hits — gore-lite, no dismemberment.

Feedback is load-bearing: without a distinguishable hit-versus-miss signal the player cannot learn spread or
falloff at all. Impact flashes read even in peripheral vision during motion.

## Reload

Two durations — tactical (mag remaining) and empty — plus a short cancel window. Whether sprint cancels a reload is
a mid-fight risk decision, so it is allowed and audible: reload sounds are loud and dry, and the game is designed
so reloading happens at safe moments (wide corners, behind a boarded window), never in a choke. Every weapon class
gets a distinct reload sound identity: if two weapons cannot be told apart blind, one of them is not finished.

## States and actions

The controller is a small set of orthogonal states; every input is an action that reads or writes them.

| State | Entered by | Blocks |
| --- | --- | --- |
| Idle / walk / sprint | Movement input (sprint = hold) | Sprint blocks fire; sprint-out tax delays full accuracy |
| Firing | Fire held, ammo > 0 | Sprint blocks fire |
| Aiming | Aim held | Slows move speed, narrows FOV; fire is allowed |
| Reloading | Reload pressed or auto on empty | Fire blocked; cancel window open |
| Interacting | Interact held | Move blocked while held; damage cancels |
| Downed | Health exhausted | Solo: self-revive once. Co-op: crawl, be revived |

| Action | Input | Rules |
| --- | --- | --- |
| Sprint | Hold sprint | Drains the sprint budget; recharges after release |
| Fire / aim | Fire, aim | Hip spread vs tightened spread; first-shot contract |
| Reload | Reload / auto | Tactical vs empty duration; cancel window |
| Interact | Hold interact | Timed by action class ([Interact](#interact)) |
| Revive / self-revive | Hold on/downed teammate | Long hold; solo self-revive once per run |
| Pause / menus | Pause | Allowed between rounds; not while downed |
