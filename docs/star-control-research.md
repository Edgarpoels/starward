# Star Control II: how flight and ship fights work (research, 16 Dec 2026)

The owner asked for Starward's flight and ship fights to play like Star Control II (1992).
We copy the **way it plays**, not its art, ships, names or story. Everything we draw stays our own.

## What Star Control II does

### Ship fights ("melee")
- Seen from above. Two ships, one each side.
- Controls: **turn left / turn right, thrust forward, fire main weapon, use special**.
  You point the nose and push, so you are always steering a ship, not a cursor.
- Ships have **inertia** and a **top speed**. Only a close pass round the planet (a gravity
  slingshot, "gravity whip") lets you go faster than the top speed.
- **Crew are the ship's hit points**: each hit kills crew, and at zero the ship is lost.
- An **energy battery** powers weapons and specials and recharges on its own,
  so you cannot fire for ever.
- The arena **wraps round**: fly off one edge and you come back on the other.
- A **planet sits in the middle**. Its gravity pulls you in, and hitting it badly damages you.
- **Asteroids** drift through and hurt you if you hit them.
- The **camera zooms** in and out to keep both ships on screen. It is close when they are
  near and far when they are apart. The original had stepped zoom; the 3DO version had smooth zoom.
- A status column at the side shows each ship's crew and energy bars.

### Flying inside a star system
- A top-down map: the sun in the middle and each planet on its orbit, drawn as a ring.
  Flying inwards opens a closer view of the inner planets.
- To **enter orbit, you fly into the planet.** No menu.
- Enemy ships show as icons on the map. They can turn up in hyperspace, in a system or
  in orbit. They come after you, but you can see them coming and steer round them.

### Between the stars (hyperspace)
- A separate map with stars shown as dots. Fly over a dot to enter that star system.
- Fuel is used by distance flown (1 unit per 10 units of distance in Star Control II).
  The star map shades how far your fuel will take you. If you run out, a trader comes and sells you fuel.
- Hostile ships roam there too.

### Pacing at the start
- The game starts in our own solar system with time to look round before any fight.

## What this means for Starward
1. **Fights:** turn and thrust controls, wrap-round arena, planet with gravity and slingshot,
   asteroids, zoom camera, crew and energy bars at the side. The engine flame grows with
   thrust, so you can see the power. Our shields, lasers, missiles, hailing and boarding stay.
   Their physics stays real (inertia, 1/r² laser, Δv).
2. **Solar system flight:** turn and thrust controls, orbit rings drawn, fly into a world to
   orbit it, and contacts you can see and outrun.
3. **No fight on the first trip out of the spaceport.** Hostile ships only come from the second
   trip onwards, and they give up if you get away.
4. Hyperspace travel between stars comes next. The owner wants to look at it after this.

## Sources
- Star Control II manual (archive.org text): https://archive.org/stream/starcontrol2manual/Star%20Control%202%20Manual_djvu.txt
- Ultronomicon, Super-Melee: https://wiki.uqm.stack.nl/Super-Melee
- Ultronomicon, Fuel: https://wiki.uqm.stack.nl/Fuel
- Ledmeister, Super Melee guide: https://ledmeister.com/supmeler.htm
- Star Control II (Wikipedia): https://en.wikipedia.org/wiki/Star_Control_II
- Ur-Quan Masters discussion on the zoom camera (Hacker News): https://news.ycombinator.com/item?id=30066445
- Ur-Quan Masters v0.7.0 manual (German), zoom setting and planet collisions: http://www.gdp-gameware.de/downloads/UQM-Bedienungsanleitung%200.7.0.pdf
