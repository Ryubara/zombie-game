# Sound

The buses, their volumes, the wind that 3D Blank started with, and the plan for the rest of the soundscape.

## Buses

`default_bus_layout.tres` has `Master` and three buses sending to it: `SFX` for effects, `Ambient` for beds and `UI`
for menus (3 dB under the rest). An `AudioSettings` node in `main.tscn` holds each bus's volume as an inspector value
in dB; changing one applies to the audio server at once, in the editor and in a running game (the remote inspector),
and a settings screen sets the same properties. Give every sound player a `bus`; a bus the game renames only loses its
slider.

## The wind

`assets/audio/wind/wind_soft_1.ogg`: gusty wind round a building and through grass, its gusts rising and falling about
every 7 s with a soft whistle in them, 28 s, a seamless loop (the import sets `loop`), levelled to -33 LUFS so it stays
a background under the effects. The `Wind` player of `main.tscn` plays it from the start on the `Ambient` bus (its
volume and bus are the node's own, and the `Ambient` slider of `AudioSettings` sets the whole bed).

When the game quits, `AudioSettings` stops the players under its parent and waits for the audio thread to let go of them;
without that, a sound still playing at exit is reported as a leak (`ObjectDB instances were leaked at exit`), which a
test run's CI check fails on.

## The soundscape plan

The whole soundscape is generated with ElevenLabs inside a budget the maintainer set: **3,000–5,000 credits for this
project, all of it** (SFX auto-duration generations cost 200 credits each; manual durations cost 40 credits per second;
music costs about 900 credits per minute). Few assets, generated once, committed with their licence entries; no
regeneration without a reason, because every API regeneration costs full price. The API shapes and prices below come
from the ElevenLabs docs researched for this page; the plan is the maintainer's budget applied to the game's needs
(the feel requirements come from [Controller](controller.md)).

| Asset | Method | Credits |
| --- | --- | --- |
| Gunshots — one signature per weapon class (pistol, SMG, AR, shotgun, LMG) | SFX, auto duration, 5 gens | 1,000 |
| Zombie idle groan / alert variants | SFX, auto duration, 3 gens | 600 |
| Zombie hit reaction (flesh impact and grunt) | SFX, auto duration, 1 gen | 200 |
| Zombie death, two variants | SFX, auto duration, 2 gens | 400 |
| Round-start sting | Music, ~15 s instrumental | ~225 |
| Ambient loop (distant wind, moans, machinery) | SFX, seamless loop, 20 s | 800 |
| Upgrade / door-buy stinger | SFX, auto duration, 1 gen | 200 |
| **Planned subtotal** | | **3,425** |
| Reserve for retakes (~1 retry per asset) | | **~850** |
| **Total ceiling** | | **~4,275** |

Production notes:

- Prompts describe action, setting and atmosphere ("single heavy pistol shot, sharp crack with a concrete reverb
  tail, indoor parking garage"), never bare categories; every gunshot keeps its transient plus tail.
- Ambiguous prompts are compared across model versions before credits are committed, counting the reserve for the
  comparison; the exact request of every "good" generation is committed beside the file — the API has no free
  regenerations, so the request is the reproducible artifact.
- The 20 s ambient loop is the priciest line; if seamless looping misbehaves on the current model, fall back to a
  30 s auto-duration generation crossfaded in-engine, which frees ~600 credits.
- Loudness and energy are measured from the generated recordings before commit (the kit's audio rules); no
  sound design in bus effects — the web build ignores them.
- Music commercial use needs the studio's paid plan (it has one); verify the displayed pre-generation price before
  confirming any music call.

## Licence of the sounds

The wind was generated with ElevenLabs Sound Effects (`eleven_text_to_sound_v3`) on the studio's paid plan
(kit #1083), which allows commercial use under ElevenLabs' Sound Effects terms: it may be used in a game, combined with
other material, but not sold or shared on its own as a sound file or put in a sound library. No attribution is
required. `assets/audio/wind/LICENSE.md` lists the file, its prompt, length, model and plan.
