# HUD

Every on-screen element, where it sits, and what it must read in half a second. The rule for the whole page: a
player glancing mid-panic — horde closing, health dropping — must parse the screen in half a second, so each
element answers one question, in one place, and nothing else competes for that place.

## The elements

| Element | Reads | Sits | Notes |
| --- | --- | --- | --- |
| Round counter | "What round am I on?" | Top centre | The run's scoreboard; flares on the round-start sting ([Sound](sound.md)) |
| Points | "What can I afford?" | Bottom right, near the buy prompts | Ticks up visibly on kills; pulses on a headshot bonus |
| Ammo | "Do I keep shooting?" | Bottom right | Magazine large, reserve small; the magazine number is the one read in half a second; reddens and shows the reload state when empty |
| Health | "Am I alive?" | Bottom left | A bar that regenerates visibly (the ~4 s out-of-combat regen is the reassurance); no health number, the shape is the signal |
| Hitmarker | "Did it land?" | Centre, on the crosshair | 50–100 ms flash; distinct headshot shape and sound; larger kill marker (the stack is on [Controller](controller.md)) |
| Crosshair bloom | "Am I accurate right now?" | Centre | Dynamic, spread-driven; recovers as the player settles |
| Interact prompt | "What does this cost and how do I take it?" | Centre, under the crosshair | The action's name, its price in points, and the hold; appears only in range |
| Door / buy cost | "Can I afford the next room?" | On the door itself, in-world | Diegetic where possible: a lit price on the door, not a menu |
| Downed state | "Can my team still save me?" | Full-screen vignette + the teammate's location | Crawl UI: the revive hold ring on the teammate, the self-revive timer solo |
| Sprint budget | "Can I still escape?" | Faint arc under the crosshair | Drains and refills; visible enough to plan an escape, quiet enough to ignore |

## What is deliberately not on the HUD

- **No minimap.** The map is one ring with landmarks ([Map](map.md)); a minimap would replace the readability the
  landmarks exist for, and 3D audio carries the behind-you threat instead.
- **No kill counter, no accuracy stats.** The round counter and the points total are the run's whole story; stats
  belong on the end-of-run screen.
- **No quest log or objective marker.** Objectives are doors and geometry; the lure is visible in-world.

## Legibility rules

- Every element sits in its own screen region and never moves between rounds; a moving HUD element is a re-read.
- Colour is reserved: red for danger (ammo empty, health low, downed), gold for currency (points, prices). Nothing
  else is red or gold.
- Every element has a readable-on-a-phone size variant; the half-second rule is stricter on a small screen.
- The hit-feedback stack is the only element allowed at screen centre during fire; prompts yield to it.
