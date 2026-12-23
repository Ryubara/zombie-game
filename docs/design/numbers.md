# Numbers

Every starting figure the game is tuned from, and where it comes from. Two kinds of line appear below: a figure
traced to a public source (the reference game's own numbers, researched for design study — the links are the same
ones the research notes cite), and a figure marked **decision**, which is ours: the reference left it open, or we
deliberately chose a different value. All numbers are starting points for the balance simulator, not promises; a
change to one lands here in the same commit that changes the code.

## Rounds

### Health per round

The reference (BO1-era scripts, still the standard shape) is linear for the first nine rounds, then compounds:
`150 + 100 × (round − 1)` up to 950 at round 9, then ×1.1 per round from there
([CoD Wiki: Zombie](https://callofduty.fandom.com/wiki/Zombie),
[Zombie Charts, from the PC game code](https://www.callofdutyzombies.com/topic/137395-zombie-charts/)). We keep the
shape and the anchor:

| Round | Health | Round | Health |
| --- | --- | --- | --- |
| 1 | 150 | 10 | 1,045 |
| 5 | 550 | 20 | 2,710 |
| 9 | 950 | 50 | 47,295 |

The curve is the tension engine: count, spawn rate and speed all saturate early (see below), so only health keeps
scaling — pressure arrives as time-to-kill rises while the player's damage is gated by what they can buy.

### Count per round

Reference formula, per-player scaled: `24 + 6 × (players − 1)` as the base pool, ramped ×0.2/0.4/0.6/0.8 in rounds
1–4 and growing with the round number from round 10
([CoD Wiki: Zombie](https://callofduty.fandom.com/wiki/Zombie),
[Wilmer's guide via GameFAQs](https://gamefaqs.gamespot.com/boards/960189-call-of-duty-black-ops/59635024)).
Solo reference points: round 1 ≈ 4–6 zombies, round 10 = 33, round 20 = 60, round 30 = 105.

### Speed tiers

Each spawn draws a speed and a tier falls out of it. From round 4 on the draw is the WaW/BO1 band
`8 × round + rand(0..35)` against walk ≤ 35, run ≤ 70, sprint above
([ZFRR: WaW rounds](https://zfrr.me/hub/world-at-war-rounds/),
[CoD Wiki: Zombie](https://callofduty.fandom.com/wiki/Zombie)); in rounds 1–3 the tier text below
binds and every draw clamps to walk (`RoundScaling.speed_roll` caps the roll at the walk ceiling,
35), so the band never rolls a run or sprint in those rounds:

- Rounds 1–3: every zombie walks.
- Round 4: the round's last zombie sprints — the first scare.
- Round 5–9: a mix of walk and run.
- Round 10+: every draw sprints; the horde moves at roughly the player's un-sprinted light-weapon speed.

**Decision:** a sprinting zombie is slower than a sprinting player, never faster. Escaping must always be possible
if the player noticed in time.

## Spawning

| Parameter | Value | Source |
| --- | --- | --- |
| Simultaneously alive cap | 24 solo, +6 per extra player | [CoD Wiki: Zombie](https://callofduty.fandom.com/wiki/Zombie) |
| Spawn delay, round 1 | 2 s | [Zombie Charts](https://www.callofdutyzombies.com/topic/137395-zombie-charts/) |
| Delay decay | ×0.95 per round, floor 0.08 s | same |
| Reserve pool | Spawners hold the round's extras; a kill pulls the next | [CoD Wiki: Zombie](https://callofduty.fandom.com/wiki/Zombie) |
| Stuck rule | A zombie that cannot reach a player for a set time despawns and respawns closer | [archived CoD Wiki](https://web.archive.org/web/20131030134820/http:/callofduty.wikia.com/wiki/Zombies_(mode)) |

Spawn points are tagged map entities (boarded windows, holes, risers) chosen at random within the player's zone;
the reference's optional "spawn in view" restriction is off by default
([T7 spawner script](https://github.com/shiversoftdev/t7-source/blob/main/scripts/zm/_zm_spawner.gsc)). Our map
page ([Map](map.md)) places those tags; the rule beyond the reference is that a spawn volume is never inside a
camp loop and never in a player's line of sight.

## Zombie AI

| Parameter | Value | Source |
| --- | --- | --- |
| Damage per hit | 50, constant across rounds | [Zombie Charts](https://www.callofdutyzombies.com/topic/137395-zombie-charts/) |
| Melee range | ~1.6 m, 60° yaw cone | BO3 source `zombie.gsh` (bo3explorer.zeroy.com) |
| Attack cooldown | **decision:** one swing per animation cycle, 1.0 s | the reference's figure was never published (research gap); ours is set so two zombies flanking a corner are survivable and three are not |
| Turn rate | **decision:** 540 °/s bounded yaw turn (chase faces travel, within reach faces target) | our design call — the reference pins the 60° cone but not facing; a 180° flip takes 1/3 s |
| Targeting | Chase the nearest living player; ignore downed players | [CoD Wiki: Zombie](https://callofduty.fandom.com/wiki/Zombie) |
| Pathfinding | Navmesh crowd agents with separation; clustering is emergent, never scripted | [BOZ Redux docs](https://boz-redux.com/docs/how-the-game-works.html) |

Two hits down a 100 HP player is the reference's shape (50 damage per hit); our health-upgrade path is the map's,
not a perk machine ([Numbers: the player](#the-player)).

## The economy

### Earning

The reference rewards precision and risk ([CoD Wiki: Points](https://callofduty.fandom.com/wiki/Points_(Zombies))):
a non-lethal hit 10, a limb kill 50, a torso kill 60, a headshot 100, a melee kill 130, a boarded window repaired
10 per board. We keep that ladder as the starting table — it is what makes headshots worth aiming for at round 20
when a torso kill would do.

### Spending

Reference price bands ([CoD Wiki: Points](https://callofduty.fandom.com/wiki/Points_(Zombies))): wall weapons
500–1,500, ammo refills half the weapon price, a random weapon 950, doors 750–1,200 in the BO era, upgrades
2,000–5,000. Our roster sits inside those bands so the reference pacing (a wall weapon by round 3, the big upgrade
by round 15–20 — community consensus, researched in the design notes) survives translation.

### Weapon roster and costs

**Decision:** five classes, one wall weapon each to start; names and layouts are ours.

| Class | Wall-buy cost | Role |
| --- | --- | --- |
| Pistol | 500 | The opener; every run starts with one free |
| SMG | 1,000 | Kiting fuel: fast, forgiving, short reach |
| Assault rifle | 1,200 | The all-rounder the mid-game is balanced around |
| Shotgun | 1,500 | Chokepoint clearing; punishes standing still |
| LMG | 2,000 | Pinned-down suppression; slow to move with |

Ammo refills cost half the weapon's price (reference convention). The random-weapon draw and the round-15+ damage
upgrade are separate issues, not yet priced here.

### Per-weapon figures

The five classes' figures, built by the factories in `weapon_data.gd` and pinned verbatim by `test_player_weapon_table.gd`.
Reload, spread and recoil are adapted from deadnight's `WeaponDef` .tres values (design reference only, never copied)
and were approved by the coordinator 2026-12-23 on the maintainer's delegation; the ar row is interpolated and the
weakest-sourced. Recoil is a feel-level starting shape -- deadnight has no recoil pattern to port -- and expects
playtest tuning. Damage and fire interval are not here: the weapon system's own issue owns them.

| Class | Mag | Reserve | Reload (s) | Spread base (°) | Recoil (pitch °/shot, yaw 0) | Source |
| --- | --- | --- | --- | --- | --- | --- |
| Pistol | 10 | 40 | 1.0 | 0.6 | 0.8 | deadnight `pistol.tres`, straight carry |
| SMG | 24 | 96 | 1.9 | 1.6 | 0.5 | deadnight mp5/tommy, taken middle |
| Assault rifle | 24 | 96 | 2.0 | 1.0 | 0.7 | interpolated, weakest-sourced row |
| Shotgun | 6 | 24 | 2.0 | 5.0 | 1.5 | deadnight `pump_870.tres`, near-exact |
| LMG | 60 | 240 | 4.0 | 2.6 | 0.6 | deadnight `m249.tres`, reload eased |

Magazines and reserves are the pinned norms and the pinned 4x; deadnight only inspires the rest.

## The player

| Parameter | Value | Source |
| --- | --- | --- |
| Base health | 100 | [CoD Wiki: Health System](https://callofduty.fandom.com/wiki/Health_System) |
| Regen | Full health ~4 s out of combat | [Neoseeker Kino FAQ](https://www.neoseeker.com/call-of-duty-black-ops/faqs/237511-call-of-duty-bo-kino-a.html) |
| Move speed | 100% with pistol/SMG, 95% with the AR, less with the LMG; slower while aiming | [CoD Wiki: Movement](https://callofduty.fandom.com/wiki/Movement) |
| Sprint | ~1.6× walk, 4–6 s sustained with a short recharge | [callofdutyzombies.com measurement](https://www.callofdutyzombies.com/topic/150352-property-of-stamin-up/) |
| Downed | Self-revive once per solo run; co-op revive pays 5% of points to the reviver | [CoD Wiki: Points](https://callofduty.fandom.com/wiki/Points_(Zombies)) |
| ADS | Spread factor 0.25; the camera fov tweens to the ADS fov in 0.15 s | pinned in the controller code (`player.gd`, read by `player_combat.gd`) |
| Reload cancel | A cancel at exactly t = 0.3 s from the reload's start succeeds: the window reads the elapsed time with strict `>` | pinned in the controller code (`player.gd` `RELOAD_CANCEL_WINDOW`, `player_combat.gd`) |
| Self-revive hold | 3 s held input (pre-revive), Full health, Uncancellable | maintainer decision (2026-12-23): pre-revive hold reads 3 s; Full + Uncancellable kept |

Magazine norms per class (shotgun 2–8, pistol 6–15, SMG 20–32, AR 20–30, LMG 50+) and the body-100/headshot-400
damage baseline are community-consensus figures from the same research; the landed per-weapon table
([Per-weapon figures](#per-weapon-figures)) pins each magazine at its norm, while the weapon system's own issue
still owns damage and fire interval.

## Pacing targets

Community-consensus shape of the reference ([researched in the design notes](https://steamcommunity.com/sharedfiles/filedetails/?id=164808193)):
rounds 1–10 last 1–2 minutes each, later rounds several; a skilled solo run reaches round 50 in about 2.5 hours.
Our first map is designed against a smaller target — a solo run should be able to reach round 15–20 in one sitting
on the prototype scale — and the numbers above are tuned to make that true before any are tuned for a long ladder.
The balance simulator and its CI gate are pinned in [the balance simulator plan](balance-simulator.md); every
figure on this page is an input that plan reads.
