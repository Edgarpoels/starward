# Starward toolkit and references

The one shared list of tools, repos and links for every chat working on Starward.
When the owner sends a new link or tool, add it here (with a one-line verdict) in a small commit.

Owner rules that decide what goes in: **free only** (no paid AI, no Mixamo, no asset purchases; Tripo: see its row),
**ask before installing anything**, Godot 4.3 with the `gl_compatibility` renderer (phones and web).

## In use now

| Tool | What we use it for | Where |
|---|---|---|
| Godot 4.3 | The game engine. | `/opt/godot`; release zip: https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip |
| Blender (bpy) | 3D crew, enemies and env-kit pieces, built by script. | `/opt/bl/bin/python`; `tools/blender/crew3d/`, `tools/env/` |
| OpenSCAD | Simple hard-surface parts. | approved by the owner |
| Quaternius Universal Animation Library and mannequin (CC0) | Skeleton and animation clips for all 3D figures. | `assets/models/base/`, `THIRD_PARTY_NOTICES.md` |
| MengTo/Skills, Rain Hollow (MIT) | Fight timing, dungeon generator and its checks, the art-review loop. Ported as `SpaceDungeon.gd` and `StrikeClock.gd`. | https://github.com/MengTo/Skills#rain-hollow |
| Gemini (owner's own account) | Owner generates art from our prompt docs. | Drive folder "Starward Gemini art". No API key is used here. |
| PIL / numpy in Blender's Python | Cutting and keying Gemini sheets. | `/opt/bl/bin/python -I` |

## How the boarding characters and environments are made

The boarding and ruin fights follow Meng To's Rain Hollow (MengTo/Skills, MIT,
https://github.com/MengTo/Skills/tree/main/agent-skills/game-development). The skills we used, and what replaced the paid steps:

| Part | Source skill (MengTo/Skills) | Starward version |
|---|---|---|
| Dungeon and deck layout, with a checker so no map is broken | `procedural-dungeons` (floor.mjs, verify.mjs) | `src/sim/SpaceDungeon.gd` (ruins), `src/sim/ShipLayout.gd` (ship decks, keycards, `verify()`) |
| Fight timing: wind-up, aim lock, dodge, max attackers, captain flees | `game-bosses` (encounter.mjs) | `src/sim/StrikeClock.gd`, used through `Strikes.gd` |
| Character pipeline: turnaround sheet → 3D model → rig → animations | `character-turnaround-sheet`, `image-to-rigged-character`, `character-rig`, `video-to-animations` | Gemini turnaround (owner) → Blender script on the free Quaternius skeleton and clips (`tools/blender/crew3d/`, `src/render/Fighter3D.gd`). **Tripo and Mixamo were skipped: paid.** |
| Dark interiors and the scoring loop (fixed view, score /10, fix one thing at a time) | `build-ultra-realistic-game-interiors`, `aaa-realism-persistence` | Env kit: `tools/env/env_kit.py`, `src/render/EnvKit.gd`, `EnvMaterials.gd`; textures from Gemini round 7 |

Other skills in the same repo worth checking for later work: `author-game-foley` and `build-game-audio-feedback` (sound),
`create-game-vfx` / `game-vfx` (effects), `design-game-encounters`, `tune-enemy-ai`, `build-wayfinder-hud`.

## Reference games (look and ideas only, never copied)

- Space Crew: Legendary Edition, ship upgrade screen: https://store.steampowered.com/app/1176710/Space_Crew_Legendary_Edition/
- Rain Hollow (Meng To), for fight feel and dark interiors.

## Owner-shared list, 21 Dec 2026: "19 repos for AI game development"

Verdict for Starward (Godot 4.3, gl_compatibility, phone and web):

| # | Repo | Verdict |
|---|---|---|
| 01 | Codex CLI, github.com/openai/codex | Not needed: another coding agent; we already have Claude Code chats. |
| 02 | Godot, github.com/godotengine/godot | **In use.** |
| 03 | Bevy (Rust engine) | Not for us: a different engine. |
| 04 | Phaser (browser 2D) | Not for us: a different engine. |
| 05 | PixiJS (browser 2D) | Not for us. |
| 06 | Three.js | Not for us (Godot already exports to web). |
| 07 | React Three Fiber | Not for us. |
| 08 | Drei | Not for us. |
| 09 | Babylon.js | Not for us. |
| 10 | Blender MCP, github.com/ahujasid/blender-mcp | Not needed now: we drive Blender headless by script, which is repeatable. It needs Blender's window running, so only useful on the owner's PC. |
| 11 | Rapier physics | Not needed: Godot physics covers us. |
| 12 | Matter.js | Not for us (JavaScript). |
| 13 | Godot MCP, github.com/Coding-Solo/godot-mcp | Maybe later: we already run Godot headless for tests, smoke runs and clips. Would help on the owner's PC to run the editor build. Ask before installing. |
| 14 | Colyseus (multiplayer) | Not planned: Starward is single-player. |
| 15 | Zustand | Not for us (React). |
| 16 | Pixelorama, github.com/Orama-Interactive/Pixelorama | **Useful for the owner:** free pixel-art editor made in Godot, for touching up sprites and icons. |
| 17 | Tiled, github.com/mapeditor/tiled | Low: our decks and dungeons are generated (`ShipLayout.gd`, `SpaceDungeon.gd`). |
| 18 | Howler.js | Not for us (Godot has its own audio). |
| 19 | ZzFX, github.com/KilledByAPixel/ZzFX | **In use (samples):** ported to `tools/sfx/zzfx.py` on branch `claude/sfx` (checked identical to the original); 20 sample sounds in `docs/sfx-samples/`, waiting for the owner's pick. MIT notice added. |

## Owner-shared links found in other chats (search of 21 Dec 2026)

Links ending in "…" were shortened in the owner's own post; the full address was not given.

### Voice and audio

| Tool | Link | Verdict |
|---|---|---|
| VoiceStudio (runs OmniVoice by default) | https://github.com/debpalash/VoiceStudio (Docker: ghcr.io/debpalash/voicestudio:stable) | **Useful for character voices.** Tested in the Antiques Trader chat as a free local stand-in for ElevenLabs. Runs on the owner's PC. Owner: "always share useful stuff with other makers". |
| OmniVoice | VoiceStudio's default speech model | **Usable because the game is free:** licence CC-BY-NC (non-commercial, credit needed). Owner accepted ("Game is free"). For anything paid, Apache-2.0 models such as CosyVoice3 or Qwen3-TTS instead. |
| "SoundLab" | no link | Named in the Legions chat ("Now we have soundlab for the voices"); probably means VoiceStudio. Ask the owner if unsure. |

### Agent skills and animation

| Tool | Link | Verdict |
|---|---|---|
| MengTo/Skills, Alderford game skills | https://github.com/MengTo/Skills#alderford-game-skills | Saved for a future game (owner, Legions chat). |
| Awesome Gamedev Agent Skills | https://gamedev-skills.github.io/awesome-gamedev-agent-skills/ | Reference list; owner asked about walking animation. Check a skill's licence before copying. |
| nightglass-kestrel | https://github.com/kevintngo/nightglass-kestrel | MIT, Three.js weapon attacks that export GLB. Useful reference for fight animation timing. |
| Game-Anything | local tool on the owner's PC | Style packs and genre templates; only on the owner's machine. |
| Humanoit | https://github.com/azakhary/humanoit | **Maybe later, not for the game now** (checked 21 Dec 2026). Browser editor to shape, dress, groom hair and rig realistic 3D humans; exports rigged GLB with animation clips. The code is MIT, but the character models, rig data and textures are excluded from MIT and fall under Epic (Unreal Engine) publisher terms or other third-party terms, so an exported character can't simply ship in Starward. Only the Momentum rig (Apache 2.0) and three skin maps (MIT) are freely usable. Realistic heavy humans (about 83 MB of data) also don't fit our stylised look or phones. Needs desktop Chrome or Edge on the owner's PC. Could serve as a face and proportion reference for Gemini sheets. |

### 3D, Blender and rigging (owner's "12 GitHub projects" post, 20 Dec)

| Tool | Link | Verdict |
|---|---|---|
| Blender MCP | https://github.com/ahujasid/blender-mcp | See row 10 above. |
| Blender Skills (EL4CTEO) | github.com/EL4CTEO/blende… | Blender workflows as Claude Code skills; maybe useful, check licence. |
| TRELLIS.2 (Microsoft) | github.com/microsoft/TREL… | Image → textured 3D model. Free alternative to Tripo, but needs a strong GPU (owner's PC, not here). |
| PartCrafter | github.com/wgsxm/PartCraf… | Image → model in separate parts. Needs a GPU. |
| Hunyuan3D-Part (Tencent) | github.com/Tencent-Hunyua… | Splits a model into parts. Needs a GPU; check Tencent's licence terms. |
| text-to-cad | github.com/earthtojake/te… | Describe a part, get a CAD file. Overlaps with our OpenSCAD use. |
| gears (OpenSCAD) | https://github.com/chrisspen/gears | OpenSCAD gear library; handy for machine props. |
| SkinTokens | github.com/VAST-AI-Resear… | Auto skeleton + skin weights. Needs a GPU; we already rig on the Quaternius skeleton. |
| mink | https://github.com/kevinzakka/mink | Python inverse kinematics for robot arms; not needed (Godot has IK). |
| Closed Chain IK | github.com/gkjohnson/clos… | Same for Three.js; not for us. |
| MuJoCo (DeepMind) | github.com/google-deepmin… | Robot physics simulator; not for us. |
| Tripo | (its use here may cost money: ask first) | **Allowed, not needed.** Owner, 26 Dec: "I didn't say no to Tripo. We said we can. It was not worth it, as we can do the same with what we already have." |

### Making 3D models with Claude and Blender (owner's link, 23 Dec: "How to Make 3D in Blender With Claude", @semichenkko)

**Verdict: useful as a way of working. Nothing to install.** We already use its "headless" route (Claude writes a script, Blender runs it
with no window), which it calls the better one for repeatable work. Its view counts and model rankings are the author's claims, not checked.

Rules to follow from now on when a chat builds a model (`tools/blender/`, `tools/env/`):
1. **Ruler or sculpt?** Anything you could measure (crates, doors, consoles, ships, buildings) is built in code. People and creatures are not:
   they come out as toy robots. Ours start from the free Quaternius body.
2. **A flat reference.** Ask Gemini for a side, front and top view, "orthographic, perfectly flat, no perspective, white background, no shadows,
   same scale", one view per file. A picture in perspective cannot be measured.
3. **Numbers before shapes.** Write `parts.json` first: each part's start, end, height, width, colour and what it joins. Agree it, then build.
4. **One part at a time.** Render it beside the reference, list the differences in cm, fix, at most 3 rounds, then show the owner.
5. **Count, don't admire.** Gap between each part and its parent = 0; triangles within budget; size matches `parts.json`; proportions
   as fractions of the length; dark pixels in the outline at least 0.8 of the reference's.
6. **Someone else marks it.** A fresh chat or helper that saw none of the work compares render and reference and names at most 5 faults, each with a number.
7. **Corrections are kept.** What the owner corrects goes into this list.
8. **Clothes on characters:** body and coat get no weight on arm bones, hands 100 % on hand bones; check foot slide and loop joins in numbers.

| Tool in the guide | Verdict |
|---|---|
| Official Blender MCP (Blender Lab, blender.org/lab/mcp-server) | **Maybe later, owner's PC only.** Lets Claude work live in an open Blender window. Needs Blender 5.1+ and Claude Desktop. Blender warns it runs AI-written code with no guards, so only on copies of files. Ask before installing. |
| MCP for Blender (community) | Same idea for older Blender; see row 10. Never run both: they share port 9876. |
| Sculta, called Forma until December 2026 (github.com/wrong-nebula/sculta) | **Maybe later, for hard-edged props only.** Screened 26 Dec by reading; not run. Small free tool (GPL-3.0) that builds solid shapes (crates, pipes, consoles) from short scripts and saves GLB, which Godot reads. No image painting, bones or animation seen in its notes, so it can't replace Blender for the crew. Blender is already set up here and its speed is not holding us up. Use the npm name `sculta-3d`: `forma-3d` is marked as renamed. |
| Hunyuan3D | Free, but needs a strong graphics card; not possible here. |
| Tripo | Allowed, not needed: see its row above. |
| Meshy | Paid: refused. |
| Mixamo | Skipped, as before (owner's rule). |

### One Drawing, by Kensei (owner's link, 26 Dec: one-drawing.pages.dev)

**Verdict: very useful to learn from. Nothing to install.** A gallery of 54 game characters and 22 objects made by Claude or GPT with Blender scripts, with the
full instructions for many of them and a list of repos. No licence shown for his models: learn from the steps, do not copy his models or code into the game.
- **Most characters start from Tripo.** The owner allows it, but it was not worth it: we get the same with what we have. Three routes need no such service: `viking` (all built by code from concept sheets), `blacksuit` (a free
  MakeHuman body fitted to a drawing's outline) and the objects (measured shapes in code, as in our `tools/env/`). They match our own way: free body, then scripts.
- For a new character, open the site, press the character, then Prompt; the text is there to copy.

His checks, added to our rules above for every new or changed character:
1. Place every joint by measuring the body (slices by height), not by eye. At most 4 bones per point, no point without a bone.
2. Test about 12 poses (arms up, squat, lunge, fist). No edge stretched more than 3 times; hard plates no more than 3 mm inside the body.
3. Held things: the grip passes through the closed fist, within 1 cm of the middle of the palm; no finger through another or through the handle. Turn the weapon, never the arm.
4. Bad hands are replaced whole with one clean pair, the join hidden under a cuff.
5. Straps, braids, capes and plates that would swing get their own short bone chains with springs. Godot 4.3 has no ready-made spring bones, so bake the swing into the moves or write it.
6. If automatic weights fail because of holes: close a copy of the body, weight the copy, copy the weights back.
7. A second copy of about 3,000 triangles for crowds; test the same walk on both.
8. Numbers do not replace looking: look at every still before reporting.

**First used on 26 December, on the four Vaurak enemies:** `tools/blender/crew3d/armour_up.py` (how: its README). Worst stretch in a deep squat went from about
10 times to under 3 (99.9 % of edges). The other 62 characters: 10 to 16
times too, now about 4 (`even_hips.py`; gentler on purpose, more opens a dark fold at the groin).

| From his repo list (names only; not opened or run) | Verdict |
|---|---|
| MakeHuman / MPFB2 (makehumancommunity) | **Maybe later.** Free human bodies with clean hands. Our crew already stand on the Quaternius body. Check the terms of its bodies first. |
| robust-weight-transfer (sentfromspacevr) | **Maybe later.** Copies how skin follows bones from one model to another: for new armour on our crew. |
| fake-bpy-module (nutti) | **Maybe later.** Tells a chat which Blender commands exist. |
| kokoro (hexgrad) | **Maybe later.** Free computer voice; could speak radio lines. |
| UniRig, GVHMR, freemocap | Need a graphics card or cameras: not possible here. |
| Unreal, Unity and Roblox tools, three.js | Not for us (other engines, or web only). |

### Letting the computer play-test the game (owner's link, 23 Dec: "Self-Improving Software", Johnny Ho, on The Salt Road)

**Verdict: useful as a way of working. Nothing to install.** The author's figures are his own claims, not checked. Read from the pasted text only.

Already done here: computer-flown fights (`tools/dev/ai/probe.sh`, `space_probe.sh`, `ruin_probe`), tests running the same rules as the game,
win rates measured before and after a balance change, scripts for the art steps.

**Useful, not built (ask the owner first):**
1. **Count what gets used, not only who wins.** For each weapon, move, stance and order: how often it was possible and how often it was chosen. His AI used one
   attack 96 % of the time and two others never. A choice nobody makes is too weak or hidden; one always made is too strong. Our probes do not count this yet.
   Counts from our scripted minds show what they favour, not what a pupil would do, so real play still decides.
2. **Change one rule, replay the same fights, compare.** Same seeds before and after.
3. **Fix the script, not the one picture,** then re-check the whole cast. Turn each of the owner's remarks into a test where it can be measured.
4. **3D pose, then a picture tool draws over it, then shrink to sprites.** Maybe later, for flat sprites only: our crew are already 3D.

**Not for us:** training a neural network on rented graphics cards (Perplexity with Modal). It costs money, and our fighters already decide by rules a
teacher can explain. His difficulty idea (same brain, less strict about the best move) is worth remembering for the tiers.

### Motion design (owner's "20 repos for motion designers" post, 20 Dec; all links shortened)

HyperFrames (heygen-com/hyp…), Remotion skills (remotion-dev/s…), GSAP (greensock/gsap…), LottieFiles (LottieFiles/mo…),
NiazMorshed200…, doorlessai/exp…, Jakubantalik/t…, CloudAI-X/thre…, scottstts/Thre…, gokayfem/shade…, wheresryan22/a…,
Motion (motiondivision…), anime.js (juliangarnier/…), Manim (ManimCommunity…), Motion Canvas (motion-canvas/…), Spark (sparkjsdev/spa…).
Verdict: web and video tools, not for the Godot game. Manim or Motion Canvas could make maths explainer videos for DNEP lessons.

### Shaders and effects

| Tool | Link | Verdict |
|---|---|---|
| glsl-studies | https://github.com/gokayfem/glsl-studies | Shader examples; ideas can be rewritten as Godot shaders (check licence before copying code). |
| OpenFX | https://github.com/selimagirel/OpenFX | **Maybe, needs a style test** (checked 21 Dec 2026). A browser tool with 108 pixel-art effect and interface presets: attacks, Astral portals and pulses, UI (coin collect, cooldown wipe), HUD (radar, health bar), panels and screens. Exports PNG sprite sheets with JSON, which Godot can play. MIT, and the effects are drawn by code, so exports are ours to use. The preview character art (Onyx) is excluded, and exports leave the actor out anyway. Runs offline with no install (python http.server). Risk: chunky pixel art may clash with Starward's painted ships and 3D boarding. Best candidates are Astral effects for jump gates and Aethel blink, and the cooldown and radar HUD pieces. |
| Pixel lake water shader + Cozywater (Civax) | github.com/dominonotesexp… (MIT), lab at dominonotesexpert.github.io/pixel-summer-h… | MIT pixel water with wake and buoyancy; useful for 2.5D water. |
| Prisma Engine (Mdx2025/prisma-render) | https://github.com/Mdx2025/prisma-render | **No.** Experimental offline C++ renderer, not a game engine, can't run in Godot; Blender covers stills. No licence shown, so nothing from it can ship. |

### More reference games (look and ideas only)

FTL (slow, tactical ship fights), Starflight (landing and launch), Myth II: Soulblighter, Diablo 2 and Aliens: Colonial Marines (ruins and boarding),
X-COM (squad hurt or dead, recruit pool). For other DNEP games: Capitalism II (business sim; also the production line idea from AirsupHQ/factory-skill, see the 16-repos list), Overcooked (Antiques Trader order bar).

## Owner-shared list, 23 Dec 2026: "16 free GitHub repos turn it into a whole creative studio"

Pages read, nothing installed or tested. None drops straight into the Godot web game.

| Tool | Link | Verdict |
|---|---|---|
| SculptForge | https://github.com/islandmed/SculptForge | **Maybe later.** Free 3D sculpting (GPL-3.0, but what you make is yours). Has a command-line tool that exports GLB, which Godot reads. Not known if it runs without a screen. |
| Effekseer VFX skill | https://github.com/kanaworksai-hue/effekseer-vfx-skill | **Maybe later.** Explosions and magic for games (MIT), made for Godot 4.7 and its bigger renderer. The plugin, https://github.com/effekseer/EffekseerForGodot4 , has a web build and says Godot 4.3 must stay on 1.70e.9. Would need a web test first. **Owner, 23 Dec: not needed now.** |
| Rigby2D | https://github.com/jaisurya-dev-art/rigby2d | **Maybe later.** Makes drawings move (MIT or Apache-2.0). Its Godot add-on has no web or Android build, but the editor exports PNG frames, which play anywhere. |
| Speech Studio | https://github.com/timoncool/speech-studio | **Maybe later, owner's PC only** (NVIDIA card advised). Spoken lines for characters. Use only its Qwen3-TTS or Audio8 voices (Apache-2.0); Higgs v3 is non-commercial. Never clone a real person's voice without their yes. |
| Cutaway | https://github.com/Nyxera0x/cutaway | **Ideas only.** A machine that opens up (MIT, three.js). A good model for a rocket or reactor that opens to show its parts. |
| Factory skill | https://github.com/AirsupHQ/factory-skill | **Ideas only** (MIT, three.js page, nothing to import). A production line with real rules: machine times, queues, breakdowns, scrap, and which machine is the bottleneck. **Kept for DNEP's business sim, not Starward** (owner, 23 Dec): set up the machines, find the slowest one, fix it, watch the costs. |
| Take One, OpenFilm | https://github.com/talsiach/take-one , https://github.com/openfilm/openfilm | **Maybe later, for a trailer** (both MIT). Take One says nothing paid is needed. |

### Motion design course (owner's paste, 23 Dec: "How to Make Top 1% Motion Design With Claude Opus 5.6", @skizzyy2)

For films made in Blender from code, so mainly for a Starward trailer or lesson videos. The order it teaches: brief with a "never" list, stills of
the hero first, one timeline file, motion, camera, light, sound, self-check, final render. Useful in the game too:
- Give motion as numbers, not words: before a jump squash to 80% for 0.25 s, on landing 74% then 108%, settled by 0.4 s. The face changes 0.1 s before the body.
- When something looks wrong and nobody can say why, show versions side by side with one number changed.
- Measure floating and touching. **Test the test:** break it on purpose; if the check stays quiet, the check is broken. (Done for the walk checks in `test_station_ring`.)
- Sound sits just after its picture, never before. A quiet part makes the big hit bigger.

## Owner-shared list of 20 repos, 23 Dec 2026 (night)

Checked from each project's GitHub page. Nothing installed. Only the ones worth keeping are here.

| Tool | Link | Verdict |
|---|---|---|
| ACE-Step 1.5 | https://github.com/ACE-Step/ACE-Step-1.5 | **Useful: could make our music.** Turns a description into music on your own PC, free, no account. Windows package offered; asks for a graphics card with 4 GB or more (6 GB for the full helper), slow without one. Write `[Instrumental]` in the lyrics box for music with no singing. Code is MIT; **the licence of the model itself was not checked (Hugging Face is blocked here): check it before any track ships.** Prompts are ready in `docs/music-prompts.md`. Owner's PC only; ask before installing. |
| Mesh2Motion | https://github.com/Mesh2Motion/mesh2motion-app (runs at app.mesh2motion.org) | **Useful: more moves for the crew we have, and animals.** **In use since 24 Dec: our walk, run and 11 everyday moves** (clip: `docs/new-walk-and-moves.mp4`; first sample: `docs/mesh2motion-sample.mp4`). See "Mesh2Motion against ours" below. |
| HD-2D World Builder | https://github.com/Return7-T/hd2d-world-builder | **Useful for ideas and two shaders; do not install it as a skill.** Screened 24 Dec by reading only, its code was not run. MIT, made for Godot. It plans a walkable outdoor map and builds it in plain blocks (GLB, Godot project); the pretty towns in its pictures were modelled by hand in Blender with painted textures and are not included. Worth taking: `pixel_ground.gdshader` (ground with worn paths, no tile seams) and `pixel_water.gdshader` (neither reads the depth buffer, so they should suit our Compatibility renderer: test first), the light and colour presets as numbers, the advice on views and routes (`docs/en/`). Its depth-of-field blur and through-wall outline are made for Forward+, not phones or web. |
| ez-tree | https://github.com/dgreenheck/ez-tree (runs at eztree.dev) | **Useful, small: 3D trees** for the station garden and living worlds. Set the sliders in the browser, save a GLB. MIT. Watch the triangle count for phones. |
| butler | https://github.com/itchio/butler | **Maybe later:** uploads builds to itch.io, only if the owner wants Starward there. Free, MIT, needs an itch.io account. |
| Claude Code Game Studios | https://github.com/Donchitos/Claude-Code-Game-Studios | **Read for ideas, do not install.** 49 agents and 75 skills, with Godot ones; MIT. Installing it adds 15 automatic hooks and its own permission rules, which would clash with how our chats work. |
| Godogen | https://github.com/htdt/godogen | **Read its Godot guide only.** MIT. The part that makes art uses paid services (OpenAI, xAI, Gemini, Tripo) or an NVIDIA card, so not that part. |

### Mesh2Motion against ours (sample, 24 Dec)

- **Size:** 250 human moves; our crew use 17. About 77 of theirs share a name with the free Quaternius packs we already hold (branch
  `claude/assets-cc0`), and the basics (walk, sword, punch, hit) are the same moves, many saved about a quarter slower. So about 170 are new to us.
- **Walk, run and sprint: theirs, in the game** (owner, 24 Dec: "their walk is better … their running as well"; not `walk-relaxed`). Sword, punch and
  hit: keep ours, they are the same moves. Our touches stay on top: feet close together, steady head, no sliding, gun in hand.
- **Added:** grenade throw, push (statues), kneel and work (mend, weld, disarm), celebrate, two falls, limp and hurt stance (under 30% health), talking,
  listening, arms folded (station shops). In `assets/models/base/moves.res` (290 KB), made by `tools/anim/make_moves.tscn`; roles in `Fighter3D.RIGS`.
- **Worth taking later:** dodge left and right; kicks; help someone up; ladder; sitting and leaning on a rail (needs benches and rails placed to fit).
- **Not needed:** rifle walk and fire (our crew already hold and aim each gun properly) and reload (the game has no ammunition).
- **Fits our crew:** all 250 convert onto our skeleton, aliens included. About 50 to 65 KB a move before conversion.
- **Leave out `salute`:** a straight arm thrown forward, which reads as a fascist salute. Watch every move before using it.
- **Their characters: no.** Cartoon and old-console looks that do not match ours. Their licence file says CC0 for all models, but some seem to come
  from elsewhere (one is named after Blender's film character Sintel), so check any single model first.
- **Their creatures: good.** Fox, dog, cat, horse, panda, eagle, seagull, spider, snake, shark, dragon and a giant, 8 to 21 moves each. Bodies could be repainted or
  reshaped as aliens on the same skeletons.
- **Tools:** Godot 4.3 cannot open their files; `tools/anim/unpack_meshopt.py` makes them plain. `tests/sample_m2m.tscn` converts and shows them.

Already listed above, verdict unchanged: Pixelorama (useful for the owner), Tiled (low), three.js, Phaser, Rapier, Colyseus (not for us).

### Motion Studio (owner's link, 24 Dec)

- <https://github.com/seeconever/motion-studio> (page: www.senyo-labs.xyz/motion-studio). A skill that makes short films from code (web page or Blender) and saves an MP4.
  MIT licence. **Maybe later: a trailer or advert for Starward, or DNEP lesson films. Nothing for the game itself.** Not installed; its scripts have not been read.
- Free. The page asks for a post and a follow on X to show its prompts; the skill itself is open in the project, so neither is needed.
- Worth borrowing for our own clips: rough grey version first, then six stills to see if the idea reads; fix the worst thing each round, at least three
  rounds; first frame shows the hero; hold the last frame 1 to 2.5 s; sounds within two frames of the hit; about -14 LUFS.
- Its 18 linked projects were not checked one by one. LYGIA (ready-made shader pieces): **maybe later**; non-commercial, so fine only while the game is free, with credit;
  it would need adapting to Godot. Unreal MCP: works only with Unreal. Most others are web only.

## Owner-shared list, 25 Dec 2026: "35 repos for a night team"

The post asks for one per block. Screened from each README and licence only; nothing was run or installed.

| Block | Pick | Verdict |
|---|---|---|
| Check the work | gitleaks, github.com/gitleaks/gitleaks | **Useful, first choice.** Looks for passwords and keys in every commit; this repo is public. MIT, free, no account. Finished: security fixes only, its author now works on Betterleaks. Ask before adding it to the publish workflow. |
| Memory | Serena, github.com/oraios/serena | **Maybe later, owner's PC only.** Finds functions without reading whole files and knows GDScript, but the Godot editor must be open with the project loaded, so not in cloud chats. GPL-3.0 with MIT parts; a tool, never shipped. |
| Brief | markitdown, github.com/microsoft/markitdown | **Maybe later.** Turns Word, PowerPoint and PDF files into plain text. MIT. More use for DNEP lessons than for the game. |
| Skills | Trail of Bits skills, github.com/trailofbits/skills | **Maybe later, for the DNEP website** (pupil data), not the game. CC BY-SA 4.0. |
| Team | superpowers, github.com/obra/superpowers | **Read for ideas, do not install.** Good checklists for debugging and for checking work before saying it is done. MIT. Its start-up hook steers every chat, which would clash with our rules. |
| Overnight | claude-code-action, github.com/anthropics/claude-code-action | **Not needed.** Our cloud chats already work with the laptop closed. It needs an API key (paid) or a token from the owner's Claude plan. |
| Tools | github-mcp-server, github.com/github/github-mcp-server | **Not needed:** our chats already reach GitHub. |

## Owner-shared, 28 Dec 2026: OpenGame Game Character Database, opengame.io/gcd

**Useful, the best answer yet for our characters; not in use: the licence question comes first.** 2,375 rigged 3D characters and 168 moves, free, no account, also for games that are sold.
- **Licence:** no redistribution, even free, and not in a package or library. This GitHub repo is public, so committing the models may count as that. **Do not commit any
  of these files** until OpenGame says yes (team@opengame.io) or the owner decides otherwise. Inside the published game is what they allow.
- **Tried in Godot 4.3:** three opened as they are (nadia-al-mansoor corvette captain, idris-bamba boarding pointman, hector-aguilera landing marine) and look far better than ours.
- **Weight:** 45,000 to 230,000 triangles each and about 11 MB. `tools/figures` slims one to 30,000 and 3.2 MB without Blender and fits it to our skeleton (ours: 12,000 and 1.2 MB).
- **Tried in a private copy, 28 December:** the captain and the pointman walk, run, punch, block, fall and hold guns with our own moves, in sparring and in a real boarding, no script errors.
  A figure takes about twice as long to draw as ours (8 on screen: 183 ms a frame before, 278 after, without a graphics card; an empty room 97). Not tried on a phone. No test suites run with them.
  The owner likes them but asked for better faces and hands: done the same day (see `tools/figures/README.md`), waiting for the owner's look. The timing above was taken before that, at 25,000.
  The owner then asked for more, and for hands that open and close: `tools/figures/face.py`, and `_fingers` in `Fighter3D.gd`, which every figure of ours uses too.
  `docs/graphics-pack.md` is the summary for the owner's other games (sent to the Legions of Rome chat, 28 December).
  **28 December, later:** 21 people ready in the private copy, a different one for each job, plus human and scavenger enemies (owner: "and the rest of the characters"). Total about 90 MB if all went in, far too heavy for the web page as it is: smaller pictures or loading them one by one first.
  Still open: the crew's colours (`set_tint` washes the uniform), armour pieces worn on top, alien races.
- About 55 are realistic space crew: look for "Sci-Fi Space Opera" with "Photoreal AAA PBR" in `characters.opengame.io/catalogue.json`. Few aliens like our races.
- Its agent connection (MCP) and command-line tool are not needed: the plain web address gives the same files. Not installed.

### Real materials and a check list for pictures (owner's post, 28 Dec: "Opus can make AAA graphics")

| What | Verdict |
|---|---|
| Poly Haven, polyhaven.com | **In use.** Real scanned ground, rock and boulders. CC0, free, no account. Use 512 px versions: 4K to 8K is far too big for a browser. Rules in `docs/look.md`. |
| Render, look, fix, render again, against a written list | **In use:** `docs/look.md`. |
| Cycles, 256 samples (Blender) | **Maybe later,** for trailers and title pictures only: far too slow for live play. |

### AI Game Dev 2027 course (owner's link, 29 Dec), https://aigame2027.xyz/course

15 short beginner lessons (first prototype, sprites, 3D, physics, impact, release). The lesson text was read in full enough to judge; none of its code was run. Nothing to install.

| Idea | Verdict |
|---|---|
| A "less shaking and flashing" switch (lesson 12) | **Useful: we do not have one.** The camera shakes in space fights, boardings, ruins and quakes, with no way to turn it down. Owner, 29 Dec: "not yet". Do not build it until they ask. |
| Silent playtest: one new player, 5 minutes, no help, note only where they hesitate (lesson 3) | **Useful:** no chat can do this; the owner or a pupil can. |
| Trailer opens on play, no logo first, 15 s; title readable at 231 x 87 (lesson 14) | **Useful** for trailer v2. |
| Free sounds: jsfxr (sfxr.me), Freesound (choose CC0), Sonniss GDC packs; ambientCG surfaces (CC0) | **Maybe later.** Check each sound's own licence first. |
| godotshaders.com, gdquest-demos/godot-shaders | **Maybe later, for ideas.** Licence differs per shader; planets stay on planet.gdshader. |
| Steam pages, GodotSteam | **Not now:** Steam charges a fee to list a game. |

Already covered here: Godot MCP, Agent Skills, Claude Code Game Studios, butler, TRELLIS, Hunyuan3D, Mixamo, Poly Haven, Quaternius.

### Eight parts for games made as web pages (owner's post, 1 Jan 2027)

None is for Starward: Godot has its own version of each, and ZzFX is already listed above. **Useful for other web page games**, on that game's own site
(no outside links on DNEP pages, so copy the file in). All free; licence and last update checked on GitHub on 1 January 2027, none of the code run.

| Part | Link | For | Licence |
|---|---|---|---|
| ZzFX | https://github.com/KilledByAPixel/ZzFX | Small sound effects made by code: taps, coins, right and wrong. Smallest job, try first | MIT |
| Anime.js | https://github.com/juliangarnier/anime | Scores, bars and cards that move | MIT |
| nipplejs | https://github.com/yoannmoinet/nipplejs | A thumb stick on phones, only if somebody walks or drives | MIT |
| vite-plugin-singlefile | https://github.com/richardtallent/vite-plugin-singlefile | A whole game in one file. Only for games built with Vite | MIT |
| three.js, with Postprocessing and Camera Controls | https://github.com/mrdoob/three.js, https://github.com/pmndrs/postprocessing, https://github.com/yomotsu/camera-controls | A new 3D web game only; the glow is heavy on old phones | MIT, Zlib, MIT |
| Rapier | https://github.com/dimforge/rapier | Real collisions in a new 3D web game | Apache-2.0 |

## How to add to this file (when the owner posts a list)

Screen every item first; don't paste whole lists in.
1. Check it: what it does, its licence, whether it runs in or alongside Godot 4.3 (gl_compatibility, phone and web), whether it costs money, and whether it needs a GPU or the owner's PC.
2. Add a row only if the verdict is **in use**, **useful** or **maybe later**, with the reason and the link.
3. Everything else goes on one line under "Checked, not for us" with the date, so nobody checks it twice.
4. No licence shown does not rule a thing out (owner, 24 Dec: "if it is useful use it"): judge it on usefulness, learn from it and write our own version.
   Do not copy its code, art or sound into the published game unless its author says yes; tell the owner when that is worth asking. Non-commercial is fine
   while the game is free, with credit. Paid = refused (owner's rule). Install nothing without asking.

## Checked, not for us

- 2 Jan 2027, parts of the owner's links we cannot use: Mixamo files (public project), Tripo free plan (not commercial), UniRig (needs a graphics card), Unity and Unreal store items.
- 1 Jan 2027 (from the "8 open-source game development powerhouses" post), for Starward: Three.js, Postprocessing, Rapier, Camera Controls, Anime.js, nipplejs, vite-plugin-singlefile (all for web pages; Godot does these jobs). See the table above for other games.
- 29 Dec 2026 (from the AI Game Dev 2027 course): Phaser, three.js, Unity and Bevy tools (other engines); Aseprite, LibreSprite, LDtk, Tiled, ComfyUI (flat pixel art or a graphics card); godot-ci (our own Actions build does this).
- 25 Dec 2026, from the 35-repo list: vibe-kanban (being shut down); paperclip, multica, claude-squad, oh-my-claudecode, ruflo, Archon, BMAD-METHOD, spec-kit, claude-task-master, beads, claude-mem, ralph-claude-code (run or steer many agents, or keep their own plans and memory: we have a coordinator, `STATUS.md` and this file, and a second system would drift from them); agency-agents, wshobson/agents, awesome-claude-code-subagents, claude-code-templates (big collections; the first two have small Godot guides at beginner level); anthropics/skills, claude-plugins-official (already offered inside Claude); context7, firecrawl, browser-use, n8n, repomix, playwright-mcp, gstack, happy, ntfy (we already have an equivalent, or they need an account, or they solve a problem we do not have).
- 21 Dec 2026: Codex CLI, Bevy, Phaser, PixiJS, Three.js, React Three Fiber, Drei, Babylon.js, Rapier, Matter.js, Colyseus, Zustand, Howler.js (other engines or web-only); prisma-render (no licence, offline renderer).
- 21 Dec 2026: OpenAI "The next generation of game development" (GPT-Ada, Voyager early access): invite-only for selected partner companies, used through OpenAI's paid API or Codex; demos were Unreal games. Not available to us, paid, and nothing for Godot. openai.com is also blocked from the cloud chats; checked through news reports (Digital Trends, iClarified, Wccftech).
- 23 Dec 2026 (from the "16 repos" post): sloemo01/diorama, lhlGitHub/threejs-architecture-effects, gokayfem/reference-to-game (three.js, not Godot); michaelrubloff/splat-walkthrough (needs a graphics card, video only); Motionsites-AI/walk-in-skill (websites); TubeLabHQ/youtube-research-skills (needs an account and credits); jasonc00person/claude-copy-style, Butter-Creatives/wrap-anything (video editing).
- 23 Dec 2026 (from the 20 repos list): threejs-game-skills, three.quarks, three-vrm (three.js only); Yuka (JavaScript game AI; ours is `Mind.gd`); Tone.js (browser music code; ours is `Sound.gd`); Tauri, Capacitor (wrap websites as apps; Godot makes our PC and Android versions itself); Jolt Physics (for Godot 4.3 only as an add-on that lists no web support; Godot's own physics covers us).

## Ruins, fights on foot and buildings (owner's links, 2 Jan 2027)
The owner asked for all of these to be on the list. The plan that uses them: `docs/ruins-plan.md`.
| Tool | Link | Use it for | Mind |
|---|---|---|---|
| Poly Haven (CC0) | polyhaven.com (`api.polyhaven.com`, `dl.polyhaven.org` are allowed) | Scanned stone, plaster, wood; real props | Shrink to 1k or less before it goes in the game |
| Top-down starter kit, Nodragem (CC0) | github.com/Nodragem/top-down-action-adventure-starter-kit | Ideas: rooms that lock and spawn, breakable things, hit effects, twin-stick schemes | Made in Godot 4.7, ours is 4.3: rewrite, do not paste |
| Quaternius Modular Sci-Fi MegaKit (CC0) | quaternius.com/packs/modularscifimegakit.html | Military base, labs, derelicts: 270+ pieces | The free version is enough |
| Gothic-Like Structures, loafbrr (CC0) | loafbrr.itch.io/gothic-like-structures | Church pieces | Not opened yet |
| Kenney dungeon, graveyard, furniture kits (CC0) | kenney.nl/assets | Testing a layout fast | Too cartoon for the finished look |
| VibeGamer free models (CC0) | vibegamer.io/assets | 91 Kenney and Poly Haven models, already shrunk | |
| VibeGamer guides; rigging guide | vibegamer.io/guides; vibegamer.io/blog/ai-auto-rigging-3d-characters | New monsters: Rigify in Blender has wolf, cat and horse skeletons | Mixamo files may not go in our public project |
| PROJECT-STRIKE-AI (MIT) | github.com/iamAdarshAnand/PROJECT-STRIKE-AI | One idea: enemies that learn what works on you | Never run by its author |
| awesome-gpt-6-astra | github.com/MartinDelophy/awesome-gpt-6-astra | Ideas: Bugs Be Munchin (Godot 4 swarms), Astra Floor, HOLLOWMARK | Check each licence before using code |
| gamedev-free-resources | github.com/teamgravitydev/gamedev-free-resources | A list to search; poly.pizza for free models | Mostly Unity and Unreal; from 2024 |
| MYTHICAL_DUNGEON | github.com/Priyanksolanki9853/MYTHICAL_DUNGEON | Ideas: a gate that opens when its spawners are beaten; statues and stairs | Unity. Take no files: the art looks like other makers' packs |
| Edgar | github.com/ondrejnepozitek/edgar-dotnet | The idea of hand-made rooms joined by rules | Not installed |

## Our own test and picture scripts (`tools/dev`, Linux)
- `suites.sh` runs every test suite; `shot.sh` records a demo and takes stills; `sheet.py` lays stills on one sheet; `perf_station.gd` times the station.
- Art: `tools/gear/cut_sheets.py`, `tools/gear/place_art.py`, `tools/gear/unpink_crew.py`. The source sheets are in the owner's Drive folder "Starward Gemini art".
