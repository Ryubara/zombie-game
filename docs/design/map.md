# Map

The first map's plan. The reference game's layout craft is studied for its rules; the geometry, names and door
economy of this map are original. The map grows out of the [prototype level](prototype-level.md): the same grid,
the same materials, replaced room by room.

## Shape: one world outside, many rooms in

Every interior door and every floor opens onto the same continuous exterior ring — a circular outdoor loop that
wraps the whole map. The reasons it works (researched from the reference developers' own commentary and the
loop-design literature):

1. **Kiting crosses floors.** The horde trained on one level can be led around the outside and back in a door on
   another; verticality joins the loop graph instead of fragmenting it.
2. **Spawn management stays fair.** All spawns are "outside", one rule; a player retreating indoors is never more
   than one door-length from safety.
3. **Readability.** A lost player can always find "outside" and navigate by its landmarks.
4. **The economy is legible.** Doors are the only priced edges of the world, so every unlock visibly adds a
   shortcut to the shared loop — a purchase reads as new kiting geometry, not just new rooms.

## Loops and kiting space

Kiting — circling, pathing and reverse-kiting the horde — is the core skill, so the map must contain all three
geometries, researched from the reference's own player-culture guides:

- **Wide open areas with rounded corners** for circle-kiting.
- **Long looping paths** for path-kiting.
- **Short crescent gaps** for reverse-kiting out of a pinch.

Every area should feel different, and no route may read as a frustrating dead end; loops exist so the player is
rewarded for leaving a favourite camp. Tile centres are natural horde-convergence points and must have four-way
escapes.

## Chokepoints

Chokes are designed at 2–3 zombies wide: they funnel spawns into predictable sightlines (which is what makes a
camp viable) — but a one-zombie choke with opposing spawns is what kills high-round players, so no camp room may
have a choke as its *only* exit. Every campable room gets a second, less comfortable escape route; the emergency
bypass is part of the room's design, not an add-on.

Escape gaps are exits, not entrances, for the player: a player may leave a camp room through its gap, but cannot
re-enter one without the priced door — the gap carries a sensor that stops player re-entry while the door is
unbought (coordinator ruling 2026-12-23, issue #14). The gap itself stays a physical opening: the sensor never
physically blocks anyone, and what the horde does at a gap belongs to the spawn director (#7).

## Doors and pacing

Doors cost round currency and compete with guns and upgrades — this is the pacing engine: kill-farm time converts
into new kite space ([Numbers: the economy](numbers.md)).

- Early doors are affordable within about one round of farming; later doors are priced as multi-round goals.
- Windows are the same economy at micro scale: boarding slows entry, a beat of breathing room per board, cheap
  repair against escalating rounds — the repair treadmill.
- Window placement *is* difficulty placement: zombies only enter where a window or board exists, so each window's
  position relative to the nearest loop is a deliberate choice, reviewed before the room ships.
- Geometry may hide one spawn route per area so no camp is ever truly safe.

## Spawns

Spawn volumes sit outside every walkable area and are gated to the door and window economy: a zone opens when its
door opens. Hard rules, from the reference's spawn scripts and the AI-director literature:

- Never spawn inside a player's line of sight, and never beyond a minimum distance that lets the arrival read.
- Never spawn inside a camp loop.
- A spawned zombie pathing to a boarded window searches a bounded distance (the reference default is ~13 m) before
  giving up; our volumes respect the same bound.

## Landmarks

The player must always see something intriguing — no blank walls on the horizon. From the far side of the map the
player should always be able to name where they are by a landmark, and the next door to buy should be visible from
the camp it extends: the lure out of a favourite camp is designed geometry, a visible upgrade or a visible exit.
Light guides: each loop's escape routes are the brightest lines in the space at night.

## Out of bounds

The exterior ring is bounded by out-of-bounds volume, not by walls the player can see: the horizon stays open for
landmarks while the walkable space stays one ring. Door-skips and out-of-bounds sweeps run against the finished
blockout, before any props land.
