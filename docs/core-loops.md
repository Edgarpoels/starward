# Project Starward: core loops

Written 16 Dec 2026, to check the game against the "core loop" idea: what the player does again and again, what they get back, and what new goal it opens.

## The one loop to keep

If only one system could stay, keep **Survey → land → find → bring back → upgrade**. Everything else (story, combat, comms) gives reasons to go round it.

```mermaid
flowchart LR
  A[Pick a star on the map] --> B[Scan from orbit:<br/>gravity, air, terrain]
  B --> C[Choose landing site<br/>on the Mercator map]
  C --> D[Drive the TV:<br/>pulse, mine, net, dig]
  D --> E[Back to the lander,<br/>launch with cargo]
  E --> F[Sell / refine at port]
  F --> G[Buy upgrades:<br/>tracks, jets, pontoons, mortar]
  G -->|new worlds now reachable| A
```

Why this loop works for a STEM game: every step has a real calculation the player can see through [?] cards (orbit, gravity, friction, fuel mass, price × purity). The maths is the tool you use to win the step, not a test.

## Three time scales

| Scale | Loop | Feedback | New goal it creates |
|---|---|---|---|
| **Short** (seconds) | Steer the TV, jump with jets, fire the mortar, drill | Wheelspin, dust, landing bump, ore count rising | "Can I get up that slope?", "Where is the next deposit?" |
| **Short** (seconds) | Combat: send crew, power systems, aim at rooms | Shields soak, fires, breaches, room bars | "Knock out their weapons before mine go" |
| **Medium** (one trip, 5–15 min) | Survey a system, land 1–2 times, sell | Cargo value, new creature, artefact, clue | Pay for a part, reach a farther star |
| **Long** (hours) | Follow the flare wave to its source, learn languages, build standing | Story beats, endings, bestiary, ship parts visible on the hull | Beat the wave before it reaches Sol |

## How the loops feed each other

```mermaid
flowchart TD
  M[Money] -->|buys| U[Upgrades]
  U -->|let you land on| H[Harder worlds:<br/>high g, seas, lava]
  H -->|give| R[Rarer ore, new species]
  R -->|sell for| M
  H -->|risk| D[Damage]
  D -->|costs| M
  W[Wave timer] -->|pressure| T[Fewer days per trip]
  T -->|choose| H
  S[Story clues] -->|point to| H
```

- **Positive loop:** money → upgrades → richer worlds → more money. Without a brake, this snowballs into "everything is easy".
- **Brakes (negative loops):** repairs cost money; heavier cargo makes the TV slower and launch fuel dearer (rocket equation); the wave timer limits trips; harder worlds hurt more.

## Risks to watch (from the playtests)

| Risk | Where | What we do |
|---|---|---|
| Busywork: mining the same rock over and over | Rover | Deposits differ by terrain (mountains purer, valleys buried); the seismic mortar finds hidden ones; ore makes the TV heavier, so trips stay short |
| Number inflation: prices running away | Port | Prices are fixed per mineral × purity; Stretch sells for less; upgrades open *new places*, not bigger numbers |
| No real choice | Landing | The landing site now matters: shore lets you pump fuel, mountains are rich but steep, valleys hide ore, seas block landing |
| Dead time | Travel | Comms, quests and quakes happen on the way |
| Too hard / too easy | Whole game | Support / Core / Stretch: wave days 560 / 450 / 380, start money, damage taken, sale prices, TV grip and jets |

## What to check in playtests

1. Does the player **choose** a landing site on purpose, or just click the first one? (Watch for the hover tooltip being read.)
2. After a trip, does the player **want** to go again, and do they know what they will buy next?
3. Do the [?] cards get opened when something goes wrong (wheelspin, failed jump)? That is the maths being used, not taught.
4. The test pilot (`--autoplay --explore`) prints a rover summary per terrain class: time, distance driven, deposits mined. If one class always gives up or always wins, rebalance it.

## Tools for this

- **Mermaid** (diagrams above): renders on GitHub and in many editors. Text only, so it lives in the repo.
- **LOOPY** (ncase.me/loopy): handy for sketching the money → upgrades → harder worlds loop. It shows the shape of a loop, not exact numbers.
- **Godot demo projects**: for reference only. Our physics is our own.

Made by DNEP Education
