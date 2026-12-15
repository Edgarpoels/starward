# Overnight build — plan and every decision Fable took (15–16 Dec 2026)

The owner asked for the whole back end to the end of the story, built without questions until
9 a.m., with Fable playing the game to find bugs and balance. Every choice the owner did not
make is listed here so it can be changed in the morning.

## Order of work
1. Bigger crew + zoom in close combat (done before the night).
2. Story bible (`docs/story.md`) — shape from Starflight (Genesis), all content our own.
3. Character creation with race portraits and colours.
4. Real crew sprites (owner's request at bedtime: "they don't look like human beings").
5. Training, experience and skill levels.
6. Alien talk, translation, ciphers; hail-first vs silent attackers.
7. Galaxy: star map, FTL, wormholes, clock, clues, endings.
8. Play it (autoplay bot), fix, balance.
9. Report.

## Decisions (change any of them)

### Story
- The cause is **the Kindling**, a Forebear stellar-ignition array near Sagittarius A* whose aim
  drifted. The Pyre-Swarm feed on its pulse and guard it. (From the brief's "stellar-ignition array".)
- **Clock: the wave reaches Sol on day 450.** Started at 900; the test pilot reached the Core by
  day 87, so 900 left no pressure. A human will be 3–4× slower than the bot.
- Missing the clock gives **the Long Night** (soft bad end: you can keep flying).
- Endings scaled down from the brief for a first version: Cure needs 8 flare scans (not 15) and
  4 samples; Monopoly needs 250,000 MU (not 1,000,000); Coalition needs 5 languages + 4 allies.
- **Breakthrough**: cracking the Pyre resonance stuns their ships. Ordinary Pyre ships drift away
  stunned; the **flagship** loses shields, engines and guns for about a minute — you match
  speed, grapple and **board it** (close combat), which fits the ending text. Shooting it down
  also works but takes a strong laser.

### Crew
- Crew can be any of 6 races (all but the Pyre). Lore: aliens who fled the flares live in the
  Spaceport's Exchange Wing.
- Every officer has all 5 skills, levels 1–10, ceiling = race cap ÷ 25. XP from duty goes to the
  skill of their post. `skill(role)` keeps the old meaning so nothing else broke.
- **An officer of a race translates that race perfectly** (and counts as a language for the
  Coalition). This makes crew choice matter a lot — on purpose.
- Crew sprites: Blender renders of one humanoid body (head, hair, shoulders, arms, legs, boots),
  tinted per person. Sylvari, Vaurak and Aethel use it with race skin + horns/glow; Krellid, Oort
  and Pyre keep their own drawn alien shapes for now.

### Languages
- Unknown words show as the race's own syllables; numbers always show (they are universal).
- Learning: 2.2% × (0.6 + 0.2 × Comms level) × race speed per line, **at most 9% × that per
  conversation** (stops farming by asking the same thing again). Takes many meetings.
- A clue only counts when you understand enough of their words (each topic has a level).

### Galaxy
- Sol neighbourhood uses **real stars** with real distances (Alpha Centauri 4.37 ly, etc.).
- Alien regions sit at their real distance from the Core (for the wave); inside a region the
  chart is game-sized so a starting ship (8.6 ly range) can hop between stars.
- FTL: 0.3 t fuel per ly, ½ day to charge + ¼ day per ly. Wormholes 2–4 days.
- Away from Sol: friendly aliens **sell fuel** (price depends on standing); Earth's Science
  Council **wires grants** for flare scans (1,500), ruins (2,000) and samples (1,200), so a
  career can continue far from home.
- New planets borrow the look and minerals of the Moon, Mars, Ceres or Europa.

### Encounters
- Talking ships send an INCOMING HAIL first. Silent ships close in for about 7 s (or to 330 m),
  then shields up and attack. Hailing them gets "no reply". You can hail the Pyre (the pulse).
- The Vaurak Clan Gate stops you unless your Vaurak standing is 20+: pay the toll, talk, or fight.

### Testing
- The autoplay bot (`-- --autoplay`) skips the landing and mining mini-games (it drives the rover
  straight to ruins and life) and saves to a separate test slot, never the real save.

## Playtest results (autoplay bot, 13 full runs)
- Final run: Title → crew → intro → Sol → Continuum Flux → Krellid, Aethel, Sylvari, Vaurak
  regions → Clan Gate → Core Gate → the Kindling → resonance stun → board the flagship →
  **Breakthrough ending on day 112 of 450**, 8 of 9 clues, hull 100%.
- Bugs found and fixed by playing: unarmed ship lost to drones; no money outside Sol; bot loops;
  language learned far too fast (63% after one talk); Core Gate unreachable (needed the Clan road);
  regions not connected at starting range; flagship impossible (800 MJ hull, 14 crew); flagship
  still firing inside close combat while stunned; won boarding fights never continued (test
  pilot only); intro could read past its last slide; crash flying in Sol after the star map.
- Not yet proved by the bot (it doesn't trade or mine): **Cure** (payload costs 50,000 MU — the bot
  had about 19,000 by day 112), **Coalition** (5 languages; the bot reached about 50% in its
  best), **Monopoly** (250,000 MU looks too high: the bot earned about 170 MU a day).
  These three need a human play-test and probably cheaper targets.
- The bot plays about 4× faster than a person, so a human career is roughly 300–450 days: the
  450-day clock should feel tight but fair.

## Videos and stills (docs/)
intro.mp4, alien-talk.mp4, star-map.mp4, boarding-fight-inside.mp4, crew-create.png,
alien-talk.png, star-map.png
