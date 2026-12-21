# Combat and run animation reference: side-view 2D cutout fighter

Tags used on every number:
- **[S]** = the number comes from a named source (listed in section 7).
- **[E]** = my estimate or industry rule of thumb, chosen to fit [S] data. Tune it in the game.

Research limits: WebFetch could not reach outside hosts from this session, so everything here comes from search-result summaries, not full pages. Sources I could not open in full are marked "(summary)".

## 0. Conventions for the tables (side view, character faces +X, toward the enemy)

| Bone | Angle meaning |
|---|---|
| Torso lean | 0 = upright. + = leaning forward toward the facing direction. − = leaning back. |
| Thigh | Measured from vertical (hanging down). + = swung forward. − = behind the body. |
| Knee | 0 = straight. + = flexion (shin folds back). |
| Foot | 0 = sole flat, square to a vertical shin. + = toes up (dorsiflexion). − = toes down (plantarflexion, heel up). |
| Upper arm | Measured from vertical (hanging). + = forward. 90 = horizontal, pointing at the enemy. |
| Elbow | 0 = straight. + = flexion. |
| Sword | Blade angle relative to the forearm line. 0 = continuing the forearm. |

"Near" means the limb toward the camera, drawn in front. "Far" means the limb behind the body. In side view, an arm or leg crossing the body is best shown by **swapping its draw order** (far to near) on the frame where it passes the torso [E].

---

## 1. Run cycle (side view)

### 1.1 Facts from sources
- **Stance share of the cycle** (time the foot is on the ground): walking 62%, running 31%, sprinting 22% [S: Mann/Hagy, PubMed 7416353]. So each foot is down about 30–35% of the cycle, and there are **two flight phases** of roughly 15–20% each.
- **Knee:** about 25° flexion at foot strike, about 40° at mid-stance (the down pose), and a swing peak of about 90° [S: Taylor & Francis text]. Physio-pedia gives a mid-swing peak of **125°** (heel near the buttock) [S]. Faster running gives a higher peak.
- **Hip flexion:** about 45–50° at strike and a swing peak of about 55° [S: Taylor & Francis, Physio-pedia]. Peak swing flexion is about 40° when jogging, 60° when running and 80° when sprinting [S: Uni-Konstanz ISBS].
- **Center of mass:** lowest at **mid-stance** (the leg compresses like a spring) and highest **during flight** [S: Suunto, Sacred Heart poster]. Vertical oscillation is 6–9 cm for most recreational runners, about 8 cm on average for men and 7.3 cm for women [S: Suunto]. That is about **4–5% of body height**.
- **Contact:** runners land on the ball of the foot or the midfoot, not the heel, in the Disney/AnimSchool reference [S: AnimSchool]. Animators use the key poses **Contact > Down > Push > Peak (flight) > Contact** [S: AnimSchool]. Williams-based notes describe the down pose as a crouch that builds energy and the up pose as a jump [S: student notes on Williams].
- **Elbow** about 90° on flat ground, more bent uphill, more open downhill [S: Outside/Running Mag]. **Trunk lean** about 10° is a common figure, but it is coaching opinion, not a measurement [S].

### 1.2 Key poses: one stride = 2 steps
The table describes the **right (near) leg** stepping. The left (far) leg mirrors it half a cycle later.
Note: hip flexion in the literature is measured against the pelvis, and the pelvis tilts forward by about 10°. Thigh-from-vertical is therefore about 10° less forward than "hip flexion" [E].

| Pose (% of cycle) | Hip height | Near (stance) thigh / knee / foot | Far (swing) thigh / knee / foot | Torso | Near arm (opposite to the near leg) upper / elbow | Far arm upper / elbow |
|---|---|---|---|---|---|---|
| **Contact** (0%) | mid, falling | +25…+30 / 20–25 [S≈25] / +5 (ball or midfoot) | −20 / 95–110 (heel rising behind) | +8 | −30 / 80 (back) | +30 / 95 (forward, fist at chest) |
| **Down / compression** (≈12%) | **LOWEST** (−4…5% of height vs. standing) | +5 / 40–45 [S≈40] / flat, shin leaning +15…+20 | 0…+10 / 110–125 [S 90–125] (heel tucked under the hip, passing) | +10 | −5 / 90 | +5 / 90 (arms passing the hip) |
| **Push-off / up** (≈30–35%, toe-off) | rising | −20…−25 / 10–20 (almost straight) / −30…−40 (heel high, toes push) | +40…+50 [S peak ≈55–60 hip] / 90–100 (knee drives forward and up) | +10 | +35…+45 / 85 | −40 / 100 (hand behind the hip) |
| **Flight / peak** (≈40–45%) | **HIGHEST** (+1…2% above standing) | −15 / 60–90 (rear leg folding up) | +40 / knee opening 90 → 40, foot reaching / +10 | +8 | +30 / 90 | −35 / 95 |
| **Contact (other foot)** (50%) | mid | mirror of the 0% row with the legs swapped | | | | |

All angles are [E] unless marked [S]. Values are for a moderate run. For a sprint: thigh peak +65…+70, knee fold 125–140, torso +15…+20, arm swing ±60, and flight takes up more of the cycle.

### 1.3 Timing
- Real cadence is about 165–185 steps/min [E, common coaching figure]. That gives about **20 frames per step and about 40 frames per stride at 60 fps**.
- Games usually stylize faster than that: **about 16–24 frames per stride at 60 fps** (8–12 per step) reads as an energetic run [E].
- A common split per step [E]: contact 1 key → down held slightly longer (ease in) → push-off fast → flight fast → contact.
- Place the down pose about 25% into each step, and the peak about 75–85% into each step.
- **Hip bob curve:** close to a sine wave at twice the stride frequency, with its trough at the down pose and its peak in flight. Amplitude is 4–5% of body height [S-based].
- **No foot sliding:** ground speed must equal (stride length ÷ stride time). Lock the planted foot's world X from contact until toe-off and solve the hip motion to match it, or tune the cycle speed to the movement speed [E].

### 1.4 Why a run looks "weird", and the fixes [E]
1. **No flight phase.** If both feet are on the ground at the same time, it reads as a fast walk. Make sure neither foot touches during 15–20% of each step.
2. **No knee fold on the swing leg.** The heel must come up toward the buttock (knee 100–125°) as the leg passes under the body. This is the biggest "it's running" cue.
3. **Hips don't bob, or they bob at the wrong time.** The lowest point must be at the down pose, just after contact, not at contact.
4. **Arms swinging straight from the shoulder like pendulums.** Keep the elbows locked near 90°. Swing the upper arm ±30–45° in opposition to the legs. The hands travel from hip to chest height and do not cross the body's centre line much.
5. **Overstriding.** If the contact foot lands far ahead of the hip, the run looks like braking. Land the foot only slightly ahead of the hip (contact thigh about +25°, not +45°).
6. **Perfect symmetry and a rigid torso.** Add a ±2–3° torso rock and a 1–2 frame overlap delay on the head, and on hair or cloth if they are bones.
7. **Feet sliding.** See 1.3.
8. **Linear interpolation.** Ease into the down pose and snap out of push-off. Spring motion is fast-slow-fast, not even spacing.

### 1.5 Race or body-type variation [E]
Change these parameters per race. Keep the pose structure the same.

| Parameter | Agile / light | Baseline | Heavy / slow |
|---|---|---|---|
| Stride period (frames at 60 fps) | 16–18 | 20–22 | 26–30 |
| Torso lean | +12…+15 | +8…+10 | +4…+6 (upright, chest out) |
| Swing knee fold peak | 125° | 110° | 90° |
| Swing thigh peak | +55 | +45 | +35 |
| Hip bob amplitude | 3% (smooth, low) | 4–5% | 6% bounce but **shorter flight**, longer down hold |
| Flight per step | 20% | 15% | 8–10% |
| Arm swing | ±45, elbow 80 | ±35, elbow 90 | ±25, elbow 100, arms held wider |
| Overlap/settle frames after contact | 1 | 2 | 3–4 (flesh/armour settle) |

---

## 2. Unarmed attacks

### 2.1 Frame-data norms (60 fps)
Sourced anchors:
- The fastest move for each Street Fighter 6 character is a 4-frame startup [S: GameSkinny].
- Ryu's crouching light punch: 4 frames startup, 2 active [S].
- Ryu's standing heavy kick (his roundhouse): **12 frames startup, 4 active** [S: GameSkinny].
- Tekken jabs are **i10** and Tekken df+1 is i13–14 [S: tekkendocs]. Tekken counts startup differently and its moves are slower overall.
- Street Fighter "startup" includes the first active frame, so total = startup + active + recovery − 1 [S: SuperCombo].
- Elite roundhouse kick execution takes **0.30–0.35 s** [S: Boey & Xie, cited in PMC review]. That is 18–21 frames, which matches 12 startup + 4 active + a fast retract.
- Sifu's Pak Mei master threw **9 strikes in under 1 second**. Sloclap **hand-keyframed** most of the combat (motion capture only for takedowns) so it would stay readable under gameplay constraints [S: Digital Trends, Unreal interview].

| Move | Startup | Active | Recovery | Total | Notes |
|---|---|---|---|---|---|
| Jab (lead) | 4–5 [S≈4] | 2–3 | 7–10 | ≈14–17 | snaps back along the same line |
| Cross (rear straight) | 6–8 | 3 | 14–18 | ≈24 | |
| Hook | 8–11 | 3 | 16–20 | ≈28 | |
| Uppercut | 7–10 | 4 | 20–26 (launcher) | ≈33 | big whiff recovery |
| Elbow | 6–8 | 2–3 | 12–16 | ≈22 | short range |
| Knee | 7–10 | 3 | 16–20 | ≈28 | |
| Front kick (teep) | 9–12 | 3 | 18–22 | ≈32 | pushes the target away |
| Roundhouse | 12 [S] (10–16) | 4 [S] | 20–24 | ≈36 | |
| Spinning back kick | 14–20 | 3–4 | 22–28 | ≈44 | |
| Sweep | 8–10 | 2–3 | 22–28 | ≈36 | heavy whiff punish |

Every row is [E] except the cells marked [S].

**For a squad or auto-battler view, multiply startup by about 1.5–2.** Viewers are not reacting frame by frame, and the windup is what makes a hit readable. Keep active frames short and recovery long-ish so each hit "lands" [E].

### 2.2 Body mechanics per move (side view)
**Guard stance [E]:**
- Feet: lead foot forward. Lead thigh +15, knee 20. Rear thigh −15, knee 20, rear heel slightly up.
- Torso +5.
- Lead arm: upper +45, elbow 100 (fist at chin height, forward).
- Rear arm: upper +25, elbow 130 (fist at the jaw).
- Idle: bounce 1–2% of height every 30–40 frames, with the arms lagging by 2 frames.

Shared rule [E]: **the off hand returns to guard on every strike.** Power comes from the ground: foot pivot → hip → shoulder → hand. In a 2D side view, show hip and shoulder rotation through: (a) torso lean, (b) the far shoulder pivot sliding forward 3–6 px, (c) swapping draw order. Each joint in the chain starts 1–2 frames after the one before it (proximal to distal; a Taekwondo study confirms proximal-to-distal sequencing for kicks [S: PMC4633266]).

| Move | Anticipation (key A) | Strike (key B, active) | Recovery |
|---|---|---|---|
| **Jab** | 1 frame: lead shoulder drops slightly, torso +3 | Lead upper arm +88, elbow 5. Torso +10, lead shoulder forward. Rear hand stays at the chin | Snap back along the same line to guard |
| **Cross** | Rear knee dips 5°; torso turns slightly back (−3) | Rear heel up (foot −25), rear thigh 0. Torso +15. Far shoulder slides forward. Rear upper arm +90, elbow 0, **far arm swapped in front**. Lead hand pulled to the chin | Rear arm retracts, then the stance resets |
| **Hook** | Weight onto the lead leg; torso turns back −5 | Lead upper arm +85, **elbow locked at 90°**, forearm horizontal across the face line. Lead heel turns out (foot shown edge-on). Torso snaps from −5 to +10 | Arm follows through past the centre line by 10–20°, then returns |
| **Uppercut** | Knees bend +15, torso dips +15 and toward the rear hip; rear upper arm −10, elbow 90 (fist low) | Legs extend (heels up). Rear upper arm rises to +50…+60, elbow 70 (fist at the enemy's chin). Torso ends at −5 (leaning back) | Long recovery; fist overshoots upward 1–2 frames, then guard |
| **Elbow** | Small turn back −5 | Upper arm +90, **elbow 150** (forearm folded, point leading). Torso +15 | Short |
| **Knee** | Hands reach forward or clinch (upper arms +70, elbows 60) | Rear thigh drives from −20 to **+85…+95**, knee 120 (shin tucked), support heel up. Hips push forward. **Torso −10** (lean back), hands pull down | Leg drops back to stance |
| **Front kick / teep** | Chamber: thigh +85, knee 100 | Knee snaps to 10–20, foot dorsiflexed (heel or ball strikes). **Torso −15…−20** for balance | Re-chamber 3–4 frames, then step forward or back |
| **Roundhouse** | See 2.3 | | |
| **Spinning back kick** | Step across, turn the back to the target | Facing flips; heel-first thrust backward | See 2.3 |
| **Sweep** | Drop low: support knee 110–130, torso +30 (a hand may touch the floor) | Sweeping leg **straight** (knee 0–10), foot hooked (+15). Thigh arcs from −60 to +80 **along the ground** | Long, low recovery, then rise up; full-spin version flips facing like the back kick |

### 2.3 Roundhouse kick in side view (the hard one)
Real biomechanics [S]:
- Phases are Chamber → Preparation → Extension → Recoil [S: PMC5571909 summary].
- Foot speed comes from pelvic axial rotation around the pivot hip, then hip abduction and flexion, then knee extension [S: PMC5571909, PMC4633266].
- The support foot **pivots on the ball until the toes point away from the opponent** [S: Wikipedia, Turning kick].
- The Taekwondo chamber hides which kick is coming. Muay Thai rotates the whole leg like a bat with less chamber [S].
- Peak foot speed is 13–16 m/s [S].

How 2D games show it [S: WPI pixel-artist chapter, Summer Engine asset, Slynyrd Pixelblog 53]:
- A heavy roundhouse can be drawn in **4 key frames**: the first shows "the back knee lifted and chambered high, torso leaning back and twisting away".
- Add about **2 prep frames** to imply power.
- Guile's spinning kick is a full 360° in about **9 frames**.
- Sagat-style kicks save frames by **playing the windup backwards** for the recovery.

Keyframes for the cutout rig. Kicking leg = rear (far) leg. Times are frames at 60 fps; this is the "game" version, about 36 frames total. Angles are [E].

| Frame | Pose | Kick thigh / knee / foot | Support leg | Torso | Arms | Tricks |
|---|---|---|---|---|---|---|
| 0 | Guard | −15 / 20 | lead +15 / 20 | +5 | guard | |
| 4 | **Shift** (prep) | −25 / 30, heel up | weight onto the lead leg, knee 25 | +10 | rear arm starts swinging down | small dip = anticipation |
| 8 | **Chamber** | **+75 / 125** (shin tucked, foot under the buttock) | support heel turns toward the target (draw the foot shorter or edge-on) | **−15** | rear arm swings back to −40, lead fist at the face | **draw order: the kicking leg moves IN FRONT of the torso** |
| 11 | **Turn-over** | +95 / 100 (thigh horizontal, knee pointing at the target) | toes now point away (foot sprite flipped or short) | **−30** | rear arm −60 (counterbalance) | 1 smear frame of the shin |
| 12–15 | **Extension (ACTIVE, 4f)** | +95…+100 / **0–15**, foot plantarflexed −40 (instep/shin strikes) | support knee 15 | **−35…−45** (head well away from the target) | rear arm −70 straight; lead hand guards the jaw | foot arc trail of 100–140° from low behind to the target |
| 18 | **Recoil** | +80 / 120 (re-chamber) | | −20 | | play frames 8–11 in reverse |
| 24–36 | **Land** | either back to guard (−15) or **step-through**: land forward as the new lead leg | | +5 | guard | 2-frame settle; a step-through gives a free stance swap for the next combo hit |

The key visual cue is the **torso leaning back hard**: the head travels the opposite way to the foot.

### 2.4 Spinning back kick and spin moves [E]
1. Step the lead foot across the rear foot (thigh +10). Torso turns away.
2. Flip the character's facing (scaleX = −1) **between frame 30% and 40%** of startup, on a frame with a smear or blur, so the flip is hidden.
3. After the flip the back faces the target. The head looks over the shoulder (head rotates 20–30° back toward the target).
4. Kicking leg: chamber at thigh +60 / knee 120. Then thrust **straight backward**, heel first: thigh to "behind" at about −85, knee 0–10, foot dorsiflexed +10. **Torso pitches forward +40…+60** to balance.
5. Recover by re-chambering, then flip facing back on the landing frame.

A 360° spin should take 8–12 frames total for the turn [S: the Guile example ≈ 9 frames].

### 2.5 Combo grammar (how games build strings)
- **Alternate limbs and sides:** jab (lead) → cross (rear) → hook (lead) → roundhouse (rear). Each hit starts from where the last one ended, so recovery of hit N becomes anticipation of hit N+1. Let a step-through become the new stance [E].
- **Escalate:** hits 1–2 are fast and short with small hitstop. The last hit has a long windup, a big hitstop and a knockback or launch [S, same principle as the MoCap Online combo escalation].
- **Cancel windows:** let the next attack start in a window that opens after the last active frame, before the recovery ends. The tail of the recovery only plays if no input comes [S: Cooper/Game Developer, God of War cancel article].
- **Arkham free-flow:** enemies clearly telegraph before they strike, and the system uses auto-targeting with blended animation states to keep the rhythm [S, secondary: gamedesignskills]. I found no source for the warp distances.
- **Sifu:** about **160 moves, each designed for a particular situation** [S: GamesRadar]. Variety comes from many context-specific moves, not long fixed strings.
- I found no researchable frame data for Sleeping Dogs, Yakuza or Absolver. Treat them as the same grammar.

Suggested strings for an AI fighter [E]:
- Light: jab-jab-cross.
- Medium: jab-cross-hook-low kick.
- Heavy: cross-uppercut (launch).
- Kicker: teep-roundhouse (step-through)-spinning back kick.
- Grappler: clinch-knee-knee-elbow.
- Pick strings by race, and **never repeat the same string twice in a row**.

---

## 3. Sword and blade swings

### 3.1 Principles from sources
- **Fastest point of the swing at about 60–70% through the arc**, not at the end. Heavier weapons need visible weight and follow-through so the blade never stops dead [S: MoCap Online].
- Weight sets speed, arc and recovery time [S: MoCap Online].
- **Each combo attack must feel complete on its own but chain into the next** [S: MoCap Online].
- A 3-hit combo **escalates**: a fast, low-commitment horizontal first slash, then a slower second hit with more body rotation **in the opposite direction**, then the finisher [S: MoCap Online].
- If the target is at the edge of range, use a lunge or thrust with root motion so the character actually travels [S: MoCap Online].
- **Even 1–2 frames of hit stop dramatically improves impact** [S: MoCap Online].
- Left swing, right swing and diagonal swings form a state machine: the previous slash picks the next one [S: Wardance devlog].
- **Smear frames:**
  - 1 frame (sometimes 2) between key poses, drawn along the arc. A swinging sword becomes a wide flat **fan** [S: Wikipedia, Bloop].
  - Make it **100% opaque**, not a translucent blur. Letting the blade jump to the end of its arc in one frame adds power [S: Wesnoth wiki].
  - The smear must follow the true arc, or it reads as a glitch [S: CG Wire/Prolific].
- **Dead Cells:** keyframes first, using as few frames as possible until it reads, then in-betweens added before and after. Attack speed can be changed cheaply by retiming [S: Dead Cells deep dive, via summary].
- **Silksong downstrike** (unverified fan data): windup frames 1–3, active 4–15, recovery 16–24 [S?].

### 3.2 Swing library [E]
Arm angles are for the sword arm. The near arm holds the blade for one-handed weapons. Two-handed: both hands stay on the grip.

| Swing | Anticipation pose | Active arc (blade tip path) | End / follow-through | Body |
|---|---|---|---|---|
| **Horizontal (forehand)** | Upper arm −30 (back), elbow 70, blade pointing back and level, torso turned away −10 | Tip sweeps along a flat ellipse at chest height through about 160° | Upper arm +60, elbow 20, blade across the front, wrist rolled | Torso from −10 to +15; front foot steps |
| **Diagonal down** (the default first hit) | Upper arm +150 (hand above and behind the head), elbow 90, blade back over the shoulder | High-back → low-front, about 140° | Upper arm +20, blade pointing at the ground in front, elbow 10 | Torso from −5 to +20, knees bend 20 at the end |
| **Rising (upward / backhand rise)** | Upper arm +10, blade low behind or low across, torso +15 | Low-front → high, about 130° | Upper arm +150, blade above the head | Torso from +15 to −10, rises onto the toes |
| **Overhead chop** (heavy finisher) | Upper arm +170…+180, elbow 120, blade behind the head (long hold, 12–20 f) | Straight vertical down arc, about 180° | Blade tip at the ground, upper arm +45, elbow 0. **Hold 6–10 f** (impact) | Torso from −10 to +30; deep lunge (front knee 60) |
| **Thrust** | Arm pulled back: upper arm −20, elbow 110, blade horizontal at the hip | Straight line, no arc. Use a speed-line trail, not a fan | Upper arm +90, elbow 0, blade level | Big lunge: front thigh +45 / knee 70, rear leg straight. Torso +20. Root motion forward 0.5–1 body length |
| **Backhand** (2nd hit after a forehand) | Blade ends of the forehand = start pose (across the body, far side) | Reverse horizontal or diagonal, about 140° | Upper arm −20, blade trailing back | Torso unwinds from +15 to −5 |
| **Spin slash** | Torso winds −20; blade low | Facing flip at 50%. 360° body turn in 10–16 f with a full-circle fan smear | Blade out, arm horizontal | Both feet pivot; optional small hop |

### 3.3 Timing ratios [E, from fighting-game norms plus the [S] principles above]

| Class | Anticipation | Active | Recovery | Ratio | Hitstop |
|---|---|---|---|---|---|
| Light (dagger / short sword) | 4–6 | 2–3 | 10–14 | ≈1 : 0.5 : 2.5 | 3–4 f |
| Medium (sword) | 7–10 | 3–4 | 14–18 | ≈1 : 0.4 : 2 | 5–7 f |
| Heavy (greatsword / axe) | 14–22 | 4–5 | 20–30 | ≈1 : 0.25 : 1.5 | 8–12 f |
| Finisher (any weapon) | 1.5× class | +1 | 1.5× | | ×1.5 + screen shake |

- Within anticipation, spend the first 70% on a slow pull-back with an eased hold, then 1–2 frames of "snap" before active [E].
- The active window is 1 smear frame + 1–2 contact frames [E].

### 3.4 Combo templates [E, built on the [S] escalation rule]
- **One-handed sword:** diagonal down (light) → backhand horizontal (light, opposite direction, slightly slower) → overhead chop or thrust (heavy finisher, with a step or lunge).
- **Heavy weapon:** horizontal → spin slash → overhead.
- **Dual daggers:** forehand → backhand → forehand → crossing X-slash (both blades).
- Alternate **high→low, low→high and left→right** so consecutive smears never overlap.
- Slash trail colour and width should scale with weapon tier (see 4.5).

---

## 4. Game feel: making hits exciting

### 4.1 Hitstop (freeze both fighters on contact)
- **Old-school fighters:** light ≈ **9 f**, medium ≈ **11 f**, heavy ≈ **13 f**. Street Fighter II used about 14 f for every button [S: SonicHurricane "Impact Freeze"]. SF6: heavier attacks get longer hitstop, and some Punish Counters get extra-long hitstop [S: SuperCombo].
- **Smash formulas** (frames) [S: SmashWiki]:
  - Melee: ⌊d/3 + 3⌋
  - Smash 4: ⌊(d/2.6 + 5) × multipliers⌋ − 1, capped at 30
  - Electric attacks ×1.5
  - So a hit dealing 15% gives about 8–15 f depending on the game.
- **Action-game rules of thumb** [S: game-feel guides]: light 2–4 f, medium 5–8 f, heavy and parry 8–12 f. Another guide: light weapons 2–3, medium 4–6, heavy 6–10.
- **Time-based alternative:** 50–120 ms, scaled by damage from 0.03 s (light) to 0.15–0.2 s (finisher). **Skip hitstop on damage-over-time ticks.** Run the hitstop timer on real time, not scaled time [S: Godot/Unity game-feel guides].
- Implementation [E]:
  - Freeze attacker and victim. Shake the victim ±2–4 px horizontally every frame during the freeze. Keep the attacker still.
  - Let particles and the slash trail keep animating during the freeze.
  - Hold the first frame of the hit reaction pose, not the idle pose.

### 4.2 Screen shake
- **Trauma model** (Eiserloh, GDC 2016 "Juicing Your Cameras With Math") [S]:
  - trauma ∈ [0,1], added per hit, decaying linearly about 1–2 per second.
  - shake = trauma² (squared, because linear shake doesn't feel punchy).
  - offset = maxOffset × shake × perlin(t), and angle = maxAngle × shake × perlin(t).
  - Use smooth Perlin noise, not random jitter [S: Bevy example, Godot recipe].
- **Nuclear Throne pistol shot** [S: Nijman via RPS/infovore]:
  - camera kicked **6 px** opposite the aim, screenshake +4, shake fading quickly
  - bullet speed 16 px/frame, ±0–4° spread
  - The "Art of Screenshake" talk turns a dull shooter good through about 30 small tweaks [S].
- Suggested values [E]:
  - Light hit: trauma 0.1–0.15 (or none for jabs).
  - Heavy hit: 0.3. Finisher or kill: 0.5–0.6.
  - maxOffset is about 1.5–2% of screen height; maxAngle about 2–3°.
  - **Directional kick**: push the camera 3–8 px along the hit direction, then spring back over 6–10 f.

### 4.3 Hit flash, knockback, sound, camera
- **Hit flash** [S: game-feel guides]: 2 frames of pure white, then about 4 frames of a tinted accent colour. Avoid long pale fades. Others use 50–100 ms, or a 6-frame counter.
- **Knockback** [E]:
  - Light: 0.1–0.2 body widths, over 6–8 f with ease-out.
  - Medium: 0.3–0.5.
  - Heavy or finisher: 1–3 body widths plus a launch arc and a bounce or slide with a dust trail.
  - Apply knockback **after** the hitstop ends.
  - Victim hit-reaction pose: head snaps away, torso leans −15…−25, arms flail 1–2 f behind (overlap).
- **Sound** [E, consistent with the 2022 impact-feel study that says hitstop, sound coherence and camera must work together, S: Lin 2022]:
  - Play the whoosh at the start of active.
  - Play the **impact sound on the exact contact frame** (the first hitstop frame), layered: thud + crack + material (flesh, metal, energy).
  - Pitch it lower for heavy hits. Randomise pitch ±5%.
- **Camera** [E]:
  - Zoom in 3–6% for 10–20 f on heavy hits.
  - Slow motion (time scale 0.2–0.3 for 20–40 f) **only on kills or round-ending blows**. XCOM's slow-mo action cam was praised as cinematic, but players complained that its *constant* use ruined the flow, so make it occasional and optional [S: PC Gamer review, Nexus forum].

### 4.4 Feedback stacking by hit strength [E]

| Strength | Hitstop | Flash | Shake (trauma) | Knockback | Particles | Extra |
|---|---|---|---|---|---|---|
| Light (jab, slash 1) | 3–4 f | 2 f white | 0–0.1 | 0.15 bw | 3–5 sparks | |
| Medium | 6–8 f | 2 f white + 3 f tint | 0.2 | 0.4 bw | 8–12 sparks + small ring | camera push 3 px |
| Heavy (roundhouse, chop) | 10–13 f | 2 + 4 f | 0.35 | 1–1.5 bw + launch | burst + dust + impact frame decal | zoom 4% |
| Finisher / kill | 14–20 f | full-screen 1 f white or invert | 0.5–0.6 | 2–3 bw, bounce | big burst + linger smoke | slow-mo 0.25× for 30 f |

(bw = body widths)

### 4.5 Weapon tiers 1–8 (visual escalation) [E]
Keep the same animation for every tier and escalate the effects (Buck Rogers-style upgrades):
1. Plain.
2. Brighter steel.
3. Thin slash trail.
4. Coloured trail plus sparks.
5. Glowing edge plus a longer trail plus a +1 f hitstop.
6. Elemental particles on hit.
7. Afterimage smear (2 ghost frames) plus screen tint on hit.
8. Full energy arc plus shockwave ring plus an extra shake step.

Each tier also adds about +1 f hitstop and +0.05 trauma on heavy hits.

---

## 5. Making automatic or order-driven fights readable and exciting

| Game | What it does | Takeaway |
|---|---|---|
| **FTL** | Minimal UI is a driving force. One meter shows both a system's power and its health. **Pause** to manage fights. Colourblind review of the green health bars [S: Episodic Content Mag, PC Gamer, Gameranx]. A player complaint: crew fights happen very fast [S] | Pause + give orders. Keep each unit's state on the unit (a small HP bar above the head). Crew fights need **slower, readable exchanges** |
| **Into the Breach** | **Telegraphs every enemy attack** before it happens, showing the order of events. "We would sacrifice cool ideas for the sake of clarity every time" (Justin Ma) [S: Game Developer, Kotaku] | Show intent: arrows or icons for who will hit whom next, plus a windup pose held 0.3–0.6 s |
| **XCOM** | Cinematic camera for shots and cover; slow-mo rag-doll kills bring action to a static interface. Can be turned off. Constant slow-mo annoyed some players [S] | Cut-ins or slow-mo for key moments only, plus a "skip / fast" toggle |
| **Darkest Dungeon** | Few strong **poses** plus sound instead of full animation; close camera; a **quick camera push on the action** masks the pose swap [S: secondary, itch/Articulate posts, Zen Studios] | Good fit for a cutout rig: anticipation pose → snap (1 smear) → hit pose with zoom-push → recover |
| **Battle Brothers** | Faces stay readable even zoomed out; initiative order; zone of control. Critics say too much info gets hidden [S: dev blogs, bit-tech] | Clear silhouettes; turn-order bar |
| **Mark of the Ninja** | Clarity was the goal. Shows invisible information (sound as rings whose radius equals hearing range; binary light) [S: PC Gamer, Game Developer] | Visualise hidden mechanics: crit chance, armour break, threat range |
| **Research** | The style of animation playback changes how players understand causality in turn-based fights [S: Chalmers thesis] | Sequence actions; don't play everything at once |

Recommendations for the game's squad fights [E]:
1. **Stagger the action:** let at most 1–2 attacks "own" the screen at a time. Others idle in guard with small shuffles, so the eye can follow cause → effect.
2. **Telegraph:** windup pose hold plus an intent icon or arrow. A hit should never land without its attacker's anticipation having been visible.
3. **Readable results:** damage numbers that pop up and scale with damage, crit colour, "BLOCK" or "DODGE" text with a matching pose (lean back or sidestep), and HP bars over units.
4. **Rhythm:** alternate fast exchanges (light combos) with a held heavy beat (finisher with hitstop, shake and zoom). Avoid uniform cadence.
5. **Vary per race:** timing multipliers (agile 0.8×, heavy 1.3×), different strings, a different hit-reaction weight (heavy races slide less).
6. **Player controls:** pause and order, 1×/2× speed, and a skip for cinematics.
7. **Personality in idles:** breathing, weapon twirls, taunts after a kill. Cheap, and it reads as "alive".

---

## 6. Free and open materials for reference or retargeting

| Resource | What it has | Licence notes |
|---|---|---|
| CMU Graphics Lab Motion Capture DB, also mirrored by OSU ACCAD | "Martial Arts Kicks" (21 files), "Martial Arts Punches and Stances", runs. C3D; BVH mirrors on GitHub (e.g. sfd158/cmu-mocap) | CMU's site has historically allowed free use including commercial; this is from memory, so **verify**. Check each mirror's licence [S: ACCAD, GitHub] |
| Bandai Namco Research Motiondataset | About 2,900 BVH clips including fighting and running | **CC BY-NC-ND**: reference only, no commercial use or derivatives [S: CG Channel] |
| Rokoko "13 free fight animations" | Fight mocap | Licence not stated in the summary; check [S] |
| MoCap Online free sword animation pack (itch.io) | Sword attacks | Free pack; check the licence [S] |
| HDM05 (MPI) | Mocap including some kicks and punches | Research licence [S] |
| Slynyrd Pixelblog 53 "Punches and Kicks" | Pixel-art breakdowns of side-view punches and kicks | Free tutorial [S] |
| OpenGameArt "Dojo Jim" | Free martial-arts sprite set | Check the per-asset licence [S] |

Practical workflow [E]:
1. Play a mocap clip in a viewer, side-on.
2. Sample joint angles at the key poses: contact, chamber, extension, recoil.
3. Exaggerate them for the cutout: +20–30% on the extremes, plus a torso counter-lean.
4. Retime to the frame tables above, keeping fewer, stronger keys (the Dead Cells and Sifu approach).

---

## 7. Sources
Running
- Mann & Hagy, Biomechanics of walking, running, and sprinting: https://pubmed.ncbi.nlm.nih.gov/7416353/
- Taylor & Francis gait chapter: https://www.taylorfrancis.com/books/e/9780203488300/chapters/10.4324/9780203488300-34
- Physio-pedia, Running Biomechanics: https://www.physio-pedia.com/Running_Biomechanics
- ISBS / Uni-Konstanz, hip flexion vs. speed: https://ojs.ub.uni-konstanz.de/cpa/article/view/2130/1989
- Normal joint-angle table: https://pmc.ncbi.nlm.nih.gov/articles/PMC555760/table/T3
- Suunto, vertical oscillation: https://www.suunto.com/sports/News-Articles-container-page/vertical-oscillation-in-running/
- Sacred Heart spring-mass poster: https://digitalcommons.sacredheart.edu/acadfest/2023/all/189
- AnimSchool, Key Poses of a Run Cycle: https://blog.animschool.edu/?p=634
- UAL student notes on Williams' run: https://advancedandexperimentalanimationunit.myblog.arts.ac.uk/2022/03/14/week-8-walk-and-run-animation-cycle/
- Elbow angle: https://hsrc.himmelfarb.gwu.edu/smhs_psych_facpubs/1801
- Outside Run, arm form: https://run.outsideonline.com/training/getting-started/the-basics-of-arm-form-for-runners/
- Running Magazine, arm swing: https://runningmagazine.ca/?p=78687

Unarmed
- GameSkinny, SF6 Ryu frame data: https://www.gameskinny.com/tips/street-fighter-6-ryu-frame-data-analysis-guide/
- SuperCombo SF6 Game Data: https://srk.shib.live/w/Street_Fighter_6/Game_Data
- Capcom SF6 frame data: https://www.streetfighter.com/6/en-us/character/sagat/frame
- Tekkendocs: https://tekkendocs.com/t8/jin
- Roundhouse biomechanics (Muay Thai / Karate / TKD): https://pmc.ncbi.nlm.nih.gov/articles/PMC5571909/
- Proximal-to-distal kick kinematics: https://www.ncbi.nlm.nih.gov/pmc/articles/PMC4633266/
- ITF kick timing: https://pubmed.ncbi.nlm.nih.gov/26898602/
- Wikipedia, Turning kick: https://en.wikipedia.org/wiki/Turning_kick
- WPI, So You Want To Be A Pixel Artist ch.11: https://web.cs.wpi.edu/~claypool/courses/frontiers-06/samples/pixel-artist/chapter11.htm
- Slynyrd Pixelblog 53: https://www.slynyrd.com/blog/2024/11/25/pixelblog-53-punches-and-kicks
- Summer Engine heavy kick strip: https://www.summerengine.com/asset-store/gilmar-heavy-kick-strip-4-frames-a931cdf1
- Sifu (Digital Trends): https://digitaltrends.com/gaming/sloclap-sifu-animation-interview
- Sifu (Unreal Engine): https://www.unrealengine.com/en-US/developer-interviews/old-boy-john-wick-sifu-the-design-of-a-pak-mei-master
- Sifu (GamesRadar): https://www.gamesradar.com/sifu-developers-talk-about-its-160-moves-each-was-designed-for-a-particular-situation
- Batman Arkham combat analysis: https://gamedesignskills.com/game-design/batman-arkham-combat/
- GDC, Punching Across the Room in Arkham Shadow: https://schedule.gdconf.com/session/punching-across-the-room-in-batman-arkham-shadow/914380

Swords and animation principles
- MoCap Online sword melee guide: https://mocaponline.com/blogs/mocap-news/sword-melee-animation-guide
- Wardance devlog: https://darrydls.itch.io/wardance/devlog/114245/animation-design
- Smear frame: https://en.wikipedia.org/wiki/Smear_frame
- Bloop, smear frames: https://www.bloopanimation.com/the-art-of-smear-frames/
- Wesnoth, motion blurs: https://wiki.wesnoth.org/How_to_create_motion_blurs
- CG Wire, smear frames: https://blog.cg-wire.com/smear-frames/
- Dead Cells 3D-to-2D pipeline: https://www.gamedeveloper.com/production/art-design-deep-dive-using-a-3d-pipeline-for-2d-animation-in-i-dead-cells-i- (mirror: https://www.jikguard.com/news/art-design-deep-dive-using-a-3d-pipeline-for-2d-animation-in-dead-cells)
- 80.lv Dead Cells case study: https://80.lv/articles/case-study-dead-cells-character-art-pipeline
- Silksong downstrike (unverified): https://lootlore-d2ce2.web.app/en/hollow-knight-silksong/mechanics/downstrike-pogo-mechanic-silksong
- 12 principles of game animation (Cooper): https://www.gamedeveloper.com/production/the-12-principles-of-animation-in-video-games
- God of War cancels: https://www.gamedeveloper.com/game-platforms/combat-canceled-i-god-of-war-i-action-game-design
- Dark Souls 3 enemy attack anatomy: https://www.gamedeveloper.com/game-platforms/anatomy-of-an-enemy-attack-in-dark-souls-3

Game feel
- SmashWiki, Hitlag: https://www.ssbwiki.com/Hitlag
- SonicHurricane, Impact Freeze: https://sonichurricane.com/?p=1043
- Sakurai on hitstop: https://mynintendonews.com/2015/11/12/sakurai-talks-about-the-term-hitstop-used-in-fighting-games/
- Lin 2022, impact-feel features: https://faculty.washington.edu/zkwen/articles/lin22features.pdf
- Freegamesprites, 2D combat juice: https://freegamesprites.com/es/news/game-feel-2d-combat-juice-tricks
- Gamejuice, hit-stop frame trick: https://gamejuice.pages.dev/articles/hit-stop-frame-trick
- Uhiyama Lab, Unity hit feedback: https://uhiyama-lab.com/en/notes/unity/unity-game-feel-hit-feedback/
- Bugnet, hit flash: https://bugnet.io/blog/how-to-implement-a-hit-flash-effect
- Bevy 2D screen shake: https://bevy.org/examples-webgpu/camera/2d-screen-shake/
- KidsCanCode, Godot screen shake: https://kidscancode.org/godot_recipes/3.x/2d/screen_shake/
- Eiserloh talk write-up: https://gamedeveloper.com/programming/video-sprucing-up-cameras-with-math
- Infovore on Nijman / Nuclear Throne: https://infovore.org/?p=5275
- Vlambeer talk write-up: https://gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games

Squad and tactics readability
- Into the Breach, clarity over cool: https://gamedeveloper.com/design/-i-into-the-breach-i-dev-on-ui-design-sacrifice-cool-ideas-for-the-sake-of-clarity-every-time-
- Kotaku Into the Breach review: https://kotaku.com/into-the-breach-the-kotaku-review-1823365331
- 80.lv, GDC 2019 Into the Breach: https://80.lv/articles/gdc-2019-an-inside-look-at-into-the-breach
- Making of FTL: https://episodiccontentmag.com/2015/06/10/anything-but-sports-the-making-of-ftl-chapter-2-of-4/
- FTL colourblind mode: https://gameranx.com/updates/id/10666/article/ftl-to-have-colourblind-friendly-mode/
- XCOM review: https://pcgamer.com/xcom-enemy-unknown-review-2
- XCOM slow-motion complaints: https://forums.nexusmods.com/topic/1093467-getting-rid-of-slow-motion
- Darkest Dungeon (Zen Studios): https://zenstudios.com/news/3-hidden-game-design-choices-that-impact-turn-based-rpgs/
- Battle Brothers art style blog: https://battlebrothersgame.com/?p=414
- Battle Brothers combat mechanics blog: https://battlebrothersgame.com/?p=389
- Mark of the Ninja stealth rules: https://www.pcgamer.com/uk/stealth-game-design-mark-of-the-ninja/
- Reinventing stealth in 2D: https://www.gamedeveloper.com/design/reinventing-stealth-in-2d-with-i-mark-of-the-ninja-i-
- Chalmers thesis: https://odr.chalmers.se/bitstreams/ce5fb844-5724-4038-93e9-51f90c4927c7/download

Free mocap
- ACCAD motion lab data: https://accad.osu.edu/research/motion-lab/system-data
- CMU mocap mirror: https://github.com/sfd158/cmu-mocap
- Bandai Namco dataset (CG Channel): https://www.cgchannel.com/2022/05/download-3000-free-mocap-moves-from-bandai-namco-research/
- Rokoko free fight animations: https://www.rokoko.com/es/resources/rokoko-mocap-13-free-fight-animations
- MoCap Online free sword pack: https://mocaponline.itch.io/free-3d-sword-animation-pack
- HDM05: https://resources.mpi-inf.mpg.de/HDM05
- OpenGameArt Dojo Jim: https://opengameart.org/content/dojo-jim

## 8. Applied in the game, night of 17–18 Dec (second half)

What was built from this reference, and which game it follows. The game comparisons come from
general knowledge of those games, not from sources checked tonight, so treat them as [E].

| Feature | Follows | What it does in Starward | Where |
|---|---|---|---|
| Hit reactions by zone | Sifu, Batman Arkham | jab, cross, hook, elbow, roundhouse: the head snaps back; knee, teep, body blows: the body folds; sweep: the legs go; power-3 finisher: knockdown | `FightAnim.react_for`, clips `hit_head`, `hit_body`, `hit_fold` |
| Range and pressing | Arkham freeflow | punches start from about 95 px (kicks 105, clinch 74) and the attacker shuffles after a knocked-back foe so every blow in a combo lands | `AnimTest` press, `CloseCombat` close-in |
| Finisher cam | Assassin's Creed kill cams, Sifu slow motion | a knockdown pushes the camera in for 1.5 s with slow motion; timed in unslowed game time; K turns it off (saved) | `CombatView3D._killcam` |
| Parry | Black Flag counters | guard stance: light blows hit the forearms, a spark and a clang | clip `parry` |
| Swing smears | 2D fighting games | fading fans for blades, streaks for fists and feet; tier colour from tier 4 | `RigSprite3D._smear` |
| Visible bolts | X4 readability | each shot flies from the gun to the target at 40 m/s in the weapon's tier colour; the sprite's gun-or-blow matches the sim | `CombatView3D._bolt` |
| Kneeling fire | cover shooters | gunners in guard stance kneel to shoot | clips `*_kneel` |
| Surrender | Black Flag boarding | when morale breaks, terms are offered or the ship is taken, their crew kneel with hands up | clip `surrender` |
| Tilt-shift and vignette | Octopath Traveler (HD-2D) | a sharp band across the middle of each ship view, softer edges, light vignette; bloom was already on | `tiltshift.gdshader` |
| Tier look and sound | Buck Rogers upgrade ladder | revolver → coil gun → laser → maser → energy pistols; steel knife → vibro → mono-edge → hot edge → plasma sheath → ion arcs → fusion core → gravity blade; one synthesised sound per tier | `CutoutRig._weapon`, `tools/audio/make_weapons.py` |

Checked tonight by recording and looking at frames (videos in `docs/`). Not checked: how any of it feels
on the owner's PC or a phone, the sound levels by ear, and the frame rate with the tilt-shift on phones.


## 5. Outside references to try later

### 5.1 nightglass-kestrel (owner's pointer, 19 Dec 2026), not tried yet

- **Link:** https://github.com/kevintngo/nightglass-kestrel
- **Licence:** MIT, © 2026 Kevin Ngo. Keep its LICENSE, and the Three.js notice in `docs/Three-LICENSE.txt` in that repo, with anything we take. Add a line to `docs/credits.md`.
- **What it is:** five 4-second 3D weapon attacks for Three.js (JavaScript), each with procedural effects (trails, fire, ice, lightning) and stereo sound.
  - Greatsword "Falling Star"
  - Spear "Needle Rain"
  - Twin daggers "Crosswind"
  - Warhammer "Anvil Break"
  - Recurve bow "Skyfall"
- **How it's made:** the motion is written in code (`source/motions/*.mjs`), not motion capture. Each attack has timed hit events. Each comes with two rigged characters (a porcelain dummy and the "Ash Warden").
- **How to get the motions out:** needs Node.js 22.12 or newer. Ask the owner before installing anything.
  - `npm ci && npm run export` writes ten animated **GLB** files (`dist/glb/`), each a 4 s take sampled at 120 Hz. Godot 4 opens GLB directly.
  - `npm run audio` writes 48 kHz WAVs.
  - `createClip(kind, {bones})` returns plain THREE.AnimationClip data for a compatible skeleton.
- **How it could serve Starward:**
  1. A model for structure and timing. Each attack is split into wind-up, strike and recovery, with marked hit frames that fire the effects and sound. Compare §3.3 and §4. This is useful for the sword finishers (`FightAnim`, `CutoutRig`), which still overlay a hand-keyed arm track on the mocap.
  2. GLB clips for a 3D finisher or test rig in Godot. Or render them from 8 directions to make sprite sheets in the same 12 × 8 grid as `docs/gemini-crew-sprites.md`, for melee boarders.
  3. Effect and sound patterns to copy: weapon trails, impact flashes, sound hitting on the hit frame.
- **Limits:**
  - Web and Three.js only: none of its code runs in Godot, so only the GLB and WAV files carry over.
  - No 2D or sprite-sheet tools.
  - Its two characters are not our races, so the clips would need retargeting.
  - The attacks are fantasy melee, while our crew mostly fire sidearms.
  - One commit and 5 stars when seen. Expect rough edges.
- **First test, if the owner says yes:**
  1. Export the greatsword GLB.
  2. Import it into Godot.
  3. Retarget it to the boarding rig, or render 8 directions to a sheet.
  4. Record a short clip for the owner. Say what wasn't checked.
