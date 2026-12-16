# Starward: night of 16 Dec 2026

Fable built everything in `docs/next-features.md` overnight. All of it is committed locally and nothing is pushed.

## What is new

| Feature | Where to see it |
|---|---|
| 15 world types, real and predicted. Gravity comes from size and density; temperature comes from the star, the distance and the greenhouse effect. | Star map orbit buttons, then the orbital scan (Analyse page) |
| 10 new Sol worlds with real data: Mercury, Venus, Io, Ganymede, Callisto, Saturn, Titan, Enceladus, Neptune and Triton | Sol on the star map |
| Weather (dust, storms, methane rain, acid, plumes, geysers, ash) and quakes. You get a P-wave warning, then the S-wave, and the gap between them gives the distance. Io is very active; the Moon is calm. | Rover on any world |
| 190 faint stars, so 226 in all | Small dots on the star map |
| Survey log: tag each world HABITABLE or HOSTILE. The Colony Office pays for the data, and a wrong tag costs you. | Orbital scan, then the Spaceport Trade Depot |
| COMMS (C key): inbox, 16 side quests and the archive | Top strip, COMMS |
| 9 creatures, 9 artefacts and 9 history paintings (Gemini) | Rover; COMMS, then ARCHIVE |
| Workshop: refine ore by mass fraction, then build parts | Spaceport Trade Depot, below the cargo |
| Tilted close-combat view (trial) | Close combat: press V or the VIEW key |
| Ship upgrades drawn on the hull | Flight, encounters, close combat and the Shipyard |

## Replays (test pilot)

- `-- --autoplay`: the story route only. It reached the Breakthrough ending on day 119 with 0 script errors.
- `-- --autoplay --explore`: surveys every world, detours to faint stars, lands, catalogues creatures, mines, sells data, refines and builds. It reached the ending on day 132 with 0 script errors. It found all 9 creatures and 5 artefacts, and finished 9 of the 16 side quests.

- Replays 4 and 5 ran after the fixes:
  - The plain test pilot reached the ending on day 110 with 16,600 MU.
  - The explorer reached it on day 131 with 78,000 MU, 0 script errors, 10 habitable worlds found, all 9 creatures, 5 artefacts and 11 of the 16 side quests.
- The explorer ends rich (about 25,000 MU from survey data and about 30,000 MU from side quests). That money buys the top ship parts (class 5 costs 24,000–45,000 MU), so it was left as it is. Lower the quest rewards in `src/data/quests.json` if it feels too easy.

### Fixed because of the replays

- Ore could spawn under the HUD, where the rover cannot drive.
- A history scene did not pause the world behind it, so creatures could still bite.
- No lava worlds were ever made. 30% of stars now have a scorched inner world.
- Living worlds were often below 0 °C, so no world ever counted as habitable. Living worlds are now kept mild (4–28 °C).
- Survey data paid too much: 54,000 MU in one run. The prices are lower now.

## For the owner to decide

- Keep the tilted view? It is a trial: it only tilts the deck and raises the walls.
- Survey prices: scan 50, analyse 80, land 200, correct habitable tag +1,200, correct hostile tag +50, wrong tag −300.
- Should creatures live on Titan? They do now (speculative "methane life").
