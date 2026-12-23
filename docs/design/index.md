# Design

The game as it stands. Each subject gets one page here, updated in place as the design changes.

Zombie Game started from the kit's 3D Blank template: no entities and no game scripts, just a lit prototype level
and the folder layout every GDStudio game uses. What it gave you is in [Prototype level](prototype-level.md); the
game's own design is on the pages below.

## Pillars

A round-based zombie survival shooter, first-person, solo or co-op, played on one continuous map that opens up
as the run goes on. Kiting the horde under pressure is the core skill: the player earns currency by fighting, and
spends it on the space, guns and upgrades that make the next round survivable. It is not a horror game — the dead
are pressure, not jump scares — and it is not a loot game — every reward is bought mid-run with what the player
earned that run. The reference game (Call of Duty's round-based Zombies) is studied for its loop and numbers only;
every name, layout, weapon and asset here is original.

## The loop

In the first minute the player wakes in a locked room with a pistol, boards the one open window to slow the first
round, spends the opening kills on a wall weapon, and learns that every point earned is a point not saved. By the
tenth round the same minute is a decision under pressure: which doors are still closed, which window to let break
open, whether the next upgrade is a gun or the thing that keeps you standing while you kite a sprinting horde
around the loop you have been training since round four. Rounds escalate on three axes — health, count and speed —
and the player's counter is the economy: precision kills fund the map.

## Session shape

- **A run is a ladder of rounds.** Each round ends when its zombies are dead; between rounds is a short quiet
  beat for spending, reloading and repositioning. There is no timer forcing the pace — the horde is the pace.
- **A run ends when the last player is down.** Solo has one self-revive per run as a safety net; co-op players
  revive each other for a share of the downed player's points.
- **Difficulty is the round number.** Nothing else scales: same map, same weapons, same zombies with more health
  and more of them arriving faster. The player's power grows only by spending, so the ladder is a spending plan.

## The pages

| Page | What it covers |
| --- | --- |
| [Prototype level](prototype-level.md) | The template level the game starts from and what is in it. |
| [Numbers](numbers.md) | The rounds table, the economy and the weapon roster — every starting figure and where it comes from. |
| [Balance simulator](balance-simulator.md) | The pinned plan for the balance simulator and its drift gate over those figures. |
| [Controller](controller.md) | Movement, aim, fire, reload and interact conventions, and the states they combine into. |
| [Map](map.md) | The first map's plan: loops and kiting space, chokes, spawn and door pacing, landmarks. |
| [Sound](sound.md) | The buses, the first sounds and the soundscape plan inside the ElevenLabs credit budget. |
| [HUD](hud.md) | Every on-screen element, where it sits and what it must read in half a second. |
| [Weapon styles](weapon-styles.md) | The view models' budgets, palette, bevels, hold points and `Muzzle`/`Eject` contract. |

The reference numbers behind these pages were researched from public sources; each page cites them inline and
marks what is our own decision rather than a reference figure.
