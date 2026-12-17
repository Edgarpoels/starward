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
not apply retroactively. So these two files are kept as CC0. If you would rather be cautious,
delete `anim/quaternius/` before the repo goes public: the JSON in `anim/json/` is all the
game needs, and the tool can rebuild it from a fresh download.

### Derived files

- `anim/json/*.json` and `anim/preview/*.png`: made by `tools/anim/gltf_to_2d.py` from the two
  libraries above. Same credit (CC0).

## Effects: `art/ref/fx/`

(see below as packs are added)
