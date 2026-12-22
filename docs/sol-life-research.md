# Could anything live there? Life in our Solar System (for the game)

Owner's choice (22 Dec): in our own Solar System, life is **predicted only**. Nothing has been
found beyond Earth, so every creature the game shows in Sol is labelled "(predicted)" and its
card says which real idea it is built on. Other star systems keep their own invented life.

How the game uses this: each species in `src/data/life.json` lists the Sol worlds where real
science supports it (`"sol": [...]`). A Sol world shows only those species; a world with none
shows none. Worlds that may hide an ocean too deep to reach carry an `"ocean"` note in
`src/data/sol_bodies.json`, which the life scanner reads out.

## The candidates, best first

| World | Why scientists think life is possible | What the game shows |
|---|---|---|
| **Europa** (Jupiter) | A salty ocean under 15–25 km of ice, in contact with rock; tides heat it, so there may be hydrothermal vents. Possible water plumes (Hubble). Europa Clipper (launched 2024) will look. | Vent spire colony, spire grazer, pale ice worm — all predicted |
| **Enceladus** (Saturn) | Geysers spray its ocean into space; Cassini found salt, silica (hot water on rock), hydrogen (food for microbes), organics and phosphates (2023). | Vent spire colony, spire grazer, pale ice worm — predicted |
| **Mars** | Lakes and rivers 3–4 billion years ago; organic molecules in old mud (Curiosity); salty brines can stay liquid below 0 °C; methane comes and goes. Any life now would be microbes underground. | Brine-seep mat — predicted (needs a painting) |
| **Titan** (Saturn) | Lakes of liquid methane and rich organic chemistry; an ocean of water deep below. Life in methane would need very different chemistry (azotosomes idea, 2015, now doubted). Dragonfly lands in 2034. | Methane crawler — predicted |
| **Venus** (clouds) | 50–60 km up it is near 30 °C and 1 bar, but the droplets are sulfuric acid. A 2020 claim of phosphine is still debated. | Acid mote swarm, seen from orbit — predicted |
| **Jupiter, Saturn, Uranus, Neptune** (clouds) | Sagan and Salpeter (1976) imagined floaters, sinkers and hunters in the clouds. No evidence; a thought experiment about what would be needed. | Drift bladder, sink seed, cloud hunter, seen from orbit — predicted |
| Ganymede | An ocean about 150 km down, but probably sandwiched between ice layers, so it may never touch rock. | Nothing on the surface; the scanner explains the deep ocean |
| Callisto | A possible salty ocean 100+ km down, with little heat. | Nothing; ocean note |
| Ceres | Brine from about 40 km down reached the surface at Occator crater recently. | Nothing; ocean note (a weak candidate) |
| Dione, Mimas, Titania, Oberon, Triton, Pluto | Gravity data or models hint at deep oceans (Mimas's was found in 2024 and may be too young). | Nothing; ocean notes |
| Moon, Mercury, Io, Callisto's surface, the small moons | No liquid water, or far too hot, cold or irradiated. | Nothing |

## Sources to read with students

- NASA Astrobiology: "Ocean worlds" and Europa Clipper mission pages.
- Cassini results on Enceladus (salt, silica, hydrogen 2017; phosphates 2023).
- Curiosity and Perseverance (Mars organics; Jezero crater's old lake).
- Lauretta et al. and the Dragonfly mission (Titan).
- Greaves et al. 2020 (Venus phosphine) and the replies that challenged it.
- Sagan and Salpeter 1976, "Particles, environments and possible ecologies in the Jovian atmosphere".

## Still to do

- A painting for the brine-seep mat (it is drawn as a salt-rimmed patch until then).
- If the story later wants a *discovery* (for example on Europa), flip that world from predicted to found
  and give it the full food web the garden worlds have.
