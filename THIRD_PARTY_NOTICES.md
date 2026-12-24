# Third-party notices

## MengTo/Skills (Rain Hollow examples)

`src/sim/SpaceDungeon.gd` is a GDScript port of `procedural-dungeons` (floor.mjs, verify.mjs) and
`src/sim/StrikeClock.gd` is a port of `game-bosses` (encounter.mjs) from
https://github.com/MengTo/Skills, re-themed for space (asteroid mines, slaver brigs, derelicts,
temple ships, ring stations) and changed for Starward (at most three attackers per crew member,
no bosses, a captain who may flee to an escape pod, Support/Core/Stretch wind-up timings).

MIT License

Copyright (c) 2026 Meng To

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Quaternius Universal Animation Library (CC0)

`assets/models/base/mannequin.glb` is packed by `tools/anim/pack_base.py` from the
Quaternius **Universal Animation Library** (`UAL1_Standard.gltf` and `UAL2_Standard.glb`, kept on
the `claude/assets-cc0` branch under `art/ref/anim/quaternius/`): the mannequin mesh and its
skeleton, and the clips Idle_Loop, Walk_Loop, Jog_Fwd_Loop, Sprint_Loop, Sword_Attack, Punch_Jab,
Punch_Enter, Hit_Chest, Roll, Sword_Idle, Melee_Hook, Melee_Hook_Rec, Sword_Block, Hit_Knockback,
LayToIdle, Sword_Heavy_Combo and Sword_Dash. UAL2's bones carry Unreal-style names on the same skeleton; the packer renames them to
UAL1's `DEF-` names. Our crew models are built in Blender on this skeleton.

By Quaternius (https://quaternius.com), released under CC0 1.0 Universal (public domain
dedication, https://creativecommons.org/publicdomain/zero/1.0/). No credit is required; we give
it anyway.

`assets/models/crew/*.glb` are built by `tools/blender/crew3d/make_crew3d.py` on the mannequin body,
skeleton and animation clips of the Universal Animation Library and Universal Animation Library 2 by
Quaternius (https://quaternius.com), released under CC0 1.0 Universal (public domain dedication).
No attribution is required; we credit Quaternius with thanks. Source files: `art/ref/anim/quaternius/`
on branch `claude/assets-cc0`.

## Mesh2Motion animations (CC0)

`assets/models/base/moves.res` (walk, jog, sprint, limp, hurt stance, talking, listening, folded arms, kneeling work, push, grenade
throw, fist pump and two falls) is made by `tools/anim/make_moves.gd` from the human animations of Mesh2Motion
(https://github.com/Mesh2Motion/mesh2motion-app), whose asset licence file releases its models, rigs and animations under CC0 1.0
Universal. No credit is required; we give it anyway.

## ZzFX (MIT)

`tools/sfx/zzfx.py` is a Python port of the sound generator in ZzFX by Frank Force,
https://github.com/KilledByAPixel/ZzFX, used under the MIT licence:

MIT License

Copyright (c) 2019 Frank Force

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## OpenFX (MIT)

`assets/fx/openfx/` holds frames exported from OpenFX by Selim.py, https://github.com/selimagirel/OpenFX (Rune Gate and Radar presets; the effects are drawn by code, no third-party character art). Used under the MIT licence:

MIT License

Copyright (c) 2026 Selim.py

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## v3.5 System Reference Document (Open Game License 1.0a)

The fight dice in `src/sim/D20.gd` are adapted from the v3.5 System Reference Document, Wizards of the Coast, Inc. The licence, its
copyright notice and what is and is not open: `docs/licences/OGL-1.0a.md`; players read it on the title screen under LICENCES.
Never use the names "Dungeons & Dragons", "D&D", "d20 System" or "Baldur's Gate" in the game or to advertise it.
