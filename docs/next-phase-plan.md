# Next phase: owner's direction (20 Dec)

What the owner asked for, and who builds it. UK English; tiers Support / Core / Stretch;
maths inside the scene, never as a quiz.

## 1. Space battles: naval tactics and collisions (fight session)
- **Collisions:** two ships that touch collide. Model it as a 2-D elastic collision
  (momentum and kinetic energy conserved):
  v1' = v1 − (2 m2 ÷ (m1 + m2)) × ((v1 − v2)·n) n, and the same for ship 2 (n = unit
  line between centres). Damage on **both** ships, from the energy of the closing speed
  along n: E = ½ μ v_rel², with μ = m1 m2 ÷ (m1 + m2). Shields soak first and are
  most likely wiped out; the rest goes to the hull. The lighter ship is thrown further.
  The working shows on a [?] card (Support: words; Core: the momentum line;
  Stretch: the energy line and both new speeds).
- **No "sit on top and fire":** ramming costs you as much as them, and weapons have
  firing arcs plus a minimum and an optimum range. Point-blank is inaccurate and
  risks a collision.
- **Naval-battle feel:** the skill is manoeuvre. Keep your guns bearing at their best
  range while staying out of the enemy's arcs (crossing their T, keeping the range
  open, using the planet). The enemy doctrines already in place (per race) stay.
- **FTL-style room combat is removed from ship battles.** The fight is decided in
  space. Boarding happens only after shields are down, in the boarding mode (§2).

## 2. HD-2D assets: boarding and ruins only (boarding session: **plan first**)
- **Boarding = an RTS isometric mode.** Select squads, give move/attack orders, use cover,
  doors and chokepoints. Pause and give orders. No room-targeting with ship weapons.
- **Exploring ruins:** Forebear and alien ruins on planets as dungeon maps
  (rooms, corridors, doors, traps, artefacts, environmental hazards) with a fog-of-war
  map that fills in as you explore (proper dungeon mapping).
- Owner wants a plan for this before building: controls, camera, squad orders,
  map generation, how ruins tie to artefacts, licences and the story, tiers, and what
  to reuse from the current CloseCombat/HD-2D code.

## 3. Scale: ship ⊃ lander ⊃ rover (flight session)
The ship carries the lander, and the lander carries the rover. Wherever two appear
together (docking, launch to orbit, landing), sizes must match: the ship clearly bigger
than the lander, and the lander bigger than the rover. Use one shared table of lengths
in metres. Today the docking lander looks the same size as the ship.

## 4. Ships of every race: scout, frigate, battleship (fight session)
- Every race gets three classes, **scout, frigate, battleship** (today's early,
  middle and late contacts map onto these), plus civilian **traders**.
- **Around Sol** you meet mostly scouts and traders. Frigates appear further out, and
  battleships guard home systems and frontiers.
- **Difficulty rises with distance from Sol**, like a modern RPG's zones. The star map
  shows a danger level per region.

## 5. Frontiers, stances and alliances (new lane: story and diplomacy)
- Each race has a **territory** on the star map, and its **frontier** is discovered
  and charted as you explore (mapping the frontiers is a goal in itself).
- Each race has a **stance** towards Sol: neutral, defensive or aggressive. It can
  change with your actions (trade, help, fights, gifts of artefacts).
- **Everyone is trying to solve the mystery** of the wave; some want to gain an advantage
  (control of the Kindling, Forebear tech).
- **Alliances:** with some races or all of them. Allies share charts, trade at better prices,
  send help in fights, and open their artefacts and quests.

## 6. Colonies: Sol's sphere of influence (new lane)
- Resources gathered (ores, refined products, parts) build **colonies** on suitable
  worlds (biomes and the habitability science already in the game).
- Colonies grow and supply fuel, parts and crew, and they extend Sol's **sphere of
  influence** on the star map, which in turn affects race stances (expansion can worry
  the defensive races).
- Maths in the scene: supply and demand, growth rates, and travel time vs distance.

## 7. Story: why the old Galactic Federation fell (proposal, for the owner to confirm)
- Long ago a **Galactic Federation** of the old races (Aethel, Sylvari, Oort, Krellid and
  others) shared Forebear knowledge and kept the peace. Sol was a young, distant member.
- About two centuries ago the Federation **crumbled**. Members fought over Forebear relics
  (the Vaurak and the Pyre wanted the Kindling's power), trust broke, trade routes went dark,
  and each race pulled back behind its own frontier. Sol was cut off: the **Union** is
  what's left of Sol's Federation government.
- Now the leftovers of Sol are starting to **expand** again, and just then the flare
  wave begins. Old rivals, old debts and old secrets of the Federation come back, and
  the Federation's archives, scattered in ruins, hold clues to the Kindling.
- Ties into the game: the Federation skiff, ruins as dungeons (§2), artefacts, alliances
  (§5) that echo the old Federation, and a possible ending that rebuilds it.

## Order
1. Fight session: collisions and naval tactics (§1), ship classes and zones (§4).
2. Boarding session: write the RTS boarding and ruins plan (§2) for the owner.
3. Flight session: scale fix (§3).
4. New lane: frontiers, stances, alliances, colonies, Federation story (§5–7),
   once the owner confirms the story.
