# Landing physics: how gravity and air change a landing

This note covers the research behind the descent screen, `OrbitalScan.gd`, and the
physics code in `PhysicsEconomy.gd`: `lander_step`, `scale_height_m`, `rho_at`,
`terminal_velocity`, `surface_wind_ms` and `landing_difficulty`.

## Gravity

- **Weight is `m × g`.** The engine must beat it, and the game shows the ratio as
  **engine/weight** (thrust-to-weight ratio, TWR). The spare push you have for braking is
  `F/m − g`.

  | Body | g (m/s²) | Engine/weight |
  |---|---|---|
  | Moon | 1.62 | about 4.6 |
  | Mars | 3.72 | about 2 |
  | Ceres | 0.28 | about 27 |

  On Mars the lander has much less spare power, so the pilot must start braking far
  earlier. The demo autopilot works this out from its real stopping distance,
  `v² = 2·a·h`.
- **Strong gravity** means faster falls, more fuel burnt just holding yourself up
  ("gravity losses"), and less time to correct mistakes.
- **Weak gravity** (Ceres, small moons) works the other way. Every burn lifts you, so you
  must lean far over to brake sideways, and the landing is slow and patient. Low gravity
  and no air also leave rugged ground, so the generator makes small worlds rougher.

## Atmosphere

- **Drag:** `F = ½ ρ v² Cd A`. It always pushes against your motion *through the air*.
- **Density falls with height:** `ρ(h) = ρ₀ e^(−h/H)`, where the scale height is
  `H = RT / (M g)`. That gives about 8.4 km on Earth and about 11 km on Mars.
  `M` is the average molar mass of the air, worked out from its gas mix.
- **Terminal speed:** the steady falling speed where drag equals weight,
  `v_t = √(2mg / (ρ Cd A))`. For the 60 t lander:

  | Air | Terminal speed | What it means |
  |---|---|---|
  | Vacuum (Moon, Ceres, Europa) | none | Only the engine slows you. |
  | Mars (ρ ≈ 0.02) | about 680 m/s | Drag is almost useless near the ground. |
  | Venus (ρ ≈ 65) | about 18 m/s | The air alone nearly lands you; Venera probes used a drag plate. |
  | Titan (ρ ≈ 5, g 1.35) | about 25 m/s | Huygens drifted down under parachutes for about 2.5 hours. |

- **Thin air is the worst case.** Mars air is thick enough to heat a spacecraft on entry
  but too thin for parachutes alone, so real missions stack a heat shield, a parachute,
  retro-rockets, and airbags or a sky crane. NASA's "seven minutes of terror" are that
  sequence, and about half of all Mars landing attempts have failed.
- **Wind:**
  - Wind pushes through drag on the *relative* velocity, so its force grows with density.
  - Thin air gusts fast but pushes weakly; thick air moves slowly but drags you along hard.
  - The game's gust strength is `12 / (1 + p^0.6)` m/s.
  - Dust and gusts also make the landing radar's job harder.

## Where to land (no pads)

Real landers have no pads. They pick ground the vehicle can tolerate.

- **Slope:** the lander's legs cope up to about 12° (an Apollo-era design figure), and
  under 8° is comfortable.
- **Rocks and holes:** a boulder under one foot can tip the lander. The game measures
  "roughness" as the biggest bump between the feet.

Modern landers scan for these hazards with lidar or stereo cameras and steer to the
flattest, smoothest spot (hazard detection and avoidance). The game's **landing radar**
does the same. Below 900 m it paints:

- green: slope ≤ 8° and bumps ≤ 4 m;
- gold: slope ≤ 12° and bumps ≤ 8 m;
- nothing: too steep or too rocky.

Terrain is procedural for every world and site:

1. The base comes from the galaxy's height noise.
2. A ruggedness factor is set by gravity and air.
3. Boulders are added.
4. One to four natural flats are carved in, some of them slightly tilted.

The radar then finds the safe stretches honestly, from the slopes and bumps.

## Touchdown rules

| Result | Condition |
|---|---|
| Soft | under 4 m/s down, under 3 m/s sideways, tilt ≤ 12°, slope ≤ 12° |
| Hard (legs damaged) | anything worse, up to the crash limits |
| Crash | over 10 m/s down, over 6 m/s sideways, tilt > 26°, or slope > 20° (tips over) |

## Difficulty stars (1–5)

`g / 2.5`, then:

- +2 if engine/weight is under 1.5;
- +1.5 for thin air (0 < p < 0.1 bar);
- +0.5 for thick air.

Results: Moon ★, Ceres ★, Europa ★, Mars ★★★.

## Sources

- [ESA: the hazards of landing on Mars](https://exploration.esa.int/web/mars/-/58307-the-hazards-of-landing-on-mars)
- [CORDIS: why is it so difficult to land on Mars?](https://cordis.europa.eu/article/id/429231-trending-science-why-is-it-so-difficult-to-land-on-mars)
- [Phys.org: the challenge of landing heavy payloads on Mars](https://m.phys.org/news/2019-03-incredible-heavy-payloads-mars.html)
- [NASA APOD: Perseverance's seven minutes to Mars](https://science.nasa.gov/image-article/apod-2021-february-16-perseverance-seven-minutes-to-mars/)
- [NASA/JPL: real-time hazard detection for landers](https://esto.nasa.gov/conferences/nstc2007/abstracts/Huertas.htm)
- [JPL robotics: landing hazard detection](https://robotics.jpl.nasa.gov/what-we-do/applications/landing/)
