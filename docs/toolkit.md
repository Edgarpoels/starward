# Starward toolkit and references

The one shared list of tools, repos and links for every chat working on Starward.
When the owner sends a new link or tool, add it here (with a one-line verdict) in a small commit.

Owner rules that decide what goes in: **free only** (no paid AI, no Tripo, no Mixamo, no asset purchases),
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
| 19 | ZzFX, github.com/KilledByAPixel/ZzFX | **Worth a look:** tiny sound-effect generator (MIT). Its maths could be ported to GDScript to make jump, hit, cut and alarm sounds with no audio files. Ask the owner first. |

## How to add to this file

One row per tool: name, link, and a verdict (in use / useful / maybe later / not for us) with the reason.
Keep the owner's rules in mind: free, asked-before-installing, UK English.
