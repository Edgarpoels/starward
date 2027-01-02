# Ruins plan (2 January 2027)

A plan only. Nothing here is built. The owner played the live ruins and called the section "still a mess"; the characters and the
story are good. Work goes one step at a time, and the owner plays each step before the next one starts.

## What was wrong, and why (checked in the game)
| What the owner saw | Cause | Sure? |
|---|---|---|
| L2 / R2 do not turn the camera | Fault in Godot 4.3's web version: a standard controller's triggers never reach the game. Seen in the live build with a pretend pad: key E and the D-pad work, R2 does nothing. A pad the browser cannot name does work. This hits L2 / R2 everywhere in the web game, ship fights included. Our tests run outside the browser, so they missed it. | Yes |
| A find does not go into the slot | `best_for` gives it to whoever on the WHOLE ship gains most, often someone who is not in the ruin | Very likely; replay it first |
| Only 2 monsters | Only about a third of ruins have any. Near Sol a pack is 1 or 2, in one room (`place_foes`) | Yes |
| Cannot revive | `Downed` only makes someone "stable"; nothing stands them up again | Yes |
| Did not know what to do at the end | The arrow is small, the goal is one small line under the map, and EXIT walks everyone back | Yes |
| Loot covers the story | The find card opens by itself, over whatever is showing | Likely; replay it |
| Empty, unreadable rooms | The layout is plain rooms and corridors; the props are flat pictures; traps are marks on the floor or a glowing wall with no machine round them | Yes |
| Lander seems to go back down after lift-off | The climb may point the nose up to 114 degrees from upright, so below the horizon (`LaunchSequence._fly`) | Yes, from the sums |
| SKIP beside ENTER | Not found inside a ruin. SKIP is on lift-off, landing, the intro and the tutorial card | Ask for a screenshot |

## Owner's decisions, 2 January (later the same day)
- **Light-beam (refraction) puzzles are shelved**: three levels with the same panel "got really old really quickly". The key and water puzzles were better. At most one puzzle in a ruin for now. (To do when building is asked for; not changed in the game yet.)
- **Now: environment only, as sample pictures, not built.** First one: a ruin on Mars that used to be a church, three levels: the church and two catacomb levels under it. Full of things, alive. Map included.

## Step 1: fix what is broken
1. L2 / R2 in the browser: read them straight from the browser (small), or move to Godot 4.4, where it is reported fixed (a big change for the whole game). Do the small one.
2. A browser controller test that presses every button and stick in every scene, so this cannot slip through again. This is the "audit the controls everywhere".
3. A find goes to the person you are walking, if it is better for them. If not, the card says who it suits. The slot visibly fills.
4. One thing on screen at a time: story, then find, then report. Nothing opens in a fight.
5. Lander: the nose stops at level.

## Step 2: a clean screen and a clear goal
- With a controller: no row of buttons along the top. With touch: only the thumb buttons, MAP and PAUSE. The rest goes in the Start menu.
- Always on: health of the squad, the small map, one goal line ("Find the crypt", "Clear the nave", "Done: leave"). NEXT and BACK stay.
- A big arrow at the edge of the screen towards the goal, with the distance in metres, and a light on the right door.
- All done: "Ruin complete. Leave now?" takes everyone straight to the rover.
- Check every scene at phone, tablet and desktop size for anything covering anything else.

## Step 3: fair fights with real mobs
- Every ruin has enemies. First proposal near Sol: 12 to 20 in all, in groups of 3 to 6, weak ones that fall in 1 to 3 hits, one tough one at the find.
- Pacing as in Left 4 Dead: build up, peak, then 30 to 45 seconds of quiet. Nothing new arrives while someone is down.
- They come out of places that make sense: graves, vents, broken doors. You hear and see them before they reach you.
- Three kinds to start: a runner, a shooter, a heavy. Helldivers idea: one that calls for help unless it is stopped first. Alien Swarm idea: hold a room while a door is cut.
- Revive: stand beside them 3 seconds with a medkit and they get up at half health. Enemies sometimes drop medkits.
- Everyone down: they are not dead. They are trapped. Send 2 others to fetch them before a time limit in game days. The rescue starts at the door, and cleared rooms stay cleared.
- Support: kinder numbers, no time limit. Core and Stretch: the limit counts.

## Step 4: one real building, done properly
First building: **a ruined church with catacombs under it.**
- Church, one floor: porch, nave with two rows of pillars and broken pews, side aisles, altar, bell tower, vestry with the stairs down. Fallen roof, daylight or moonlight through the holes and coloured glass.
- Catacombs: narrow, low, burial niches, bone stores, candles, a flooded part, the crypt with the find. It must feel like another place.
- The plan of the building is made by hand, like an architect would. The game varies what is broken, which ways are blocked, and where enemies, finds and traps are.
- Brighter: you can always see the floor, the walls and every enemy. Dark is for corners and mood.
- Every trap looks like a machine with a cause (a dart slot in the wall, a cracked floor, a sparking cable). Every find looks like what it is, never a shining box.
- Owner sees pictures before the rest is built.

## Step 5: more buildings, one at a time
Military base (gate, guardroom, barracks, mess, armoury, command), school (hall, classrooms, lab, library), offices, hospital, power station.
Each needs: a plan, rooms with a job, 15 to 25 kinds of object, its own light, its own story, its own mobs.
Maths stays in the scene: the bell's swing, how far a beam reaches, the angle of a mirror, how long a door takes to cut.

## Look and tools (all free)
Our look is scanned stone with real light, so realistic beats cartoon.
| Tool | For | Verdict |
|---|---|---|
| Poly Haven (CC0) | Scanned stone, wood, metal, and real props | **Main choice.** We use it already. Shrink before use |
| Blender (free) | Arches, vaults, pillars, pews, niches in Poly Haven materials | **Main choice** for the buildings |
| Quaternius Modular Sci-Fi MegaKit (CC0, 270+ pieces, free version 46 MB) | Military base, labs, derelicts | **Yes**, with our materials |
| Gothic-Like Structures by loafbrr (CC0, itch.io) | Church pieces | Try it; look first |
| Kenney dungeon and graveyard kits (CC0) | Testing a layout quickly | Layout only: too cartoon for our look |
| Edgar (room templates joined by a plan) | The idea: hand-made rooms, joined by rules | Use the idea, not the code |
- Limits: the download is 140 MB already, and phones are slow. Budget per building: about 10 MB, loaded only when you go in. At most 8 pictures in one material.

## Links the owner sent (2 January)
- **awesome-gpt-6-astra** (192 games): most are web-page games, no kit we can drop in. Worth a look for ideas: Bugs Be Munchin (Godot 4, swarms and a queen), Astra Floor (zombie waves), HOLLOWMARK (industrial rooms). Check each licence before using any code.
- **vibegamer.io/guides** and its free model pages: 91 models, all from Kenney and Poly Haven, already shrunk. Handy for quick props.
- **vibegamer.io AI auto-rigging guide**: for new monsters, Blender's own Rigify (free) has wolf, cat and horse skeletons. Mixamo: people only, and its files may not be put in our public project. Tripo's free plan is not for commercial use.
- **Top-down starter kit by Nodragem** (the Godot forum link; github.com/Nodragem/top-down-action-adventure-starter-kit, CC0). Same engine and same kind of game: the best of the links. Now made in Godot 4.7, ours is 4.3, so nothing is copied in whole.
  Take the ideas, and small parts rewritten: a room that locks its doors, sends enemies out of a door machine and opens when they are beaten (`switch_hub`, `door_spawner`); things that break when shot; hit, recoil and death effects (steps 3 and 4).
  Its twin-stick scheme also turns the camera with LT / RT. Its models are clean toy-like blocks (KayKit): layout tests only.
- **PROJECT-STRIKE-AI** (MIT): one small first-person arena, never run by its author. One idea worth a try after step 3: enemies learn in a fight whether rushing, circling or backing off works on this player. About 50 lines; would sit beside `Mind.gd`. Support tier must stay kind.
- **gamedev-free-resources**: a 2024 list, mostly Unity and Unreal store items. New to us and worth a look: poly.pizza (free models; check each licence). The sounds it lists we have or can get (Freesound, Sonniss).
- **MYTHICAL_DUNGEON** (Unity): different engine. Its art and sounds look like other makers' packs, so the project's own licence may not cover them: take no files. Ideas: a gate that shuts until its spawners are beaten; broken statues and stairs that give a room a shape.

## Not known yet
How it feels on the owner's own controller and tablet; how the new rooms run on a phone; the numbers of enemies (they need playing). Helldivers and "The Descent" were not studied in depth: searches gave only general articles.

## Church samples, 2 January (pictures only, nothing in the game)

- Pictures and the three-floor map: `docs/church/`. Made in the game's engine by the scripts in `tools/concept/church/` (they use a scratch folder path and Poly Haven CC0 models and textures; not game code).
- Owner's choices: keep it in the future and at night, but light enough to see everything; style 2 of 3 (dark metal, blue and amber light lines). Style 1 (old stone with settlers' lamps) and style 3 (alien crystals) were dropped.
- Owner's rule: it must look **finished**. No choppy blocks, stepped edges or patchy floors: smooth walls with a trim, one even floor, round pillars, whole arches, soft shadows.
- Still wrong in the samples: crew skin looks pale blue under these lights. Not measured: speed on a phone or tablet.
- Waiting for the owner's yes on the look before building.
