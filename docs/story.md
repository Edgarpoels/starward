# Project Starward — story bible (overnight draft, 15–16 Dec 2026)

Built from the owner's brief (`Starward brief (Godot 4 v3).pdf`). The **shape** follows the
classic open-galaxy adventure the owner named (Starflight on the Genesis): you start at a
home spaceport with a ship and a crew, roam freely, and the story is a trail of **clues**
you piece together from **alien conversations, ruins and science** while a **spreading
threat runs on a clock**. Nothing is a straight corridor: you can go anywhere, but the
clues tell you where it is worth going. Every name, race, place and line here is our own.

## The premise — "the Kindling"

Stars are flaring, one after another, in a wave spreading out from the Galactic Core at
far faster than light. Each flare strips the atmospheres of the planets round that star.
Science can measure the wave: its speed, where it started, and when it will reach Sol.

The cause: the **Kindling**, a stellar-ignition array built by the vanished **Forebears**
near Sagittarius A\*. It was built to restart dying stars. It has misfired and is now
"restarting" healthy ones. The **Pyre-Swarm**, machine-insects that feed on the flares'
energy, have nested round it and guard it.

## The clock

- The flare wave reaches Sol on **day 900** (ship days). The top bar always shows it.
- Days pass with FTL jumps (charge time + jump), sub-light travel and time at the Spaceport.
- If day 900 passes: the **Long Night** ending (soft bad end). Earth survives in shelters;
  you can keep playing, but the best endings are closed.
- The countdown is itself a maths object: the [?] card shows distance ÷ wave speed.

## Acts

1. **Sol (tutorial act).** Commission, first contracts, mining, the first alien contact
   (a Krellid hive tender). Operations briefs you on the flares. Science finds the first
   clue — the flare light curves are *identical*, so the flares are not natural.
2. **The Orion Spur.** Through the Continuum Flux wormhole beyond Neptune. Krellid,
   Sylvari and Oort space. You learn languages, trade, rescue, and gather the first half
   of the clues (wave speed and origin, the Forebear ruins).
3. **Perseus and Scutum–Centaurus.** Vaurak toll gates and Aethel observatories. The
   Aethel know what the Forebears built; the Vaurak know the way through the Core's
   wormholes. You must deal with both.
4. **The Core.** The Pyre-Swarm and the Kindling. One of four endings.

## Clue chain (each clue is a card in the Captain's Log)

| id | how you find it | what it says |
|---|---|---|
| `flare_curves` | Science scans 3 flaring stars | The light curves match exactly: something *made* these flares. |
| `wave_speed` | Scan flares at 2 known distances and dates | Speed of the wave = distance ÷ time. Gives the day it reaches Sol. |
| `wave_origin` | Plot 3 flare dates on the star map | The wave fronts are circles centred on the Core. |
| `forebears` | Sylvari elders (needs 50% Sylvari words) or a ruin on a Spur world | A people older than every race built machines that "breathe fire into old stars". |
| `ark_rumour` | Oort traders (any standing) | The Oort fled once before; they know which worlds survive flares. |
| `toll_way` | Vaurak clan chief (Allied, or pay the toll) | The only safe path into the Core is through their gate wormholes. |
| `array_purpose` | Aethel observatory (decode the spectral cipher) | The Kindling restarts dying stars. |
| `array_fault` | Aethel archive + a Forebear ruin in Perseus | Its targeting has drifted; it now fires at healthy stars. |
| `resonance` | Decode a Pyre hail (resonance cipher) | The Pyre are drawn to the array's pulse; a matched counter-pulse stuns them. |
| `damping` | 8 flare scans + 4 samples + `array_fault` | A damping payload tuned to the array can stop it safely. |

## Four endings (from the brief)

1. **Scientific Cure** — scan 8+ flaring stars, collect 4 samples, find all five core clues,
   build the damping payload at the Spaceport, deliver it to the Kindling.
2. **Galactic Coalition** — understand 5 alien languages (80%+), be Allied with 4 races,
   hold 3 core clues: the allied fleets escort you to the array and shut it down together.
3. **Industrial Monopoly** — net worth 250,000 MU: fund Project Ark, a fleet of shielded
   habitats. Earth is saved, but the stars keep burning (bittersweet).
4. **Core Breakthrough** — decode the Pyre resonance, hold 3 core clues, defeat the Pyre
   flagship in close combat and shut the array down by force.

## Talking to aliens

- Every race speaks its own language. At first their words come through as their own
  syllables (Krellid clicks *tik ka ix*, Sylvari *ael wyn*…). Understood words show in plain
  English; the rest stay alien. **You understand a race at the fraction in your lexicon.**
- The lexicon grows with every conversation: base amount × your Comms officer's skill ×
  that officer's race learning rate. A crewmate *of that race* understands it fully.
- Some races talk in codes, which you solve **inside the conversation**:
  - **Krellid** hail with number sequences and ratios (continue the sequence).
  - **Aethel** talk in spectral lines / binary (read the line pattern).
  - **Pyre** never talk until you crack the resonance cipher (a frequency ratio).
- **Encounters**: some ships hail you first (a chance for diplomacy). Silent ships show as
  sensor contacts closing in that do not answer; then shields go up and the attack starts.

## Decisions Fable took overnight (owner to review)

- Story name "the Kindling", the Forebears, the day-900 clock and the Long Night ending.
- Crew may be any of six races (all but the Pyre). Lore: the Spaceport's Exchange Wing
  hosts aliens who fled the flares through the Flux.
- Endings' numbers scaled down from the brief to fit a first playable game (8 flare scans,
  not 15; 250,000 MU, not 1,000,000). Easy to tune in `StoryState.gd`.
