# A look to keep: Alderfall (for a future game, and for Cloudy Mountain)

Saved on 27 December 2026 because the owner likes it. **Inspiration only.**

- Play it: https://toltecs101.github.io/alderfall/ · code: https://github.com/Toltecs101/alderfall (studied at commit 423c726)
- **It has no licence.** Do not copy its code, pictures, characters, names or map. This page describes how it works, in our own words, so we can
  make our own. Free to use: the tool it was built with, HD-2D World Builder (MIT), and three.js (MIT).
- Studied by reading the code and looking at its pictures and trailer. Not played or run.

## The look in one line
Small, bright, crisp pixel people in a softly lit 3D model town: autumn colours, warm lamps, dark blue night, a blurred background.

## How the characters are drawn
- Tiny: movement cells of 48 x 40 pixels, with the feet always on one marked spot. Action cells are wider (80 x 56) to leave room for a swing.
- About 40 to 48 colours each. Every pixel is fully there or fully clear, never half see-through. A dark outline all round.
- Big head, about half the height, tiny body. **Each one has a shape you know at once:** fox ears and tail, a mushroom cap, a straw hat, a bee.
- Shown with hard pixel edges, never smoothed.

## How they are animated
| Move | Pictures | Time for each (thousandths of a second) |
|---|---|---|
| Standing | 8 | 160 |
| Blinking | 8, one round in every three | 160 |
| Walking | **only 4**: step, together, other step, together | 120 at normal pace |
| Running | 8, leaving the ground twice | 75 at normal pace |
| Hitting | 7 | 90, 140, **45, 60**, 130, 90, 90 |
| Special | 8 | 90 to 120 |
| Jumping | 6 | 80, 70, 90, 110, 90, 110 |
| Being hurt | 4 | 70, 120, 110, 90 |

What makes so few pictures feel alive:
1. **Feet follow the ground.** The next walking picture comes after a set distance, not a set time, so feet do not slide at any speed.
2. **Uneven timing in a hit:** a long wind-up, a very fast swing, a long hold at the end. This matters more than extra pictures.
3. **Hair, ears and tail move after the body,** and keep moving gently while someone stands still.
4. **Light trails and glowing balls are painted into the pictures** for the hit and the special.
5. **The shadow shrinks when they jump.** Each picture has a number for how high the feet are.
6. **Nobody moves in time with anybody else:** each person starts at a different moment.
7. Four ways to face for walking; only left and right for fighting, which halves the drawing.
8. A partner starts the same special or jump a tenth of a second later.

## How the world gets its look
- Real 3D ground, houses, bridge and stairs, in simple shapes, with small pixel pictures on them. Trees and people are flat pictures.
- Those pictures (stone, roof tiles, windows, leaves) are drawn by code from short lists of colours, dark to light, with a little randomness.
- Camera: high and far away with a narrow view (about 29 degrees), which makes it look like a model village.
- **Three layers of light on every lamp:** the glowing lamp, a soft halo that flickers slightly, and a warm pool on the ground.
- Day to night slides one number: sun from pale gold to blue and about a third as strong, sky bluer, fog from sand to navy, lamps brighter.
- Finishing touches: blur in front of and behind the players, a soft glow on bright things, faint sunbeams, darker corners.
- Always something moving: leaves, sparks, chimney smoke, spray, a mill wheel, a rocking boat, a rippling reflection.
- A pale ghost of the two heroes shows when something hides them.

## How it plays
Tap to walk, drag further to run; tap a place on the map to go there; one button for day or night; a tour that walks itself. The partner follows the
leader's own path and steps aside when the leader turns back.

## Which parts to take
- **A flat 2D game (such as Cloudy Mountain):** all of the character and animation notes, lamp halos and light pools (add them over the picture),
  one day-to-night colour change, leaves and smoke, shadows that shrink. Leave out the 3D camera, reflections and depth blur.
- **A new game in this style:** start from HD-2D World Builder, and test early on a phone. Each frame draws the scene, blurs it twice and mixes
  it, and redraws the reflection about 15 times a second, which is heavy.
- **Starward:** nothing now. Its people are 3D.
