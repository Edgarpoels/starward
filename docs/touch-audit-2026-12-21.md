# Touch controls audit, 21 December 2026

This audit covers the touch controls of two builds of the game:

- **MASTER** is `master` at `ea3ae5a` (17 Dec). It is the live website at edgarpoels.github.io/starward, the build the owner played.
- **DEV** is `claude/continue-build` at `b165b56`.

This is an audit only. No game code was changed.

Screenshots are in `docs/touch-audit/`. The overview is `docs/touch-audit/contact-sheet.jpg`.

## 1. Summary

**The live build can fire, but one stray tap removes every touch control for the rest of the session.** That is the most likely reason the owner saw "not all buttons, not even fire".

1. **The PAD toggle hides the whole pad. (Blocker, both builds.)** The toggle is a 21 dp circle in the top-right corner. It sits on top of three other things: the right end of the Intro's `Skip ▶▶` button, the `COMMS` button and the `Back (Esc)` button.
   - On the live website (Pixel 7 emulation), one tap on the right edge of `Skip` did two things at once: it skipped the Intro and it hid the pad.
   - After that the player has no D-pad, no SPACE/fire, no E and no X. Only a tiny "PAD" circle is left, and nothing explains it. See `touch-audit/web_p7-landscape_pad-gone-after-skip.jpg`.
2. **Fire is reachable only in the space fight.**
   - In **Encounter** you can fire with the pad's SPACE key (45 dp, hold to fire) or the console button `FIRE (Space)` (89×29 dp, one shot per tap). Both worked on the live site, and so did steer + fire with two fingers.
   - In **RoverSurface** fire is key F. It exists only as a **21 dp key on the screen's right edge**. Q (scan) and R (change weapon) have no button at all.
   - In **CloseCombat** and **RuinExplore** "fire" means giving orders to the crew. That works by tapping, but through 22–27 dp buttons.
3. **One tap presses two buttons. (Major, both builds.)** Touch is copied into mouse clicks (`emulate_mouse_from_touch=true`), and the pad does not stop the tap from reaching the scene. So a pad key drawn over a scene button presses both.
   - This was proven on the live site: a tap on the lower half of SPACE also pressed `POWER (R)` and switched reactor power to ENGINES.
   - The probe counted 4 to 14 places per scene where a pad key covers a scene button (the magenta marks in the screenshots).
4. **Every target is too small.** The game draws on a 640×360 canvas. On a 20:9 phone (914×411 dp) one game pixel is 1.14 dp.
   - Arrows, E, X and ESC are 35 dp. SPACE is 45 dp. V/M/G/F/D/Z/⇧/PAD are **21 dp**.
   - **Every scene button in every scene** measured 19–26 game px tall, which is 22–30 dp (red outlines).
   - On a 1600×720 phone everything is 15 % smaller still. In portrait it is 12–25 dp.
   - The usual minimum is 48 dp, which is about 9 mm.
5. **The pad is the same everywhere and is shown everywhere.** It is one fixed set of keyboard keys (`▲▼◀▶ SPACE E X ESC V M G F D Z`, plus `⇧` in DEV). It ignores what each scene needs and covers menu buttons in Title, CrewCreate, Comms, StarMap, Hangar and more.
   - Many keys that scenes need have no pad key: Q, R, P, B, Tab, 1–8, H, A, T, C, O, K, N, L, S, W, Ctrl.
   - Some pad keys do harm. In a ruin, X = **leave the ruin**. In Ruin and Hangar, E = rotate the camera. In DEV CloseCombat, the arrows pan the 3D camera.
6. **Text is small.** The smallest text is 7 game px = 8 dp. Body text is 8–10 px = 9–11 dp. Phone body text is normally at least 12 sp, so it reads only if held close. In portrait it is 4.5–6 dp, which is unreadable.
7. **Some actions need a mouse:**
   - scroll-wheel zoom: CloseCombat, RuinExplore, Hangar (there is no pinch);
   - right-drag orbit and right-click deselect: CloseCombat;
   - hover tooltips: StarportDeck, Depot, Recruit, Comms;
   - G-to-throw at the mouse position: Ruin. On touch the "mouse" is wherever the finger last was, which is the G key itself.
8. **DEV adds touch-friendly scene UI** (button bars in CloseCombat, RuinExplore, Hangar; drag-to-turn in Hangar; tap-to-walk in ruins). But it kept the same pad, and **made overlap worse**: it added a `⇧` key and more buttons under the pad.

**DEV has no new touch blocker that MASTER lacks. It carries all of MASTER's touch blockers.**

## 2. How touch was emulated

**How touch UI is switched on.** The only touch UI is the autoload `autoload/TouchPad.gd`, a `CanvasLayer` at layer 90.
- It builds `TouchScreenButton`s that inject `InputEventKey` presses, so every keyboard scene "works" with no changes.
- It turns on when `DisplayServer.is_touchscreen_available()` is true (on the web that is `'ontouchstart' in window`) or when the game is started with `-- --touch`.
- The `PAD` key hides and shows it.
- `autoload/Pad.gd` is the game-controller equivalent.
- No scene reads touch itself, except DEV `Hangar.gd`, which reads `InputEventScreenDrag`.

**Native runs.** Godot 4.3 recorded frames with `xvfb-run godot --resolution WxH --write-movie … -- --touch <demo flag>`.
- Xvfb has no touch device, so **the pad had to be forced on with `--touch`**.
- `--touch` also counts as a "demo" flag in `Main.gd`, so the game opens on StarportDeck instead of Title.
- Title was reached with a temporary probe autoload that called `GameState.goto("Title")`. It was loaded through a temporary `override.cfg` and both files were deleted afterwards. The probe also wrote every visible `BaseButton` / `TouchScreenButton` rectangle and label font size for each captured frame. Those measurements draw the outlines and give the numbers in the captions.
- Phones checked:
  - 2400×1080 at 2.625× (Pixel 7-class, 914×411 dp);
  - 1600×720 at 2× (small phone, 800×360 dp);
  - 1080×2400 portrait.
- Stretch is `canvas_items` + `keep`, so a 20:9 phone shows the 16:9 game with black side bars. The frames include those bars.

**Live website.** Playwright Chromium opened the site with `devices['Pixel 7']`, `['Pixel 7 landscape']`, `['iPhone 13']` and `['iPhone 13 landscape']`, all with `hasTouch`. Touches were real CDP `Input.dispatchTouchEvent` events, including two-finger holds. The build has no threads, so no SharedArrayBuffer is needed. It loaded in headless Chromium with SwiftShader WebGL2 in about 95 s. Section 5 has the results.

**How to read a screenshot:**
- outline colour: green ≥ 48 dp, amber 36–47 dp, red < 36 dp;
- **magenta** = a pad key lies on a scene button, so one tap hits both;
- **cyan** = two scene buttons overlap;
- the white circle is 48 dp, for scale;
- the caption gives pad key sizes, button counts, overlap counts and the smallest text in dp.

## 3. The pad as built (both versions)

| Pad key | Game px | dp on 2400×1080 | dp on 1600×720 | dp portrait | Sends |
|---|---|---|---|---|---|
| ▲ ▼ ◀ ▶ | 30 | 35 | 31 | 19 | arrow keys |
| SPACE | 39 | 45 | 39 | 25 | Space |
| E, X, ESC | 30 | 35 | 31 | 19 | E, X, Escape |
| V M G F D Z (+ ⇧ in DEV) | 18 | 21 | 18 | 12 | those keys |
| PAD (show/hide) | 18 | 21 | 18 | 12 | hides the whole pad |

- The pad is drawn **inside** the 16:9 canvas. It does not use the black side bars, which are the natural place for thumbs on a 20:9 phone.
- The right-hand "thin row" of 21 dp keys runs along the screen edge, where cases and curved screens make taps miss.
- The pad keys are labelled with keyboard keys (`SPACE`, `G`, `F`), not actions (`FIRE`, `WARP`, `SHIELDS`). The meaning of `F` changes per scene: shields, fire, flash-bang.
- `passby_press = true` is good: a thumb can slide across the D-pad.
- Multi-touch works (steer + fire was tested on the live site).

## 4. Scene by scene

Columns: **M** = MASTER, **D** = DEV. "pad" = only the generic pad key. "btn" = an on-screen scene button. "—" = no touch way. "n/a" = the action is not in that version.

Severity:
- **blocker**: the player cannot do something they must do;
- **major**: possible, but too small, hidden, overlapping or double-firing;
- **minor**: cosmetic.

### Title
Screens: `m_title_2400x1080_2.5s.jpg`, `d_title_…`, `web_p7-landscape_title.jpg`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| New career / Continue / Battle practice / Music / Sound / Full screen | btn | btn | The D-pad sits on BATTLE PRACTICE, MUSIC ON and FULL SCREEN (9 overlaps). Buttons are 30 dp tall. | major |
| Level choice (Support/Core/Stretch), practice opponent list | btn | btn | 25 dp buttons. The practice list sits under the right-edge key column. | major |
| Full screen | btn | btn | Uses `window_set_mode`. It should work on Android Chrome after a tap. **iPhone Safari has no fullscreen for a canvas**, so the address bar stays. | major (iOS) |

### Intro
Screens: `m_intro_…`, `d_intro_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Next card (click or Space) | tap / pad SPACE | same | OK | – |
| Skip ▶▶ | btn | btn | **The right end of Skip lies under the PAD toggle. Tapping it hides the whole pad** (proven on the live site). | **blocker** |

### CrewCreate
Screens: `m_crewcreate_…`, `d_crewcreate_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Pick a slot / race / sex / face, Random name / crew, LAUNCH CAREER | btn / tap | btn / tap | Race and sex buttons are 25 dp. Six race buttons overlap each other (cyan). LAUNCH CAREER touches SPACE. | major |
| Type a name | text field | same | `html/experimental_virtual_keyboard=false`, so on a phone the soft keyboard may not open. Use Random name. | major |
| Guide card Next / Skip tutorial | btn | btn | Small text links. The PAD toggle sits on the guide card's corner. | major |

### Recruit (DEV only)
Screen: `d_recruit_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Hire / Back to Personnel | n/a | btn | 25 dp. Pad SPACE/E sit on the card row. | major |
| Card details | n/a | hover tooltip | No hover on touch. | minor |

### StarportDeck
Screens: `m_starport_…`, `d_starport_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Walk left/right (A/D, ←/→) | pad ◀▶ | pad ◀▶ | Works. | – |
| Run (Shift) | n/a | pad ⇧ (21 dp) | Tiny. | minor |
| Open door (E / Enter / ↑ / Space) or click a door | pad E / tap door | same | Works. | – |
| Leave a room (Esc), room buttons | pad ESC / btn | same | Room menus are lists of 25 dp buttons. `tooltip_text` hints are hover-only. | major |

### Hangar (DEV only)
Screen: `d_hangar_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Turn the ship (drag, Q/E, ←/→) | n/a | drag ✓, pad ◀▶ / E | Drag is handled (`InputEventScreenDrag`). | – |
| Zoom (wheel) | n/a | — | No pinch. | major |
| Bays 1/2/3, Back (Esc) | n/a | btn | `Back (Esc)` sits under COMMS **and** the PAD toggle. **Tapping Back can hide the pad.** | **blocker** |
| Part list, class buttons STD/C2…C5 | n/a | btn | ESC, X, E and SPACE cover the list rows (13 overlaps). The list scrolls, and touch-drag scrolling in a `ScrollContainer` was not proven here. | major |

### Trade Depot / Comms
Screens: `d_depot_…`, `m_comms_…`, `d_comms_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Tabs, buy/sell/refine/build, dialogue choices | btn | btn | 25 dp. The right-edge keys sit on the dialogue buttons in MASTER (11 overlaps). Tooltips are hover-only. | major |
| Open comms (C) | COMMS btn | COMMS btn | 41 dp, but in the top-right corner next to PAD. | major |

### StarMap
Screens: `m_starmap_…`, `d_starmap_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Pick a star (click) | tap | tap | Stars are small dots, so it is hard to hit the right one. | major |
| JUMP, Orbit…, Scan, Sell, Captain's Log, Races | btn | btn | 12 overlaps with pad keys over the right-hand button list. Smallest text is 6 px (7 dp) in DEV. | major |

### SpaceFlight
Screens: `m_spaceflight_…`, `d_spaceflight_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Thrust (WASD / arrows) | pad | pad | OK | – |
| Brake (X / Shift) | pad X | pad X / ⇧ | OK | – |
| Enter orbit (E / Enter) | pad E | pad E | OK | – |
| View (V) | pad V (21 dp) | same | `CONTROLS: FREE (V)` btn also exists, but SPACE covers it. | major |
| Star map (M) | pad M (21 dp), btn | same | The `STAR MAP (M)` button is under SPACE. | major |

### OrbitInsertion / LaunchSequence (DEV only)
Screens: `d_orbitins_…`, `d_launch_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Watch / SKIP ▸ | n/a | btn | SKIP is 25 dp and the right pad cluster covers it (6 overlaps). | major |

### OrbitalScan / landing
Screens: `m_orbitscan_3s/10s/20s`, `d_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Scan, Analyse, Map, Land, Log survey, Leave orbit | btn | btn | The ▼ key sits on SCAN. | major |
| Pick a landing site (click map) | tap | tap | OK | – |
| Plan angle / brake / chute, COMMIT, BACK | btn | btn | 11 overlaps: the D-pad covers ANGLE− / ANGLE+, and SPACE covers COMMIT / BACK. | major |
| Burn (Space / ↑ / W, or hold THRUST) | pad / hold btn | same | The THRUST button works by holding, but ◀ / ▲ sit on it. | major |
| Rotate lander (← / → / A / D, or ◀ ▶ btn) | pad / btn | same | Duplicate controls overlap each other. | minor |

### RoverSurface
Screens: `m_rover_…`, `d_rover_…`, `…_1600x720_10s`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Drive / steer (WASD / arrows) | pad | pad | OK | – |
| Jets (Space) | pad SPACE | same | OK | – |
| **Fire (F, hold for mortar/net)** | pad F (21 dp) | same | **The only fire control is a 21 dp key on the right edge (18 dp on a small phone).** It is unlabelled ("F"). | **blocker** |
| Scan pulse (Q / Tab) | — | — | No touch way. | **blocker** |
| Change weapon (R) | — | — | No touch way. | **blocker** |
| Mine / board / interact (E / Enter) | pad E | pad E | OK | – |
| Field guide (G), overview (Z) | n/a | pad G / Z (21 dp) | Tiny. | minor |
| Info [?] buttons | btn | btn | SPACE covers them. | minor |

### RuinExplore (DEV only)
Screen: `d_ruin_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Walk / attack (click a tile) | n/a | tap | OK, and the best touch scene. | – |
| Map, Disarm, Weld, Sentry, Grenade (tap to aim), Dodge, Lift, Squad, Exit | n/a | btn | Buttons are 19 game px = 22 dp tall. `EXIT ⇧` overlaps COMMS. | major |
| Turn the camera (Q/E) | n/a | pad E only | Turns one way only. Q is missing. | major |
| Zoom (wheel) | n/a | — | No pinch. | major |
| Select crew 1–8 | n/a | tap the party strip | 10 px rows (11 dp). | major |
| Pad X = **exit the ruin** | n/a | pad X | A big, central pad key that leaves the ruin by accident. | major |
| Pad G = throw at the mouse | n/a | pad G | It throws at the finger position, which is the G key itself. | major |

### Encounter (space fight, including Battle Practice)
Screens: `m_encounter_8s/15s`, `m_practice_…`, `d_encounter_…`, `d_practice_…`, `web_p7-landscape_fight_double-hit.jpg`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Turn, thrust, reverse (arrows / WASD) | pad | pad | OK. ▼ sits on SCAN/HAIL, and ◀▶ sit on the log. | major |
| Brake (X) | pad X | pad X | OK | – |
| **Fire laser (hold Space)** | pad SPACE (45 dp) + `FIRE (Space)` btn | pad SPACE + `FIRE 1 (Space)` btn | **Works** (live site). The button fires one shot per tap; holding SPACE fires continuously. **The lower half of SPACE sits on POWER: one tap fires and changes reactor power** (live site). | major |
| Fire hardpoint 2 (hold E) | n/a | pad E + `FIRE 2 (E)` btn | E sits on POWER/WARP. | major |
| Missile (Q) | `MISSILE (Q)` btn | via FIRE 1/2 if missile | No pad key, but there is a button. | minor |
| Shields (F) | btn + pad F (21 dp) | same | OK by the button. | minor |
| Power (R) | btn | btn | SPACE/E sit on it, causing double hits. | major |
| **Warp out (hold G for 3 s)** | pad G (21 dp) only | same | The `WARP OUT (G)` **button only shows a tip**. The only touch way is to hold the 21 dp G key on the edge for 3 s. | **blocker** (escape is not reachable at a usable size) |
| Pause (P) | — | — | No touch way. | major |
| Board (B) | n/a | `BOARD (B)` btn when ready | OK | – |
| Ship sheet (Tab / I) | n/a | — | No touch way. | major |
| Gravity / handling drive (hold Shift) | n/a | pad ⇧ (21 dp) | Tiny. | major |
| Scan, Hail, dialogue choices, [?] cards | btn | btn | The right-edge keys sit on the dialogue buttons. The [?] buttons are 29 dp and the small help chips (LASER ?, SHIELD ?) are smaller still. | major |
| Coach text "hold ← or → (A or D)" | – | – | It names keyboard keys, not the pad. | minor |

### Boarding / CloseCombat
Screens: `m_board_10s/20s`, `d_board_10s`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Select crew (1–5 / 1–8, click) | tap crew btn | tap crew btn | Crew buttons are 23 dp. In DEV the D-pad sits on them (Rin, Ezra, Sam). | major |
| Pause (Space) | pad SPACE | pad SPACE + btn | OK | – |
| Orders: All / Hold / Retreat / Dodge / Stance / Turn / Line / Overview / Board / Recall / Vent | n/a | btn | Buttons are 24 game px = 27 dp. ▼ sits on HOLD. Some greyed-out buttons are hard to tell apart. | major |
| Stance (G), Flash (F), Seal (D), Zoom (Z), View (V) | pad 21 dp | pad 21 dp / btn | Tiny and unlabelled. | major |
| Medbay / hold (H), Repel (A), Board (B), Recall (X) | n/a (M has fewer orders) | btn for some; H and A have no pad key | Partly missing. | major |
| Frame squad (C), Finisher cam (K), save squad (Ctrl+1–3), queue move (Shift + click) | n/a | — | No touch way. | minor |
| Orbit the 3D camera (right-drag), zoom (wheel), deselect (right-click) | — | — | Mouse only. In DEV the pad arrows pan the camera instead. | major |
| Reactor power +/− (click the small arrows) | tap | tap | 12 px arrows (14 dp). | major |

### Ending
Screens: `m_ending_…`, `d_ending_…`

| Action | M | D | Problem | Severity |
|---|---|---|---|---|
| Back to the title / Attack the flagship | btn | btn | The D-pad sits on "Back to the title". | major |

## 5. Live website in a real browser (Playwright, Chromium)

Pixel 7 landscape gives a **863×360 CSS px** page: Playwright models the browser bar by taking 52 px off the 412 px screen height. The canvas fills the page (`canvas_resize_policy=2`) and the game is letterboxed to 640×360, so 1 game px = 1.0 dp.

- **It loads** in headless Chromium: WebGL2 through SwiftShader, no threads, no COOP/COEP needed. It took about 95 s through the proxy. There is no progress bar after the splash.
- **The pad appears on its own**: `ontouchstart` is true and `maxTouchPoints` is 1, so `is_touchscreen_available()` is true.
- **Title:** buttons respond to taps. The D-pad covers BATTLE PRACTICE, MUSIC ON and FULL SCREEN (`web_p7-landscape_title.jpg`).
- **Battle Practice fight:**
  - Holding pad SPACE fired. The log said "Laser: out of range".
  - Tapping `FIRE (Space)` fired; the red beam is visible.
  - ▲ + SPACE held together worked: engine 100 %, laser fired.
  - **A tap on the lower half of SPACE also pressed POWER, which switched to ENGINES** (`web_p7-landscape_fight_double-hit.jpg`).
- **New career:** the level choice opens the Intro. **One tap at the right edge of `Skip ▶▶` skipped the Intro and hid the pad.** CrewCreate then showed only a 21 dp "PAD" circle on the guide card's corner (`web_p7-landscape_pad-gone-after-skip.jpg`).
- **Portrait (Pixel 7, iPhone 13):** the game is a 412×232 dp strip with black above and below. Pad keys are 12–25 dp and text is 4.5–6 dp. There is no "rotate your phone" prompt. The web build cannot lock orientation (`handheld/orientation` applies only to Android/iOS exports). See `web_p7-portrait_*.jpg`.
- **iPhone 13 landscape** (Chromium with iPhone viewport and user agent, **not real Safari**): the viewport is 750×342, so 1 game px = 0.95 dp. On a real iPhone Safari's toolbar and the home bar eat more, and the Fullscreen API is not offered for a canvas.
- **Full-screen prompt:** the game shows none. `FULL SCREEN (F11)` is on the Title only. Its label names a key the phone does not have.
- **Canvas scaling:** fractional `canvas_items` scaling is sharp. The game never uses the extra width of a 20:9 screen: 19 % of the screen is black bars where thumbs rest.

## 6. Fix plan: one touch layout for the whole game

### 6.1 Principles

1. **Touch UI is part of each scene, not a keyboard emulator.** Keep `TouchPad.gd` as the engine, and let each scene **declare its controls**. For example, a `touch_controls()` method or a `const TOUCH := [...]` in the scene that returns `[{id, label, icon, key, hold}]`. On `Guide.on_scene` / `Main._goto`, `TouchPad` rebuilds the cluster from that list. Scenes that declare nothing (menus) get **no pad at all**.
2. **Buttons are named by action** (FIRE, WARP, SHIELDS, SCAN), never by key. Hold actions show a fill ring (WARP, 3 s).
3. **Size:** at least 48 dp. Primary buttons (FIRE, the joystick) 64–72 dp. Computed from the real screen, not the 640×360 canvas: `size_px = dp * DisplayServer.screen_get_scale()`, or from the window height in inches. Put the pad on its own `CanvasLayer` that is **not** stretched by the 640×360 canvas (use `get_viewport().get_visible_rect()` and inverse-scale), so it can **use the black side bars** of 20:9 phones.
4. **No double hits.** After a pad key is pressed, mark the input handled (`get_viewport().set_input_as_handled()` in the pad's `_input` for that touch index). Also set `input_devices/pointing/emulate_mouse_from_touch` per touch: keep it on, but swallow the matching emulated mouse events for touches that started on a pad button. Alternatively, use `Control` buttons with `mouse_filter = STOP` instead of `TouchScreenButton`. In addition, **no scene button may sit under the pad zones**: scenes get a "safe rect" from `TouchPad.safe_rect()` and lay out their button bars inside it.
5. **No hide-everything toggle in a hot corner.** Remove `PAD`, or move it into a settings menu as "Touch controls: Auto / On / Off".
6. **Safe areas:** read `DisplayServer.get_display_safe_area()` and keep 16 dp clear of the edges, notch and home bar. Nothing goes on the outermost edge column.

### 6.2 Layout (landscape)

```
┌──────────────────────────────────────────────────────────────┐
│ [≡ MENU] [COMMS] [MAP]     top bar 48 dp, inside safe area  [❚❚] │
│                                                              │
│                                                              │
│   (joystick                                   [ALT 2] [ALT 3] │
│    appears where           game view           [ALT 1]        │
│    the left thumb                                    ( FIRE ) │
│    lands, 120 dp)                              [SECOND] 72 dp │
└──────────────────────────────────────────────────────────────┘
```

- **Left thumb:** a floating virtual joystick, with an optional D-pad. It replaces the four arrow keys, maps to WASD/arrows, and has analogue strength where scenes can use it.
- **Right thumb:** one big **primary** button (72 dp) and a **secondary** (56 dp) under the thumb, plus up to 3 context buttons (48 dp) in an arc above. No more than 5 on the right.
- **Top bar:** menu (Esc / pause), COMMS, the scene's map or view button, and pause.
- **Menus and dialogue scenes:** no pad. Buttons at least 48 dp tall: raise `UI.button` height and font on touch through a `UI.touch_scale` theme constant. Dialogue lists become one column of large rows.
- **Pinch** = zoom, **two-finger drag** = orbit or pan, **long-press** = the old right-click or tooltip. Show tooltips as a tap-to-open info sheet.
- **Portrait:** show a "Turn your phone sideways" overlay in the web build (`OS.has_feature("web_android") or OS.has_feature("web_ios")` and the window taller than it is wide). The native export already locks landscape.

### 6.3 What each scene needs

| Scene | Left | Primary | Secondary | Context (≤ 3) | Top bar / other |
|---|---|---|---|---|---|
| Title, CrewCreate, Recruit, Depot, Comms, StarMap, Ending, Intro | – | – | – | – | no pad; 48 dp buttons; Skip and Next big at the bottom right |
| StarportDeck | joystick (walk) | ENTER (E) | RUN (hold ⇧) | – | menu |
| Hangar | drag to turn, pinch to zoom | – | – | SHIP / LANDER / ROVER | Back |
| SpaceFlight | joystick (thrust) | ENTER ORBIT (E) | BRAKE (hold X) | VIEW (V) | STAR MAP |
| OrbitInsertion, LaunchSequence | – | SKIP | – | – | – |
| OrbitalScan | ◀ ▶ (rotate) | BURN (hold) | – | the scene's own plan buttons, moved out of the pad zone | – |
| RoverSurface | joystick (drive) | **FIRE (hold for mortar)** | JETS (hold Space) | SCAN (Q) · WEAPON (R) · ACTION (E) | GUIDE (G), OVERVIEW (Z) |
| RuinExplore | tap to walk, pinch to zoom, two-finger twist to turn (Q/E) | – | – | GRENADE · DODGE · LIFT | crew portraits 48 dp; MAP; remove pad X (exit) |
| Encounter | joystick (turn and thrust) | **FIRE 1** (hold) | FIRE 2 / MISSILE | SHIELDS (F) · **WARP (hold G, ring)** · POWER (R) | pause (P), ship sheet (Tab), SCAN, HAIL, BOARD when ready |
| CloseCombat (boarding) | two-finger drag to orbit, pinch to zoom | PAUSE (Space) | – | STANCE (G) · FLASH (F) · SEAL (D) | crew portraits 48 dp; orders bar (Hold/Retreat/Board/Recall/Medbay/Repel) at 48 dp; long-press to deselect |

### 6.4 What to reuse

- `TouchPad._send()` key injection: keep it, so scene logic does not change. It already supports hold (pressed/released) and multi-touch (`passby_press`).
- The scene button bars already in DEV (`Encounter._keys()`, `CloseCombat._build_keys()`, the RuinExplore action row, the Hangar bay tabs, the OrbitalScan THRUST/◀/▶). Make them 48 dp on touch and move them out of the thumb zones. Some on-screen buttons can then be dropped from the pad.
- `Hangar.gd`'s `InputEventScreenDrag` handling is the model for drag/orbit in CloseCombat and RuinExplore. Add `InputEventMagnifyGesture` (pinch) next to it.
- `Pad.gd` (game controller) already maps actions per scene. Its table can seed the per-scene touch lists.
- `--touch` stays for desktop testing. Also add `--touch` handling that does **not** count as a demo flag in `Main.gd`, so `--touch` alone opens the Title.

### 6.5 Order of work

1. **Today (small, high value):**
   - remove or move the PAD toggle;
   - swallow touches that start on pad keys (no double hits);
   - add Q and R for the rover, and make the rover's F a labelled 56 dp FIRE;
   - make the Encounter `WARP OUT` button a hold-to-warp button;
   - publish.
2. Per-scene control lists and the safe rect, so no buttons sit under the pad.
3. Sizes in dp, the pad in the side bars, the joystick.
4. Pinch, two-finger orbit, long-press, the portrait overlay.
5. Larger `UI.button` and text on touch (body text at least 12 sp, which is about 11 game px at 1.14 dp/px).

## 7. What this emulation cannot prove

- **Real finger feel:** contact area, thumbs covering the screen, accidental palm touches, curved-edge screens.
- **Real multi-touch on real hardware.** Two-finger input was tested through Chrome DevTools touch events only.
- **Performance and heat** on a mid-range phone in WebGL2. The runs here used software rendering (lavapipe, SwiftShader).
- **Real browser chrome:**
  - Android Chrome's collapsing address bar, Samsung Internet, the iOS Safari toolbar and home indicator, and pull-to-refresh;
  - whether `requestFullscreen` is accepted after a Godot button tap;
  - safe-area insets on notched phones (the punch-hole drawn in the frames is illustrative only).
- **Real Safari/WebKit:** the iPhone runs used Chromium with an iPhone viewport.
- **Soft keyboard** for the name field.
- **Touch scrolling of `ScrollContainer` lists** (Hangar and Starport room lists). Not exercised.
- **Audio unlock** after the first tap. Not checked.
