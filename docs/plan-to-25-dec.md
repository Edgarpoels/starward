# Project Starward: plan up to the reset on 25 December 2026

Written by the coordinator chat on 22 December. The live game is
https://edgarpoels.github.io/starward/ (master 77cde83 = continue-build 22afab2, pck 114 MB).

**Goal by 24 December (evening):** a website build where a new player meets the new style from
the first minute (round station, 3D crew), plays a full career on a phone with touch, and every
open request from the owner is either done or written down here with its next step. On the 24th
everything is pushed and documented, so a fresh chat can carry on after the reset without this
conversation.

## Who does what

| Chat | Branch | Job until the 25th |
|---|---|---|
| Coordinator (this chat) | master, claude/plan-dec25 | Plan, review stills, publish to the website, check it on a simulated phone, put prompts and clips on the Drive |
| Build chat | claude/continue-build | Merges everything, audit leftovers, touch stage 2, start-of-game polish |
| Boarding chat | claude/round-station | Station with every door into a real scene, then the 3D crew room |
| Flight chat | claude/twin-engines | Twin rear engines and side pods in space fights |
| Depot chat | claude/depot-comms | Wires the owner's Gemini art (set C, set S) as it arrives |
| Owner | (PC, phone, Gemini) | Art, music, phone test, APK |

## Day by day

### Tuesday 22 December (today)
- **Boarding chat:** the station remake. The ring keeps only painted textures and the 3D crew.
  The doors go to:
  - Operations → Ops, comms and history;
  - Personnel → Recruit;
  - Ship Yard → Hangar;
  - Trade Depot → Depot;
  - Foundry → the Depot refinery;
  - Airlock → launch;
  - Crew Quarters → the memorial wall and its list.
- **Flight chat:** twin rear flames, side pods that flare when manoeuvring, and handling that
  follows the engines. There are no new controls. A maths card per tier.
- **Build chat:** the audit leftovers:
  - P7: the touch pad must not cover CrewCreate;
  - P10: toasts and the COMMS button overlap other text;
  - P11: the star-map range circle and Sol label overlap;
  - P13: Title and Ending (seam, clipped portrait row, "Captain Captain").
- **Coordinator:** review each delivery, then publish one website build tonight if the station is
  ready.

### Wednesday 23 December
- **Build chat:** merge round-station and twin-engines, run every suite, then do touch stage 2:
  - pinch zoom and two-finger pan in boarding;
  - long-press for context actions;
  - the full-screen prompt on Android;
  - check every scene for missing touch buttons.

  Scene buttons stay at their current size (the owner's choice).
- **Boarding chat:** CrewRoom3D: crew choice and recruiting as a 3D room with the textured crew
  models, the post colours and the same camera style as the station.
- **Depot chat:** wire any Gemini art that has arrived:
  - start/: title, Vaurak slide, region maps, post-colour portraits, Vessa Gate;
  - colonies/: alien fighters, Federation slides, colony kit, memorial;
  - music/: the station hub track and the others.

  Any picture still missing keeps its current stand-in.
- **Coordinator:** publish in the evening, then check it on a simulated Pixel 7 and iPhone 13:
  Title → crew → station → every door → launch → fight → boarding.

### Thursday 24 December
- **Morning:** a whole-game autoplay audit (subagent), Title to Ending, with stills on the Core
  and Support tiers. Fix only blockers after that; no new features.
- **Afternoon:** the final website publish and checks on the simulated phones.
- **Evening (handover):**
  - every branch pushed and merged into continue-build;
  - docs/STATUS.md written: what works, branch map, test commands, open items, owner art still
    to come;
  - stills and clips on the Drive;
  - every chat reports "nothing unpushed".

### Friday 25 December
The reset. A new chat starts from docs/STATUS.md and this plan.

## What only the owner can do (please, before the 24th if you can)
1. **Gemini art.** The prompts are in the Drive docs START ART v2, SET C v2 and MUSIC:
   - start/: S1 title painting, S2 Vaurak slide, S4 six region maps, S5 four portrait sheets,
     S6 Vessa Gate;
   - colonies/: the alien fighters, the Federation slides C1/C2, C3, C4, C5, C7 memorial;
   - music/: M1 station hub first (it plays in the station), then M2–M5.
2. **Test on your real phone.** Do this after each evening publish (refresh the page). Tell us:
   - anything missing or too small;
   - whether it stutters;
   - how long the first load takes.
3. **Build the APK and the PC version on your PC.** Do this after the 24th publish; it can't be
   done here.

## Not in this plan (after the reset)
- More station look passes (hand-made textures per area, once the Gemini art is in).
- Bigger scene buttons (the owner said not yet).
- Improved Oort and Scavenger scout sheets.
- A 3D look for the star map.
- The Title and Intro motion beyond the P13 fixes.

## Rules every chat keeps
- UK English.
- Tiers are Support / Core / Stretch.
- Maths happens inside the scene, never as a quiz.
- Every planet uses planet.gdshader via PlanetShade.gd.
- Small commits on a branch, pushed. No pull requests.
- Only the coordinator pushes to master.
- Run `--import` after every merge, then every suite.
- Always say what could not be tested: a real phone, iPhone Safari, the APK, phone speed, the real
  music.
- No paid tools.
