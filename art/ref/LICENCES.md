# Licences for art/ref

Everything here is CC0 or CC BY. Each licence was read on the source page before a file was kept
(17 December 2026). Nothing is non-commercial, "no redistribution", or from Mixamo.

CC0 needs no credit, but we credit anyway. CC BY **requires** the credit line shown, in the game's
credits screen and any page that ships the file.

## Animation: `art/ref/anim/`

### Universal Animation Library (Standard), Quaternius: CC0 1.0

- Files: `anim/quaternius/UAL1_Standard.gltf`, `anim/quaternius/AnimationLibrary_Godot_Standard.bin`
  (46 clips on a mannequin; the `.gltf` is renamed, the `.bin` keeps the name the `.gltf` points to)
- Source page: https://quaternius.com/packs/universalanimationlibrary.html ("License: CC0", linking
  https://creativecommons.org/publicdomain/zero/1.0/)
- Fetched from the mirror https://github.com/J-Ponzo/gltf-universal-animation-library (the free
  Standard version as published on itch.io on 2025-06-10, CC0 licence file included), because the
  official download is on itch.io, which this session cannot reach.
- Author: Quaternius (https://quaternius.com)
- Credit line: "Universal Animation Library by Quaternius (quaternius.com), CC0"

### Universal Animation Library 2 (Standard), Quaternius: CC0 1.0

- File: `anim/quaternius/UAL2_Standard.glb` (43 clips; sha256 8cee20ab…d7ab88a8)
- Source page: https://quaternius.com/packs/universalanimationlibrary2.html ("License: CC0", and
  "Free to use in personal, educational and commercial projects. (CC0 License)")
- Fetched from https://github.com/clintcan/3d-fighter (`assets/animations/UAL2_Standard.glb`, listed
  in that repo's credits as Quaternius, CC0), because the official download is on itch.io.
- Author: Quaternius
- Credit line: "Universal Animation Library 2 by Quaternius (quaternius.com), CC0"

**Note for the owner.** Quaternius's general licence page (https://quaternius.com/license.html,
"Quaternius Asset License v1.0", updated 28 Aug 2026) is *not* CC0: it allows use in games but
forbids redistributing the assets themselves. Both animation-library pack pages still say CC0
today, the mirrored copies were published under CC0 before that date, and the QAL says it does
not apply retroactively. So these two files are kept as CC0. The owner decided on
17 December 2026 to keep them in the repo, so the JSON can be rebuilt or extended at any time.

### Ultimate Modular Men Pack (SWAT character), Quaternius: CC0 1.0

- File: `anim/quaternius/UMM_SWAT.glb` (24 clips: kicks, one-handed gun, strafes, hits;
  sha256 a835107b…)
- Source page: https://quaternius.com/packs/ultimatemodularcharacters.html ("License: CC0",
  linking https://creativecommons.org/publicdomain/zero/1.0/)
- Official download is on Google Drive (blocked here). Fetched from
  https://github.com/ripxenith/RISE (`models/SWAT.glb`). An identical file (same sha256) is in
  https://github.com/vickyfunk/NotQuiteWonderland, so it is very likely the unmodified pack file.
- Author: Quaternius
- Credit line: "Ultimate Modular Men Pack by Quaternius (quaternius.com), CC0"

### Derived files

- `anim/json/*.json` and `anim/preview/*.png`: made by `tools/anim/gltf_to_2d.py` from the two
  libraries above (and the SWAT file). Same credit (CC0). Clips marked "made" in the
  README are built by `tools/anim/compose.py` from these; still CC0.

## Effects: `art/ref/fx/`

Kenney's own site (kenney.nl) refuses automated downloads, so both Kenney packs come from Kenney's
own uploads on OpenGameArt (user "Kenney"). The `License.txt` from each archive is kept beside it.

### Particle Pack (80+ sprites), Kenney: CC0 1.0

- Folder: `fx/kenney_particles/` (muzzle flashes, sparks, smoke, flames, fire, scorch marks,
  slashes, traces, stars, lights, circles, dirt, plus `Rotated/` variants; the pack's `License.txt` and `Preview.png`)
- Source page: https://opengameart.org/content/particle-pack-80-sprites (licence: CC0)
- File: https://opengameart.org/sites/default/files/kenney_particlePack.zip
- Author: Kenney (www.kenney.nl); filter templates credited in the pack to Indigo Ray, Craig
  Nisbet, Zoltan Erdokovy, Heliagon, ThreeDee, Killst4r and Tim2501
- Credit line: "Particle Pack by Kenney (kenney.nl), CC0"

### Smoke Particle Assets, Kenney: CC0 1.0

- Folder: `fx/kenney_smoke/` (`black_smoke/`, `white_puff/`, `explosion/`, `flash/`; the pack's
  "Fart" set was left out)
- Source page: https://opengameart.org/content/smoke-particle-assets (licence: CC0)
- File: https://opengameart.org/sites/default/files/smokeParticleAssets.zip
- Author: Kenney (www.kenney.nl)
- Credit line: "Smoke Particles by Kenney (kenney.nl), CC0"

### 10 Impact/Shield Blocks, StarNinjas: CC0 1.0

- Folder: `fx/sfx/impacts_starninjas/` (10 .ogg; hits on cardboard, good for blocks and punches)
- Source page: https://opengameart.org/content/10-impactshield-blocks (licence: CC0)
- Author: StarNinjas
- Credit line: "Impact sounds by StarNinjas, CC0"

### 37 hits/punches, Independent.nu: CC0 1.0

- Folder: `fx/sfx/hits_independent_nu/` (37 hits, **converted from FLAC to Ogg Vorbis** for Godot)
- Source page: https://opengameart.org/content/37-hitspunches (licence: CC0)
- Author: Independent.nu (submitted by qubodup)
- Credit line: "Hits and punches by Independent.nu, CC0"

### 50 CC0 Sci-Fi SFX, rubberduck: CC0 1.0

- Folder: `fx/sfx/scifi_rubberduck/` (shots, retro lasers, explosions, rocket, teleports, beeps,
  terminal sounds, machine and ambient loops)
- Source page: https://opengameart.org/content/50-cc0-sci-fi-sfx (licence: CC0)
- Author: rubberduck
- Credit line: "Sci-fi sound effects by rubberduck, CC0"

### 75 CC0 breaking / falling / hit sfx, rubberduck: CC0 1.0

- Folder: `fx/sfx/breaking_falling_rubberduck/` (body falls for knockdowns, hits, metal and glass)
- Source page: https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx (licence: CC0)
- Author: rubberduck
- Credit line: "Breaking, falling and hit sounds by rubberduck, CC0"

### 11 male human pain/death sounds, Michel Baradari: **CC BY 3.0**

- Folder: `fx/sfx/pain_michel_baradari/` (11 .wav: pain grunts and death cries)
- Source page: https://opengameart.org/content/11-male-human-paindeath-sounds
  (licence: CC-BY 3.0, https://creativecommons.org/licenses/by/3.0/)
- Author: Michel Baradari (submitted to OpenGameArt by qubodup)
- **Required credit line:** "Pain and death sounds by Michel Baradari
  (https://opengameart.org/content/11-male-human-paindeath-sounds), licensed CC BY 3.0"

## Looked at, not kept

- **CMU Graphics Lab Motion Capture Database** (http://mocap.cs.cmu.edu). The home page says the
  data is "free for use in research projects. You may include this data in commercially-sold
  products, but you may not resell this data directly, even in converted form". The FAQ says it
  "may be copied, modified, or redistributed without permission". The two pages disagree, so it is
  **reference only**: nothing is committed. If it is ever used, the requested acknowledgement is:
  "The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with
  funding from NSF EIA-0196217."
- **ACCAD motion capture** (CC BY 3.0): the official host accad.osu.edu is blocked from this
  session, and no official mirror was found on GitHub. Not fetched.
- **Touché sword-fighting dataset, University of Bath** (CC BY 4.0): hosted on bath.ac.uk
  (researchdata.bath.ac.uk), which is blocked here. No mirror was found. Not fetched.
- **Quaternius downloads on itch.io** (quaternius.itch.io): blocked; CC0 GitHub mirrors used instead
  (see above).
- **kenney.nl**: the site refused automated requests. Kenney's own OpenGameArt uploads were used.
- **Bandai Namco motion set**: non-commercial; skipped as instructed. **Mixamo**: not used.
