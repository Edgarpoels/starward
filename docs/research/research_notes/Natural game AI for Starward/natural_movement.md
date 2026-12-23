# Natural movement and reactions for characters and ships

**How to read the evidence marks**
- **[code]** = I opened the source file and read the value directly. These are the strongest numbers here.
- **[extract]** = seen only as quoted text in a search result. The page itself (gameaipro.com, red3d.com, gamedeveloper.com, PMC, arXiv, etc.) was blocked by this session's network, so the wording around the quote was not checked. Links on these lines point to the page the search tool named; confirm before quoting them publicly.
- Everything under "Inferences" is my own proposal for Starward, a starting value to tune by playing. It is not a published number.
- The code values come from Valve's Source SDK 2013 (Half-Life 2), FreeSpace 2 Open, Endless Sky and OpenSteer. Take the ideas and numbers, not the code: the licences differ and were not reviewed.
- Units: in the Source SDK 12 units = 1 foot (its own comment equates 1800 units with 150 feet), so 1 unit is about 2.5 cm.

## Steering, avoidance, spacing and avoiding synchronised motion

### Takeaway
Natural walking comes from limited acceleration, looking a few seconds ahead, one clear winner between competing urges, and small per-person differences. For 10-20 agents, path + short-range avoidance + a few hand-made corridor rules is enough; heavy crowd simulation is not needed.

### Cited Findings
**Reynolds steering**
- Core formula: `steering = desired_velocity - velocity` [extract] - [Reynolds, GDC 1999](http://www.red3d.com/cwr/papers/1999/gdc99steer.pdf)
- Arrival = seek, but desired speed falls linearly to zero inside a set radius [extract] - [AIMC 2023, Revisiting Reynolds](https://aimc2023.pubpub.org/pub/t2bsu95w/release/1)
- Unaligned collision avoidance: for each other character, use current velocities to predict when and where the nearest approach happens; act if it is in the future and the gap is small [extract] - [Reynolds, GDC 1999](https://www.red3d.com/cwr/steer/gdc99/)
- Queuing at a doorway is one of Reynolds' listed combined behaviours [extract] - [Reynolds, steering index](https://www.red3d.com/cwr/steer/)
- Reynolds' OpenSteer pedestrian demo uses: max speed 2.0, max force 8.0, body radius 0.5; look-ahead 6 s for obstacles, 3 s for other people, 3 s for path following [code] - [OpenSteer Pedestrian.cpp](https://github.com/meshula/OpenSteer/blob/master/plugins/Pedestrian.cpp)
- The same demo is **prioritised, not blended**: obstacle avoidance wins; only if it is zero is neighbour avoidance (weight 10) used; only if that is zero does it wander and follow the path (weight 0.5). Each avoidance check is randomly skipped 10% of the time ("leakThrough") [code] - [OpenSteer Pedestrian.cpp](https://github.com/meshula/OpenSteer/blob/master/plugins/Pedestrian.cpp)
- Wander is a slow random walk of a sideways push (rate 12 x dt, clamped to -1..+1), not a new random direction each frame [code] - [OpenSteer SteerLibrary.h](https://github.com/meshula/OpenSteer/blob/master/include/OpenSteer/SteerLibrary.h)

**Context steering (Andrew Fray)**
- Plain steering is a poor fit "when the player can pick out and watch individual entities", because collision avoidance and consistent movement then matter a lot [extract] - [Fray, Game AI Pro 2 ch. 18](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter18_Context_Steering_Behavior-Driven_Steering_at_the_Macro_Scale.pdf)
- Behaviours return context maps rather than one force each. The maps are like one-dimensional images: blur them to remove narrow spikes, and blend in last frame's map for hysteresis (less dithering) [extract] - [Fray, Game AI Pro 2 ch. 18](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter18_Context_Steering_Behavior-Driven_Steering_at_the_Macro_Scale.pdf)
- Replacing steering with it in F1 2011 removed 4,000 lines of code, and the AI got better at avoiding collisions and overtaking [extract] - [Fray, Game AI Pro 2 ch. 18](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter18_Context_Steering_Behavior-Driven_Steering_at_the_Macro_Scale.pdf)

**RVO/ORCA in Godot 4.3**
- NavigationAgent2D defaults: radius 10, max_speed 100, neighbor_distance 500, max_neighbors 10, time_horizon_agents 1.0 s, time_horizon_obstacles 0, path_desired_distance 20, target_desired_distance 10, path_max_distance 100, avoidance off [code] - [Godot 4.3 class file](https://github.com/godotengine/godot/blob/4.3-stable/doc/classes/NavigationAgent2D.xml)
- Avoidance has no knowledge of navigation meshes or physics collision. Keep the time horizon as low as possible, since agents slow down to stay safe for that long. Head-on agents with exactly opposite velocities commonly fail because no passing side can be assigned [code: docs source] - [Godot 4.3 docs](https://github.com/godotengine/godot-docs/blob/4.3/tutorials/navigation/navigation_using_navigationagents.rst)
- Higher `avoidance_priority` agents ignore lower ones [code: docs source] - [Godot 4.3 docs](https://github.com/godotengine/godot-docs/blob/4.3/tutorials/navigation/navigation_using_navigationagents.rst)
- Keep calling for the next path point after arrival and the agent jitters on the spot [code: docs source] - [Godot 4.3 docs](https://github.com/godotengine/godot-docs/blob/4.3/tutorials/navigation/navigation_using_navigationagents.rst)
- In RVO2, a longer time horizon makes agents respond sooner but leaves less freedom of velocity; a neighbour limit that is too low makes the result unsafe [code] - [RVO2 RVOSimulator.h](https://github.com/snape/RVO2/blob/main/src/RVOSimulator.h)

**Human walking and space**
- Preferred walking speed about 1.4 m/s; average acceleration in daily pedestrian flow quoted as 0.68 m/s² [extract] - [Walking speed intent study, Cambridge](https://www.cambridge.org/core/services/aop-cambridge-core/content/view/DF1469AAA56596B39F98C251E465F389/S2631717623000154a.pdf/dataefficient_human_walking_speed_intent_identification.pdf)
- Social force crowd model: desired speeds drawn from a bell curve, mean 1.34 m/s, SD 0.26 m/s; relaxation time 0.5 s [extract] - [Yu & Johansson, arXiv 0708.3282](https://arxiv.org/pdf/0708.3282)
- Hall's zones: intimate 0-0.45 m, personal 0.45-1.2 m, social 1.2-3.65 m, public beyond [extract] - [CORE paper on interaction distance](https://core.ac.uk/download/270293463.pdf); note that the 42-country study describes its social band as ending at 2.1 m [extract] - [Sorokowska et al.](https://pmc.ncbi.nlm.nih.gov/articles/PMC6548369)

**Followers and formation (Half-Life 2 companions)**
- "Simple" formation: each follower holds 96-120 units from the leader (about 2.4-3.0 m). It ignores leader movement under 36 units (0.9 m), re-paths at 60 units (1.5 m), walks if within 190 units (4.8 m) and runs beyond it, and may use cover or chase up to 300 units (7.6 m) [code] - [ai_behavior_follow.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_behavior_follow.cpp)
- "Wide" formation: 120-240 units (3-6 m), leader movement tolerance 72 units (1.8 m), cover 600 units (15 m) [code] - [ai_behavior_follow.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_behavior_follow.cpp)

**Turn rates (Half-Life 2 Combine soldier)**
- `MaxYawSpeed` is in degrees per tenth of a second [code] - [ai_motor.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_motor.cpp). Values: turning on the spot 45, firing or default 35, walking 25, running 15, i.e. **450, 350, 250 and 150 degrees per second** [code] - [npc_combine.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_combine.cpp)

**Desynchronising**
- Randomise reaction times, so responses look natural rather than synchronised [extract] - [Ocio Barriales, "You had me at AAAAHHH"](https://www.gamedeveloper.com/design/you-had-me-at-aaaahhh-on-the-importance-of-reactions-in-game-ai)
- Endless Sky randomises each ship's starting point in its aim-wobble cycle so that a fleet does not share one pattern [code] - [Confusion.h](https://github.com/endless-sky/endless-sky/blob/master/source/Confusion.h)

### Inferences
Suggested crew starting values (metres; convert to scene scale):

| Item | Start value | Why |
|---|---|---|
| Walk / alert walk / run | 1.4 / 2.0 / 3.5-4 m/s, each x personal factor 0.9-1.1 | Real walk speed; about half the real spread (SD 0.26/1.34 is 19%) so squads stay together |
| Acceleration | `v += (v_wanted - v) * (1 - exp(-dt/0.25))` in combat, 0.5 s when calm | 0.5 s is the crowd-model value; combat feels sluggish at that rate |
| Slow-down radius | `v²/(2a)`, about 0.4 m walking, 1.2 m running | Eases into place |
| Turn rate | 450 deg/s still, 250 walking, 150 running | Half-Life 2 values; running agents curve instead of pivoting |
| Body radius / wanted gap | 0.3 m / 0.8-1.2 m from allies, 0.45 m hard limit when squeezing past | Hall's personal zone |
| Follow distance | 2.4-3.0 m; do not react until leader has moved 0.9 m; walk under 4.8 m, run beyond | Half-Life 2 |
| Re-path | Only if goal moved > 1.5 m, at 0.3-0.5 s intervals with random offset | Stops twitching and spreads cost |

- **Corridors:** in a passage under about 1.5 m wide, switch from a wedge to single file along the leader's recent path ("breadcrumbs"), 1.2-1.5 m apart. Give each doorway one token; those waiting stand 1 m back and to the side, not in the opening. Break head-on ties with a rule (everyone keeps to their right, or higher priority goes first), which directly addresses Godot's documented head-on failure.
- **RVO settings to try:** neighbour distance 3-4 m, max neighbours 5-6, agent horizon 0.5-0.8 s, plus normal wall collision, because avoidance does not know about walls. The Godot default neighbour distance of 500 is large for a room.
- **Which avoidance?** For crew: path + RVO or simple separation. For ships in open space: 12-16 slot context steering, which costs about 16 slots x 20 ships x a few checks and is trivial. Do not run both on one agent.
- **Commit to a choice:** keep a chosen spot for at least 0.8-1.5 s and switch only if the new one is about 15-20% better.
- **Path smoothing:** cut corners by aiming at a point 0.5-1 m ahead on the path when it is in clear line, not at the next corner.
- **Anti-sync kit, set once per agent from a seed:** speed x0.9-1.1, reaction x0.8-1.3, think-timer offset, idle-animation phase, preferred side, a sideways lane offset of +/-0.2 m.
- Skipping an avoidance check now and then, as OpenSteer does, is a cheap way to look human, but use it only for people, never for walls.

### Gaps
- Fray's recommended slot count and Reynolds' exact arrival formula could not be read. The slot count above is mine.
- No source found with formation spacing for narrow corridors; the single-file rule is a proposal.
- Hall's zones describe calm social settings, not combat.

## Perception: sight, hearing, memory, searching

### Takeaway
Good stealth and shooter AI uses shaped vision (wide near, narrow far), a detection meter instead of instant spotting, and a remembered last-seen position that can be wrong. Being visibly fooled is a feature.

### Cited Findings
**Sight**
- The Last of Us: the inherited Uncharted cone spotted players too quickly at range and missed them up close. The replacement is keyhole-shaped: wide peripheral vision near, much narrower far [extract] - [Game Developer, Endure and Survive](https://www.gamedeveloper.com/design/endure-and-survive-the-ai-of-the-last-of-us)
- View angle is inversely related to distance from the player [extract] - [Panwar, arXiv 2207.00682](https://ar5iv.labs.arxiv.org/html/2207.00682)
- A Hunter typically needs the player in view for **about 1-2 seconds**, shorter in combat. The timer rises only when a ray from the NPC reaches the player's body unobstructed [extract, secondary] - [Game Developer, Endure and Survive](https://www.gamedeveloper.com/design/endure-and-survive-the-ai-of-the-last-of-us)
- Splinter Cell Blacklist: vision volumes are "coffin" shaped; several volumes are used, with thresholds and rates that differ for near and far sight; when the meter fills the player is caught [extract] - [Game Developer, Blacklist stealth](https://www.gamedeveloper.com/design/bringing-balance-to-stealth-ai-in-splinter-cell-blacklist)
- Blacklist models four senses: visual, auditory, environmental (changed objects) and social/contextual. Its stated goals are fairness, consistency, feedback and intelligence [extract] - [Walsh, Game AI Pro 2 ch. 28](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter28_Modeling_Perception_and_Awareness_in_Tom_Clancy's_Splinter_Cell_Blacklist.pdf)
- Half-Life 2: default sight distance 2048 units (about 52 m) [code] - [ai_senses.h](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_senses.h). Combine soldiers use a view dot product of -0.2 [code] - [npc_combine.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_combine.cpp), a full view of about 203 degrees; companions use 0.02, about 178 degrees [code] - [npc_playercompanion.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_playercompanion.cpp) (degree figures calculated)

**Cost control**
- Half-Life 2 does not look every frame: 0.15 s for high-priority targets (the player), 0.25 s for other NPCs, 0.35 s in efficient mode, 0.45 s for miscellaneous objects [code] - [ai_senses.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_senses.cpp)

**Hearing**
- Half-Life 2 treats "volume" as a radius, multiplied by each NPC's hearing sensitivity [code] - [ai_senses.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_senses.cpp). Gunshots 1500 units (about 38 m); the empty-magazine click 500 (about 13 m) [code] - [soundent.h](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/soundent.h)
- Thief used sound as the main way AIs told the player where they were and what they were thinking [extract] - [Leonard, Thief postmortem](https://www.gamedeveloper.com/design/postmortem-i-thief-the-dark-project-i-)

**Awareness and memory**
- Thief: awareness is a set of discrete states showing how certain the AI is about presence, location and identity, aimed at the range between "oblivious" and "omniscient". When the target vanishes, the AI keeps some "free knowledge", scaled by its state [extract] - [Leonard, Thief sensory system](https://www.gamedeveloper.com/programming/building-an-ai-sensory-system-examining-the-design-of-i-thief-the-dark-project-i-)
- Half-Life 2 free knowledge lasts 1.75 s by default [code] - [ai_memory.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_memory.cpp); Metrocops use 6 s [code] - [npc_metropolice.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_metropolice.cpp)
- Halo 2 stores last seen position and orientation for each object [extract] - [Isla, GDC 2005](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai). If the player slips away, the AI assumes they are still there, which makes the player feel clever [extract] - [Bungie on eight years of Halo AI](https://www.gamedeveloper.com/game-platforms/in-depth-bungie-on-eight-years-of-i-halo-i-ai)
- Halo 2 suppressing fire: the AI stands and shoots at the last place it saw the target [extract] - [Microsoft, Halo 2 AI behaviour list](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)
- The Last of Us search: tiles an enemy has viewed are marked searched, and enemies head for unsearched ones [extract] - [Perell](http://www.nicholasperell.com/blog/looking-into-how-the-last-of-us-ai-detected-players-and-handled-losing-track-of-them)

### Inferences
**Suggested meter (0 to 1).** `rate = base x distance x angle x light/cover x alertness`
- Near zone: 0-3 m, 200 degrees, fills in 0.25 s. Middle: 3-8 m, 110 degrees, 0.8 s. Far: 8 m to room end, 50 degrees, 1.5-2 s. Already alert: twice as fast. Drains over 3-5 s after a 1 s hold.
- At 0.35: stop, turn the head, "?" . At 0.7: walk over and look. At 1.0: "!", then reaction delay, then act.

**Suggested hearing radii inside a ship** (much shorter than Half-Life 2, because rooms are small): walk 3 m, run 6 m, door 6 m, melee 8 m, gunshot 20 m or this room plus two door steps. Take away about 40% per closed door. Count distance along corridors, not through walls. Store a guess with an error of 10-20% of distance, not the true spot.

**Suggested search sequence** (15-25 s in total): keep "free knowledge" 1-2 s; aim or fire at the last-seen point 1.5-3 s; one agent advances while another watches the door; check 2-3 likely places (nearest exit along last movement direction, then unsearched rooms); pause 1-2 s at each with left-right looks of +/-45-60 degrees; give up with a line and stay twice as alert for 30-60 s.

**Tell allies with a delay:** 0.3-0.8 s for a shout in the same room, 1-2 s by comms elsewhere, and pass the position as reported, not live.

**Cost:** 20 agents checking at 0.2 s with one or two rays is 100-200 rays a second, offset by timers. Check distance, then angle, then ray.

### Gaps
- No published degree or metre values found for Thief, Blacklist or The Last of Us. The Game AI Pro chapters probably hold some but could not be opened.
- A community post claims Blacklist guards ray-test eight body points; not verified.

## Human reaction time, aim delay and fair shooting

### Takeaway
Nobody reacts below about 0.2 s; telling friend from foe takes about 0.4 s; a surprise takes 1 s or more. Delays, a warning miss and aim that settles over 1-3 s make enemies both fairer and more believable.

### Cited Findings
**Human data**
- Simple reaction (one signal, one response): mean about **238 ms**, of which about 131 ms is detecting the signal [extract] - [Woods et al. 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4374455), [follow-up, PMC4637414](https://pmc.ncbi.nlm.nih.gov/articles/PMC4637414)
- Choice reaction grows with the logarithm of the number of options (Hick's law). One secondary page gives about 155 ms per doubling [extract, weak source for the slope] - [Wikipedia, Hick's law](https://en.wikipedia.org/wiki/Hick%27s_law)
- Drivers: 0.70-0.75 s when expecting the event, 1.25 s for a common but unexpected one, 1.5 s for a surprise [extract] - [Green 2000](https://www.informahealthcare.com/doi/abs/10.1207/STHF0203_1). Contested: urgency can bring surprise responses down to about 1 s [extract] - [Summala 2000](https://www.informahealthcare.com/doi/abs/10.1207/STHF0203_2)
- Startle is far faster than decision: head 60-120 ms, neck 75-121 ms [extract, secondary] - [Wikipedia, Startle response](https://en.wikipedia.org/wiki/Startle_response)

**Values for game AI**
- Rabin: simple reaction about **0.2 s**; go/no-go (is it a teammate or an enemy at the door?) about **0.4 s**. Use these as minimum delays on every decision, with distracted characters slower [extract; the primary chapter is Game AI Pro 2, "Agent Reaction Time"] - [Rabin, Game AI Pro 3 ch. 1](https://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter01_The_Illusion_of_Intelligence.pdf)
- Half-Life 2 delays: **0.3 s when idle, 0.1 s when alert** before a newly seen enemy counts [code] - [ai_basenpc.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_basenpc.cpp)

**Fair shooting**
- "First shots from an enemy against you in BioShock always missed" (Ken Levine), to warn the player [extract, reported] - [Centennial College article](https://www.centennialcollege.ca/school-of-engineering-technology-and-applied-science-blog/2020/may/11/seven-tricks-behind-your-favourite-video-games-that-you-never-noticed/)
- Spec Ops: The Line enemies are reported to start at 0% accuracy and climb during the fight; Luftrausers planes are reported to miss their first shot [extract, aggregator] - [TV Tropes](https://tvtropes.org/pmwiki/pmwiki.php/AntiFrustrationFeatures/FirstPersonShooter)
- Dynamic accuracy control: a token shared between attackers stops several hits landing on the same frame. The delay between hits adapts to the player, e.g. it lengthens when the player runs at the AI while looking at it [extract] - [Ocio Barriales, Game AI Pro 3 ch. 33](https://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter33_Using_Your_Combat_AI_Accuracy_to_Balance_Difficulty.pdf)
- Half-Life 2 Metrocop pistol rhythm: near (up to 15 ft / 4.6 m) bursts of 4-8 shots, rest 0.6-1.2 s; far (150 ft / 46 m) bursts of 2-5, rest 1.2-2.0 s; 0.2-0.5 s between shots; values in between are interpolated [code] - [npc_metropolice.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_metropolice.cpp)

### Inferences
| Situation | Delay before acting (random per event) |
|---|---|
| Flinch, duck | 0.08-0.15 s |
| Expecting trouble, known enemy reappears | 0.20-0.35 s |
| Alert, must identify | 0.40-0.60 s |
| Calm, sees an enemy in the open | 0.6-1.0 s |
| Truly surprised (behind, from a vent) | 1.0-1.5 s |
| Pick among several options | add about 0.15 s per doubling |

- Draw delays from a bell-like spread (average of two random numbers), not one fixed value. Skilled crew x0.8, tired or wounded x1.3.
- Player-facing order: notice -> bark or "!" -> weapon comes up 0.25-0.4 s -> first shot is a visible near miss (0.3-0.8 m off, towards the player's front) -> error shrinks to normal over 1.5-3 s. Reset part of the error (about 50%) when the target breaks sight or dodges.
- Apply the same delay rules to allies. An instant, perfect ally looks more robotic than an enemy one.
- Tier idea: change delays and hit tokens between Support, Core and Stretch, not health. For example 2 attackers and 1.2 s minimum between hits on Support, up to 3 attackers and 0.5 s on Stretch.
- Delay *decisions*, never movement easing or animation, or the game will feel laggy.

### Gaps
- Exact formulas from the accuracy chapter, and a published token count for a modern shooter, were not found.
- Research delays come from button presses and driving, not fighting.

## Reactions and animation: flinch, look, hesitate, cover, idle

### Takeaway
A reaction shown at once (eyes, head, flinch) with the decision following later is what reads as "alive". Heads lead, feet follow, big reactions need a cooldown, and personality should be easy to read.

### Cited Findings
**Order of turning**
- Healthy adults turn eyes first, then head, trunk and pelvis, then the feet, at all turn speeds tested [extract] - [Standing-turn study, LJMU](https://researchonline.ljmu.ac.uk/id/eprint/17597/3/The%20Effects%20of%20Constraining%20Head%20Rotation%20on%20Eye%20and%20Whole-Body%20Coordination%20During%20Standing%20Turns%20at%20Different%20Speeds..pdf)
- Measured starts for a 90 degree turn in a study of Parkinson's disease: eyes 0.5 s, head 0.6 s, trunk 0.7 s, foot 1.1 s [extract; not healthy-adult norms, so use the order more than the values] - [Washington University study](https://digitalcommons.wustl.edu/cgi/viewcontent.cgi?article=1040&context=pt_facpubs)

**Flinch**
- Half-Life 2 has two levels. Light damage plays an overlaid gesture; heavy damage interrupts the plan with a full flinch chosen by body part. After a full flinch, another is blocked for a random 3-5 s, explicitly so that players cannot stun-lock enemies; small ones have a gap of 0.5-1.0 s plus the animation length [code] - [ai_basenpc.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_basenpc.cpp), [ai_basenpc_schedule.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_basenpc_schedule.cpp)

**Looking about**
- Half-Life 2 companions hold a glance for 1 s or more when fully ready, rising to about 3 s when relaxed, plus random extra; each has a readiness sensitivity of 0.7-1.3 [code] - [npc_playercompanion.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_playercompanion.cpp)
- The generic NPC eye target is refreshed every 0.5 s, with random directions made from two added random numbers, which favours the middle [code] - [ai_basenpc.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_basenpc.cpp)

**Cover and reloading**
- Combine soldiers going to "hide and reload" may still move and shoot for only the first 0.4-0.6 s, then just run [code] - [npc_combine.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_combine.cpp)
- Only two squad members hold attack slots at once; a soldier with a slot in this situation chooses to get a line of fire 60% of the time and to press the attack otherwise; those without a slot take cover [code] - [npc_combine.cpp](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_combine.cpp)

**Legible personality**
- Halo: Grunts are cowards, and everything follows from that: they hide when targeted and panic when an Elite dies. Elites are aggressive [extract] - [Butcher & Griesemer, GDC 2002](https://halo.bungie.org/misc/gdc.2002.haloai/talk.html?page=2)
- "You could have the smartest AI in the world but it wouldn't matter if the player doesn't understand what the AI is doing" [extract, secondary write-up] - [Illusion of Intelligence summary](https://henryfinalproject.blogspot.com/2019/04/the-illusion-of-intelligence-talk-by.html)
- Halo 2 keeps "leader dead retreat" (Grunts only) apart from "peer dead retreat" (happens by chance when friends die), and full panic apart from controlled cover-seeking [extract] - [Microsoft, Halo 2 AI behaviour list](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)
- Reactions should fit the context, and if the player expects a response, build one. Barks suggest intelligence but must not be overused [extract] - [Ocio Barriales](https://www.gamedeveloper.com/design/you-had-me-at-aaaahhh-on-the-importance-of-reactions-in-game-ai)

**Animation principles**
- Anticipation on enemy attacks (telegraphing) should be longer, because it tells the player to block or dodge [extract] - [Game Anim, 12 principles in games](https://www.gameanim.com/2019/05/15/the-12-principles-of-animation-in-video-games/)
- Player actions should stay short. One practitioner guide suggests 2-5 frames for snappy games and 8-10 for heavy attacks [extract, rule of thumb] - [Generalist Programmer guide](https://generalistprogrammer.com/tutorials/2d-animation-game-development-complete-artist-guide-2025); wind-up on a player move feels like input lag [extract] - [GameJuice](https://gamejuice.co.uk/articles/disney-12-animation-principles-games)

### Inferences
**Layered response to a loud noise or fallen ally**
1. 0.1 s: small flinch (shoulders, weapon dips).
2. 0.2-0.3 s: head turns, up to 70 degrees, at about 400 deg/s.
3. 0.4-0.5 s: torso and weapon follow.
4. 0.6-0.9 s: feet turn, but only if the angle is over about 45 degrees.
5. 0.8-1.5 s: decide (go and look, take cover, help, call out).

Only the nearest one or two react strongly; others glance after an extra 0.15 s per metre or so of distance.

| Behaviour | Start value |
|---|---|
| Small flinch | 0.15-0.25 s, overlaid, does not stop movement; at most one every 0.5-1 s |
| Heavy stagger | 0.4-0.7 s with 0.2-0.4 m knock-back; then 3-5 s immunity |
| Ally falls | look 0.4-0.8 s, then by personality: brave push, careful help, timid back off 2-3 m |
| Idle glance | every 2.5-6 s, hold 0.8-2 s; 60% things of interest (doors, player, speaker), 40% ahead |
| Peek from cover | lean 0.3 s, out 1-2 s, back 0.8-2.5 s; change spot after 2-3 peeks from the same place or when flanked |
| Reload | say so, back away at 50-60% speed towards cover, facing the threat; if cover is within 2-3 m, turn and run |
| Hesitation | 0.2-0.5 s pause when two plans score within 10%, 1 s when a leader falls; at most once every 10 s |
| Enemy melee | wind-up 0.4-0.6 s, hit 0.1 s, recover 0.4-0.7 s |
| Enemy gun | weapon rises or sight line shows 0.25-0.4 s before the first shot |

- **Cheap follow-through without new art:** lean the model 5-8 degrees into acceleration; overshoot turns by 3-5% on a spring; let the weapon trail the aim by 0.05-0.1 s; dip on stopping. All are maths on existing nodes.
- **Personality as four numbers** (boldness, discipline, curiosity, care for others, each 0-1) that shift the thresholds above gives each crew member recognisable choices at almost no cost.
- Test for legibility: play with sound off and see whether someone can say what each character is about to do.

### Gaps
- No measured data was found for flinch length, peek timing or hesitation in shipped games beyond Half-Life 2; those rows are design proposals.
- Healthy-adult onset times for each body segment were only partly visible (eyes about 0.47 s, head about 0.50 s after a cue) and not verified.

## Ships, pilots and wild creatures

### Takeaway
Believable pilots cycle between attacking, breaking off and re-positioning on timers of about 1-5 s, and miss through slowly drifting aim error rather than random scatter. FreeSpace 2 and Endless Sky are open, working examples with usable numbers.

### Cited Findings
**Pursuit**
- Lag pursuit reduces closing speed and lead pursuit tends to increase it [extract; the search tool did not make clear which paper the text came from] - [TempFuser, arXiv 2308.03257](https://arxiv.org/html/2308.03257v4) or [CORE 188364957](https://core.ac.uk/download/188364957.pdf)
- A NASA guidance law mixes lag, line-of-sight and lead pursuit according to the two aircraft's relative state [extract; one of these two reports, not established which] - [NASA 19890018022](https://ntrs.nasa.gov/api/citations/19890018022/downloads/19890018022.pdf), [NASA 19770022961](https://ntrs.nasa.gov/api/citations/19770022961/downloads/19770022961.pdf)
- Endless Sky, top-down with inertia: turning-circle diameter = (360 / turn rate) x speed / pi. The ship thrusts only if it faces within 90 degrees of the target **and** is further away than that diameter (minimum 200 units or shortest weapon range), or if it is drifting away while facing within about 25 degrees. Afterburner only beyond 600 units [code] - [Endless Sky AI.cpp](https://github.com/endless-sky/endless-sky/blob/master/source/AI.cpp)

**Attack and break-off cycle (FreeSpace 2)** - all [code], from [aicode.cpp](https://github.com/scp-fs2open/fs2open.github.com/blob/master/code/ai/aicode.cpp). "Dot" is 1 when facing directly at something, 0 at right angles.
- Attack to get-away: no hit for 6 s, within 500 units, facing poorly (dot under 0.2), by a chance that rises with skill.
- Attack to squiggle or get-away: enemy within 150 units and has the better angle by 0.5 or more, adjusted by courage.
- Attack to a continuous turn or evade (even chance): over 2 s in attack and the enemy has the better angle.
- Squiggle ends after 5 s or beyond 300 units. Brake (force an overshoot) ends after at most 4 s. Continuous turn is checked after 3 s. Get-behind ends after 2 s or once behind (dot under -0.7). Evade returns to attack after 1 s if the angles have improved, or beyond about 150 units.
- Get-away lasts at least 2 s, ending after 5 s or beyond a random 200-500 units.
- After a long close attack the next move is a five-way random pick between turning, staying, evading and getting away.
- Evading beyond 250 units: circle towards the nearer point off the enemy's wing. If the enemy faces you and you face them: turn hard aside. If not evading this frame, **keep the previous goal**; the code notes that stopping between turns loses rotational momentum and makes a very slow turn.
- At top difficulty, speed while evading is varied to be harder to hit. Afterburner bursts last 1-1.25 s, and only with more than about 30% fuel left (threshold varies per ship).

**Imperfect aim**
- FreeSpace 2: for the first 2 s with an enemy in range (plus a skill-based bonus for enemies attacking the player's side) the lead prediction is incomplete, scaled by time in range. After that, error = (1 - accuracy) x 4 units, up to several times larger until about 4 s in range, in a random direction that changes **once a second** [code] - [aicode.cpp](https://github.com/scp-fs2open/fs2open.github.com/blob/master/code/ai/aicode.cpp)
- FreeSpace 2 also updates the enemy position a pilot aims at only after a random delay, coasting on the old velocity in between, so sudden changes of direction really do shake off aim. Missile timing is varied by +/-20% [code] - [aicode.cpp](https://github.com/scp-fs2open/fs2open.github.com/blob/master/code/ai/aicode.cpp)
- Endless Sky: aim error swings as a cosine wave: default size 10 (degrees, as used), period 240 steps (4 s at 60 per second). Focusing on a target shrinks it to a tenth over 600 steps (10 s); lost focus returns in 120 steps (2 s) [code] - [Confusion.h](https://github.com/endless-sky/endless-sky/blob/master/source/Confusion.h), [Confusion.cpp](https://github.com/endless-sky/endless-sky/blob/master/source/Confusion.cpp)

**Attack limits and pacing**
- FreeSpace 2 limits how many ships may attack one target and delays choosing a new enemy by 0.5-1.0 s for each level below the top skill [code] - [aicode.cpp](https://github.com/scp-fs2open/fs2open.github.com/blob/master/code/ai/aicode.cpp)
- Very basic pursuit AI ends in "space jousting", head-on passes over and over; one developer replaced it with steering behaviours, classic manoeuvres and layered state machines [extract] - [Squadron: Mercenaries devlog](https://ibgoge.itch.io/wing-mercenaries/devlog/718838/recapturing-the-golden-era-of-dogfighting-behind-the-scenes-of-squadron-mercenaries-space-combat-ai)
- Switching from Attack to Evade on getting close looks like an attack run followed by veering off [extract] - [Simple Spaceship AI tutorial](https://markdion.github.io/tutorial-simple-spaceship-ai/)
- Rebel Galaxy Outlaw gives individual pilots several different values that dictate their combat behaviour [extract] - [Game Developer](https://www.gamedeveloper.com/design/designing-the-satisfying-space-combat-of-i-rebel-galaxy-outlaw-i-)

**Creatures**
- Starlings respond to a set number of nearest neighbours (topological), not to all within a distance [extract] - [Ballerini et al., PNAS](https://www.pnas.org/doi/10.1073/pnas.0711437105); models commonly use 7 [extract] - [Papadopoulou et al. preprint](https://www.biorxiv.org/content/10.1101/2024.10.27.620514v4.full.pdf)
- Escape can spread by copying: a few individuals near the predator zig-zag and neighbours copy, producing waves; another model triggers escape by a probability that depends on "stress" [extract] - [Papadopoulou et al. preprint](https://www.biorxiv.org/content/10.1101/2024.10.27.620514v2.full)
- Flight initiation distance is the range at which an animal flees an approaching threat; gregarious birds flee earlier in larger flocks [extract] - [PMC6540657](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6540657/)
- OpenSteer flock values: separation radius 5, weight 12; alignment radius 7.5, weight 8; cohesion radius 9, weight 8 [code] - [OpenSteer Boids.cpp](https://github.com/meshula/OpenSteer/blob/master/plugins/Boids.cpp)

### Inferences
**Suggested ship state machine** (each timer x 0.8-1.25 at random)

| State | Leave when |
|---|---|
| Approach (lead pursuit) | in gun range, or closer than 1.2 turning circles |
| Attack run | 2-5 s passed, or too close, or no hit for 5-6 s |
| Break off (turn 60-120 degrees to the side with more room, burst 1 s) | 1.5-3 s, or beyond a random 1.5-3 turning circles |
| Get behind (lag pursuit: aim at a point 1-2 ship lengths behind the target) | behind it, or 2-3 s |
| Evade / jink | 2-5 s, or no longer threatened |
| Limp away | shields back, rescued, or escaped |

- **Aim** at the correct lead point plus a drifting offset (smooth noise, period 1-4 s). Start at 8-10 degrees and settle to 1.5-3 over 3-6 s of clear tracking; double it when the target jinks hard. This makes the player's dodging matter.
- **Jink:** change side every 0.5-1.2 s with uneven gaps, 25-45 degrees off course, one short pause in four. Regular zig-zags are easy to read and look mechanical.
- **Avoid jousting:** never aim to pass through the target; offset the pass by 1.5-2 ship radii on a chosen side and hold that side until past.
- **Turn limits:** ramp turn rate over 0.15-0.3 s instead of starting at full rate, and bank or tilt the sprite in proportion.
- **Pilot personalities** from the same machine: Hothead (breaks late, short evade), Careful (breaks early, prefers get-behind), Rookie (slow reaction, wide aim error, sometimes over-turns), Ace (varied speed, brakes to force an overshoot). Wingmen: 1-2 attack, the rest circle at 2-3 turning circles or cover an ally.
- **Creatures:** each looks at only its nearest 5-7. Notice at about 1.5 x flee distance (freeze and face the threat 0.3-1 s), then bolt at 1.5-2 x cruise speed, mostly away but 20-40 degrees to one side, turning unevenly every 0.4-0.9 s. Alarm passes on with 0.1-0.25 s delay per neighbour so a wave is visible. Calm down after 4-8 s. Curious species approach slowly in stops and starts.
- **Cost:** all of this is a few vector operations per agent. Decide at 5-10 times a second with offsets, and move and ease every frame.

### Gaps
- FreeSpace units are not metres and its ships are fast 3D fighters. Copy the ratios to turning circle and ship size, plus the timers, not the raw distances.
- FreeSpace's per-difficulty accuracy and delay tables were not retrieved.
- No source checked on unpredictable ("protean") prey escape, and no creature flee distances in metres.
- Nothing here has been tried in Starward. Frame cost on a phone browser needs measuring in the game itself.
