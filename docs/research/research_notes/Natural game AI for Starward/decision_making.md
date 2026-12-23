# Decision-making and squad behaviour for enemies and allies

**How these notes were made (read first).** The session's network blocked direct access to gameaipro.com, gamedeveloper.com, learn.microsoft.com, bungie.net, the MIT site and jmeiners.com. Only GitHub pages could be opened. For everything else the text came through a search tool that extracts passages from the linked page. So the facts below come from page passages, not from a full read, and wording should be checked before being printed as an exact quotation.

Tags: **[DEV]** = written or said by someone who built the game or tool. **[2nd]** = journalist, analyst or another author. **[FAN]** = player wiki or forum. **[STUDY]** = player study.

## Q1. Which decision architecture, and how to stop dithering?

### Takeaway
For 2-10 a side, the evidence best supports a small utility scorer (choose *what* to do) on top of a very small state machine (do it), with a few hard-wired reactions that interrupt. Dithering is handled with a bonus for the current action (25% in Curvature, about 20% in another guide), thinking on a timer, and minimum commitment.

### Cited Findings

**Utility AI / Infinite Axis**
- Each possible action gets a score; the agent picks from the top. A *consideration* maps one input through a *response curve* to a score, and a behaviour's score is the **product** of its considerations, so any single zero vetoes it **[DEV, tool wiki last edited by Mike Lewis]** — [Curvature: Utility Theory Crash Course](https://github.com/apoch/curvature/wiki/Utility-Theory-Crash-Course)
- Anti-dither number: the last chosen behaviour gets a **flat 25% score bonus** on the next think, which stops near-equal options (such as two equidistant targets) flipping back and forth **[DEV]** — [Curvature: Utility Theory Crash Course](https://github.com/apoch/curvature/wiki/Utility-Theory-Crash-Course)
- A separate guide suggests multiplying the running action by **about 1.2** **[2nd]** — [Bugnet](https://bugnet.io/blog/how-to-fix-utility-ai-oscillating-between-actions)
- Other listed fixes: re-score on a cadence rather than each frame, a stickiness bonus, and a rule that a challenger must beat the incumbent by a threshold **[2nd]** — [Anatomy of Game Code, ch. 12](https://www.socratopia.app/library/game-code-anatomy-en/chapter-12)
- Variety: pick by weighted random among, say, the **top 5** options **[DEV]** — [Curvature: Utility Theory Crash Course](https://github.com/apoch/curvature/wiki/Utility-Theory-Crash-Course)
- Response curves: inputs and outputs are both normalised to 0-1, and every curve uses the same four parameters (**slope, exponent, x-shift, y-shift**) taken from Dave Mark's Infinite Axis system. Types include logistic, logit, normal and sine; constants were tuned by eye in Desmos **[DEV]** — [Curvature: Response Curve Design](https://github.com/apoch/curvature/wiki/Response-Curve-Design)
- Multiplying many considerations unfairly drags scores down: five at 0.9 gives 0.59; a compensation step lifts it to about 0.78 **[2nd]** — [gamedev-reference PR 62](https://github.com/stuart6854/gamedev-reference/pull/62). (Arithmetic checked: with modifier 1 - 1/n and score + (1 - score) x modifier x score, the result is 0.783.)
- Some considerations are required switches, not tuning: "don't interrupt a running action", "don't move when immobilised". The chapter uses real decisions from Guild Wars 2: Heart of Thorns and recommends a visual tool for experimenting **[DEV, Mike Lewis]** — [Game AI Pro 3 ch. 13](https://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter13_Choosing_Effective_Utility-Based_Considerations.pdf); [abstract](https://www.taylorfrancis.com/chapters/edit/10.4324/9781315151700-13/choosing-effective-utility-based-considerations-mike-lewis)
- Mark and Lewis presented the Infinite Axis Utility System at GDC 2015 — [Wikipedia: Utility system](https://en.wikipedia.org/wiki/Utility_system)
- Weakness: utility AI can be too subtle for players to notice **[DEV]** — [Curvature: Utility Theory Crash Course](https://github.com/apoch/curvature/wiki/Utility-Theory-Crash-Course)

**Behaviour trees (Halo 2)**
- Halo 2 had on the order of **50 behaviours** in a tree/graph, running at 30 Hz or more. Priority is simply list order. An observer should be able to guess the AI's state from what it does **[DEV, Damian Isla]** — [GDC 2005: Handling Complexity in the Halo 2 AI](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai)
- **Stimulus behaviours:** an event handler adds a temporary option at a chosen place in the tree, considered for only **1-2 seconds**. Example: a leader's death adds "flee because leader died" **[DEV]** — [same paper](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai)
- Each actor keeps its own belief about every target (last seen position, last seen facing), separate from the truth. This lets it be tricked, confused or surprised **[DEV]** — [same paper](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai)
- Isla's reasons for the structure: customisable, explicit, hackable and variable, as reported by Anthony Francis **[2nd]** — [Game AI Pro 3 ch. 9](http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter09_Overcoming_Pitfalls_in_Behavior_Tree_Design.pdf)

**GOAP (F.E.A.R.)**
- The state machine has only **three states: Goto, Animate, UseSmartObject**. A* plans actions as well as paths. Goals and actions are added without wiring transitions by hand, and action costs steer preference **[DEV, Jeff Orkin]** — [Three States and a Plan (copy)](https://www.gamedevs.org/uploads/three-states-plan-ai-of-fear.pdf)
- Planning was used for individuals only; squad behaviour was more ad hoc **[DEV]** — [Three States and a Plan (.doc)](https://www.macs.hw.ac.uk/~ruth/ICAPSWorkshop/gdc2006_orkin_jeff_fear/gdc2006_orkin_jeff_fear.doc)

**HTN (Killzone)**
- Killzone 3 bots used three layers: strategy (a commander), squad and individual. One HTN planner served all of them, with special solvers for picking positions, squad paths and low-level skills **[DEV]** — [Game AI Pro ch. 29](http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter29_Hierarchical_AI_for_Multiplayer_Bots_in_Killzone_3.pdf)

### Inferences
| Approach | Good for | Verdict for Starward |
|---|---|---|
| Utility | Weighing many soft factors, personality through weights, picking targets | **Use for choosing the action and target** |
| Behaviour tree | Clear priorities and interrupts, larger designer teams | Take two ideas: ordered interrupts and 1-2 s stimulus options |
| GOAP | Multi-step sequences from many actions | Too much machinery for about 8 actions |
| HTN | Commander, squad and soldier plans in objective modes | Take only the layer split (squad, then individual) |

- Suggested loop: *events* interrupt at once (hit, leader down, grenade); otherwise the *brain* thinks every 0.3-0.5 s, staggered so few units think on the same frame; *movement* runs each frame. The cadence is a design estimate, not a published figure.
- Suggested stickiness: current action x1.25, plus a minimum commitment of 0.8-1.5 s that only an interrupt can break. The seconds are design estimates. Apply the same bonus to the current *target*.
- Personality: hold 3-5 traits (bravery, aggression, care for others, discipline, patience) and use them as multipliers or curve shifts, e.g. `take_cover = curve(1 - health) x under_fire x lerp(1.3, 0.7, bravery)`. This is how the unit appears to have its own mind without separate code per character.
- For a small roster, choose randomly among only the top 2-3 options, and only if they score within about 10-15% of the best; top 5 of 8 actions would look foolish.

### Gaps
- No published CPU timings were found for these approaches; nothing on GDScript in a phone browser. Test on a real phone.
- Lewis's own numbers for commitment, cooldown and curves in the Guild Wars 2 chapter could not be read, nor could Graham's utility chapter ([Game AI Pro ch. 9](http://www.gameaipro.com/)).
- The 25% figure is confirmed for Curvature, not as a general rule from Dave Mark.
- Killzone's replanning interval and plan-continuation rules were not found. The often repeated F.E.A.R. totals of goals and actions could not be confirmed; do not cite them.

## Q2. How should squads coordinate without unfair pile-ons?

### Takeaway
Use a central referee that hands out limited permission to attack, weighted by enemy size and attack strength; everyone else repositions, suppresses or talks. F.E.A.R. shows that a thin squad layer plus sensible individual cover choices plus speech reads as clever teamwork.

### Cited Findings

**Slots and budgets (Kingdoms of Amalur: Reckoning) [DEV, Michael Dawe]**
- Two budgets per defender. *Grid capacity* limits how many creatures may engage; *attack capacity* limits the number and type of attacks running at once. Each creature has a grid weight and each attack an attack weight — [Game AI Pro ch. 28](https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter28_Beyond_the_Kung-Fu_Circle_A_Flexible_System_for_Managing_NPC_Attacks.pdf)
- Worked example: player capacity **12**; soldier weight **4** leaves 8; troll weight **8** leaves 0 — [same chapter](https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter28_Beyond_the_Kung-Fu_Circle_A_Flexible_System_for_Managing_NPC_Attacks.pdf)
- Positions: **8 slots** around the player on a world-aligned grid, with an inner "attack" circle and an outer "approach" circle. Only units launching an attack may enter the inner circle; units without a slot wait outside the outer one — [same chapter](https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter28_Beyond_the_Kung-Fu_Circle_A_Flexible_System_for_Managing_NPC_Attacks.pdf)
- A "stage manager" grants requests. Changing the capacities scales difficulty at once — [same chapter](https://www.gameaipro.com/GameAIPro/GameAIPro_Chapter28_Beyond_the_Kung-Fu_Circle_A_Flexible_System_for_Managing_NPC_Attacks.pdf)
- Wording conflict: the chapter's text says the total must be *less than* capacity, but its own example fills it exactly; a later paper states **less than or equal** — [Applied Sciences 12(22):11860](https://www.mdpi.com/2076-3417/12/22/11860). Use less than or equal.

**Tokens (DOOM 2016)**
- Separate pools per attack type (melee, ranged, charged and others). A demon asks for a token, attacks and returns it. Each difficulty sets different counts. Demons may take a token from another when theirs is the better use of it **[2nd, Tommy Thompson]** — [Cyber Demons: The AI of DOOM (2016)](https://www.gamedeveloper.com/design/cyber-demons-the-ai-of-doom-2016-)
- When a token is stolen the first demon must cancel its attack **[2nd, a developer's notes on the GDC talk]** — [Archetype devlog](https://serfofcinder.itch.io/archetype-portal-to-hell/devlog/738495/enemy-ai-tech-talk). First-hand source is Jake Campbell's talk — [GDC Vault](https://gdcvault.com/play/1024186/Bringing-Hell-to-Life-AI)

**Accuracy as the hidden referee**
- An alternative or addition to tokens: control the *time between hits that land*, adjusted by what the player is doing, so total damage stays predictable even with several shooters. The aim is a fairer, less chaotic fight **[DEV, Sergio Ocio Barriales]** — [Game AI Pro 3 ch. 33](https://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter33_Using_Your_Combat_AI_Accuracy_to_Balance_Difficulty.pdf)

**Squad behaviour and speech (F.E.A.R.) [DEV, Jeff Orkin]**
- The team had **no complex squad behaviours at all**. Situations emerged from squad-level and individual choices interacting, creating the illusion of more — [Three States and a Plan](https://www.macs.hw.ac.uk/~ruth/ICAPSWorkshop/gdc2006_orkin_jeff_fear/gdc2006_orkin_jeff_fear.doc)
- A squad behaviour gives orders, monitors progress, succeeds when units reach valid positions, and fails if a unit flees or ends up elsewhere. Squads covered suppression fire, advancing cover and searching — [same paper](https://www.macs.hw.ac.uk/~ruth/ICAPSWorkshop/gdc2006_orkin_jeff_fear/gdc2006_orkin_jeff_fear.doc); [abstract](https://www.semanticscholar.org/paper/Three-States-and-a-Plan:-The-A.I.-of-F.E.A.R.-Orkin/012ef03d0f951092b8645b69aebdbce900ac03e4)
- Flanking was a side effect: units ordered to closer cover found that the only free cover was at the player's side. The squad layer mainly ensured two units did not take the same spot **[2nd, summary of the paper]** — [Nordeus Engineering](https://engineering.nordeus.com/https-www-youtube-com-watch-v-d8nrhltca9y/)
- Turn barks into **dialogue**. Instead of only "I'm hit!", another soldier asks "What's your status?". It confirms the hit to the player and suggests teamwork. "Anyone see him?" "He's behind the tree!" is another pair — [Game AI Pro 2 ch. 2](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter02_Combat_Dialogue_in_FEAR_The_Illusion_of_Communication.pdf)
- Speech can also explain *inaction*: a unit doing nothing says why — [same chapter](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter02_Combat_Dialogue_in_FEAR_The_Illusion_of_Communication.pdf)
- The dialogue system was entirely separate from planning, with lines hooked in by hand — [Three States and a Plan](https://www.macs.hw.ac.uk/~ruth/ICAPSWorkshop/gdc2006_orkin_jeff_fear/gdc2006_orkin_jeff_fear.doc)

**Suppression, search and evidence**
- Halo 2: suppressing fire means standing and shooting at the target's *last known position* for a longish time, to give the illusion of pinning it. Cover-peek leans out, fires and ducks when hit **[DEV documentation]** — [Halo 2 AI Behavior List](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)
- The Last of Us Part II added "vague knowledge" between unaware and fully aware, per co-director Anthony Newman; a body and an arrow's angle tell enemies a direction to search. Enemies call each other by name **[DEV quote via press]** — [PlayStation LifeStyle](https://www.playstationlifestyle.net/2019/09/26/the-last-of-us-part-2-dogs-ai/); [GameSpot](https://www.gamespot.com/articles/the-last-of-us-2s-enemy-ai-is-getting-a-big-upgrad/1100-6470119/)

### Inferences
- Squad blackboard, one small Dictionary per side: `last_seen_pos`, `last_seen_time`, `claimed_spots`, `focus_target`, `wounded`, `leader_alive`, `tokens`, `last_bark_time`. This is enough for 10 units.
- Starting values to tune (design estimates, **not published**): budget 12; light enemy 4, heavy 8, so at most three light attackers at once; ranged tokens 2 Support / 2 Core / 3 Stretch, melee tokens 1 / 1 / 2. Return a token when the attack ends, or when the holder dies, is stunned or is pushed out, and add a timeout of about 3 s so it can never be lost.
- What the others do while waiting, in order of preference: move to an unclaimed spot 60-120 degrees round from an attacker already engaging (a flank); suppress the last known position with shots meant to miss; reload; help a downed friend; taunt. Never just stand still.
- Focus fire: a score *bonus* for the shared target, capped at 2-3 units, instead of an order. A cap prevents instant deletes and looks less robotic.
- Rooms with doors: treat a doorway as one claimable spot, so units do not jam in it.
- Helping the wounded: score = care trait x closeness x (danger is low or a friend is covering). Permit one rescuer per casualty and announce it. This rule is a design proposal with no source behind it.

### Gaps
- No published DOOM token counts were found; figures on vendor blogs are the vendor's own.
- The Ocio chapter's delay formula and multipliers (pp. 395-397) could not be read. It is the most useful chapter to open if access is granted.
- Dawe's distances for the two circles were not visible. No developer source was found on AI rescuing or reviving wounded friends, or on focus-fire limits.

## Q3. What makes allies feel helpful and not annoying?

### Takeaway
Shipped games deliberately *restrain* allies: stay close but out of the way, hold fire until the fight is on, give help rarely, and never break the player's plan. Players forgive an ally that quietly cheats or does little damage far more than one that spoils something.

### Cited Findings

**Ellie, The Last of Us [DEV, Max Dyckhoff] — [Game AI Pro 2 ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)** (each item from [that chapter](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf) unless another link is given)
- Following: candidate places are generated in a ring (torus) around the leader using navmesh rays, and **rated every frame** on distance to the leader, staying on the same side as the leader, visibility of targets, distance to other buddies and **not standing in front of the player** — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- Walk, run and sprint have fixed speeds, chosen by how far she must go; short shuffles only happen when her position is exposed — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- If the player walks into her she plays a dodge with a spoken complaint, which turned a problem into character — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- She used to pop out of cover when the player arrived; it was replaced by both sharing the cover — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- **Default is not to shoot.** A buddy who gives away your position is "extremely infuriating" and breaks trust — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- Her shots did no damage in at least some cases, and players **rarely realised**, so balance was kept without breaking immersion — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf). The conditions could not be read.
- Gifts are limited to ammo and health, on a "really long timer". In playtesting she gave one stuck player ammo every minute, which annoyed — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- Teleporting is allowed only for grapples — [ch. 35](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)
- Companions were effectively invisible to enemies during stealth in the first game; Part II reworked this and lets companions make their own stealth kills and do real damage **[2nd]** — [Gamerant](https://gamerant.com/the-last-of-us-2-ellie-ai-companion/)

**Elizabeth, BioShock Infinite**
- She needs no protection and throws useful items as required **[2nd]** — [Wikipedia](https://en.wikipedia.org/wiki/BioShock_Infinite). Items come at irregular intervals, matched to need: ammo, health or salts **[2nd]** — [Forbes](https://www.forbes.com/sites/games/2013/04/09/bioshock-infinite-review-xbox-360-version/)
- Irrational avoided giving her the player's own tools, such as a gun **[2nd]** — [Arkaevren](https://arkaevren.com/en/games/bioshock-infinite/2013/production-story/)
- "Goal side" positioning, an idea from football: place her by where the player is and is heading, using points in the world; the team borrowed from theatre, and she calls out to draw attention to what she is about to do **[2nd, reports of AI lead John Abercrombie's GDC 2014 talk]** — [Edge via MITV blog](https://mitvblog.blogspot.com/2014/03/bioshock-infinites-ai-lead-on.html); [The Escapist](https://escapistmagazine.com/?p=56728)

**Mass Effect 2 and player control**
- John Winski, ex-BioWare: the team tried to avoid taking control from the player, and squadmate lines should feel like banter, though timing them was hard **[DEV quote via press]** — [GamesRadar](https://www.gamesradar.com/games/mass-effect/before-creating-mass-effect-2-a-bioware-dev-says-he-was-told-to-play-gears-of-war-and-call-of-duty/)

**Player study**
- 2026 virtual-reality study: AI help lowers workload, but help that runs without the player's involvement can dull the sense of taking part **[STUDY]** — [arXiv 2609.13727](https://arxiv.org/html/2609.13727)
- Constant interruption is a known failure: Navi in Ocarina of Time called more maddening than helpful **[2nd, opinion]** — [The Ringer](https://www.theringer.com/2020/06/30/video-games/last-of-us-part-ii-ai-sidekicks-non-player-characters)

### Inferences
Ally rules for Starward (proposals built on the above):
1. **Player order outranks everything** except staying alive and hard blocks. Give a direct order a very large score, not a mild bonus, until done or cancelled. The ally says "On it", and if it must refuse, says why once.
2. **Personality shows in *how*, not *whether*.** A cautious ally obeys "hold the door" from cover; a bold one stands in it.
3. **Leave the kill.** If the player is hitting a target and it is below about 25% health, allies lower its score and pick what threatens the player. Exception: the target is about to hurt someone.
4. **Take the off-screen threat.** Prefer enemies the player is not facing, and call them out ("Behind you!").
5. Keep out of the player's line of fire: if within about 1 m of the aim line, sidestep.
6. Help rarely: at least 60-90 s between gifts, only when really needed. The published failure was one minute, so err longer.
7. Allies speak at most every 4-6 s as a team, except danger calls, and never the same line twice running.
8. Keep ally damage visibly useful but secondary: aim for the player causing 60-70% of the damage. In a class setting this also keeps the maths the deciding factor.
Numbers in 3, 5, 6, 7 and 8 are design estimates.

### Gaps
- Ellie's distances, shooting rules and exact gift timer were not visible. No first-hand source was found on kill-stealing in any game, or on the detail of Mass Effect or XCOM squad AI. "Allies should not steal kills" is common sense here, not a cited fact.
- Abercrombie's account of Elizabeth's *combat* rules is only in the [GDC Vault talk](https://gdcvault.com/play/1020831/contactUs), which was not viewed.

## Q4. Morale, fear and personality

### Takeaway
Fear is the cheapest way to make units look alive, but it must be obvious and consistent. Halo triggers it by events (leader dead, friend dead, great danger) and separates controlled cover from panic; Total War uses a running score with named causes, short shocks and recovery.

### Cited Findings

**Halo**
- "Leader dead retreat" is for Grunts only: an Elite died and no other Elite is near, so flee **[DEV documentation]** — [Halo 2 AI Behavior List](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)
- "Peer dead retreat" is **probabilistic** when a friend dies; danger level is another trigger — [same list](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)
- *Self-preservation* (controlled cover) is a different behaviour from *retreat* (full panic). A fleeing unit may throw a grenade first, runs to a hiding point and cowers. If it has nowhere to go it **turns and charges** — [same list](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)
- Per-creature settings live in a character data file — [same list](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist). Cowardly Grunts were simply given far more retreat impulses than others **[DEV]** — [GDC 2005 paper](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai)
- Players missed the link at first. The team kept adding clues until **every Grunt ran every time an Elite was killed** **[2nd, quoting the 2002 talk]** — [AiGameDev](http://aigamedev.com/open/review/halo-ai/)

**Total War**
- The unit banner shows morale by colour: green healthy, yellow penalised, red about to break **[DEV manual]** — [Creative Assembly manual](https://r2enc.totalwar.com/en/manual/single-player/0087_enc_page_battle_play_phase_conflict_morale)
- Medieval: Total War's five states: Impetuous, Steady, Uncertain, Wavering (about -14 to -5), Routing. Routing units ignore orders until they recover to Wavering. A rout on one flank often starts a chain **[FAN]** — [Totalwar.org: MTW Morale](https://forums.totalwar.org/wiki/index.php/MTW_Morale)
- Shock plus lasting mark: general killed = -8 for a short time and -2 for the rest of the battle **[FAN]** — [same wiki](https://forums.totalwar.org/wiki/index.php/MTW_Morale); a thread times the shock at **20-25 s** **[FAN]** — [Totalwar.org thread](https://forums.totalwar.org/vb/showthread.php/119725-How-much-impact-does-a-generals-death-have-on-army-morale)
- Player-compiled table: flanked -2, enveloped -6, charged in flank -4, ambushed in flank -8, losing -8 to -14, general's rally +8 **[FAN, unverified]** — [Totalwar.org archive](https://forums.totalwar.org/vb/archive/index.php/t-37893.html)
- A later beta listed general recently died -14, recently fled -12, dead -8, only one applying at a time; values differ by game — [Creative Assembly forum](https://community.creative-assembly.com/total-war/total-war/forums/118-total-war/threads/15563-first-beta-morale-feedback)

### Inferences
- Suggested per-unit `nerve` value, 0-100. All numbers below are design estimates shaped by the ratios above:

| Event | Change |
|---|---|
| Leader down | -30 at once, 20 returning over about 20 s |
| Friend down in the same room | -12 |
| Big hit (over 25% of health) | -10 |
| Attacked from two sides | -8 |
| Outnumbered 2 to 1 or worse | -1 per second down to a floor of 40 |
| Friend revived, leader rallies, enemy killed | +15 / +20 / +6 |
| Safe for 3 s | +4 per second up to its base |

- Bands: over 60 normal; 35-60 cautious (more cover, slower to push); 15-35 shaken (falls back one room, shorter bursts, worried line); under 15 breaks (runs, cowers, or surrenders). Use different numbers for entering and leaving a band (break under 15, recover over 30) so it does not flicker.
- Base nerve and loss multiplier come from bravery. Robots or fanatics may skip breaking altogether and need a visible difference.
- Cap it: at most about a third of a side fleeing at once, so fights do not fizzle; a cornered unit fights.
- **Allies should seldom fully panic.** Let them stop at shaken, and let an order or the captain's presence restore them. Losing control of your crew is a mechanic only if the player can fix it.

### Gaps
- Exact Halo chances and thresholds are in game data files and were not found. No official Total War numbers were found. No XCOM panic formula was found.

## Q5. How do players judge intelligence and fairness?

### Takeaway
Players judge what they can see and survive long enough to see. Tougher enemies were rated far smarter in Bungie's test; random play was rated clever in another study; and unexplained advantages feel like cheating.

### Cited Findings
- **Halo playtest, GDC 2002 [DEV, Chris Butcher and Jaime Griesemer]:**

| Version | Too hard | About right | Too easy | Very intelligent | Somewhat | Not intelligent |
|---|---|---|---|---|---|---|
| Weak enemies | 12% | 52% | 36% | 8% | 72% | 20% |
| Tough enemies | 7% | 92% | 0% | 43% | 57% | 0% |

 — [The Illusion of Intelligence, slides](https://www.jmeiners.com/shamans/papers/ai/the_illusion_of_intelligence.pdf). The matching of rows to versions follows slide order plus the slide's "Tougher = Smarter" label, so it is a likely reading and not certain. Sample size not seen.
- Rule from the talk: an AI may have an ability the player lacks if the ability is recognisable and its limits are easy to predict **[2nd, quoting the talk]** — [student write-up](https://henryfinalproject.blogspot.com/2019/04/the-illusion-of-intelligence-talk-by.html)
- Turn-based strategy study with about two dozen AI opponents: one choosing **at random** was rated among the hardest and one of the *least* random. Perceived difficulty correlated highly with realism; actual difficulty less so. Players invented strategies that were not there **[STUDY, Wetzel and Anderson]** — [Game AI Pro 3 ch. 4](http://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter04_Player_Perception_of_AI_Opponents.pdf)
- Believability in a strategy game tracked perceived **intelligence and fairness**, not how human-like the playing style was **[STUDY, thesis]** — [TU Delft](https://repository.tudelft.nl/file/File_6bc80828-6f3b-4aba-9ef5-d05685d0834b)
- When an AI could see through walls, players felt it cheated and the experience suffered **[2nd/STUDY]** — [RoCHI 2018](https://rochi.utcluj.ro/articole/6/RoCHI2018-Ciugurean.pdf). Caution: its "8% to 43%" figure equals Bungie's and is probably that same test repeated; do not count it as separate evidence.
- Reactions need as much care as decisions. Players spot repeated ones quickly; bad hit reactions break immersion; use smart barks but do not overuse them **[DEV, Ocio Barriales]** — [Game AI Pro Online 2021 ch. 11](https://www.gameaipro.com/GameAIProOnlineEdition2021/GameAIProOnlineEdition2021_Chapter11_You_had_me_at_AAAAHHH_On_the_importance_of_reactions_in_game_AI.pdf)

### Inferences
- Order of work by likely effect: (1) enemies last long enough to act; (2) react visibly to hits, deaths and orders; (3) say the intention; (4) tokens so attacks take turns; (5) only then more decision options.
- The study on random play means a *little* noise is safe and even flattering; players supply the reasons. It does not mean random is enough, since the test was turn-based.
- Fairness checklist: telegraph every strong attack (design estimate: 0.4-0.8 s, longer on Support); the first shot at an unaware player misses; no shooting from off-screen without a cue; no knowledge through walls (use `last_seen_pos`); reaction delay 0.25-0.6 s with spread by personality.
- Change difficulty by budgets, delays and telegraph length before health, but do not make enemies so weak that they die before doing anything.
- On a phone, speech should be a short bubble or icon over the head as well as sound: "!" noticed, "?" lost you, shield = covering, running figure = falling back.

### Gaps
- No controlled study was found of telegraph length, token count or barks in squad shooters. The Halo figures are one internal test from 2002, and tougher enemies can also become tedious if overdone.

## Q6. A minimal design that follows from the evidence

### Takeaway
One brain for both sides, about eight actions, three to five traits, one shared blackboard and a token referee. Allies use the same brain plus the order rule and the restraint rules.

### Cited Findings
- Precedent for one shared set of parts, tuned by data for each character: Halo 2's per-creature retreat impulses — [GDC 2005 paper](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai); Killzone 3's one planner for commander, squad and bot — [Game AI Pro ch. 29](http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter29_Hierarchical_AI_for_Multiplayer_Bots_in_Killzone_3.pdf)
- Open code to compare with: a Godot utility scorer in game-ai-kit (`godot/addons/ai_utility/action_choice.gd`) — [game-ai-kit](https://github.com/boscocp/game-ai-kit/blob/main/docs/concepts/the-literature-and-the-kit.md). Code quality and licence were not checked.

### Inferences
Actions: attack, reposition/flank, take cover, suppress, fall back, help wounded, regroup on leader, follow order (allies). Sketch, untested:

```gdscript
func think() -> void:
    if now < commit_until and not interrupted: return
    var best = null
    var best_score := 0.0
    for a in actions:
        var s := 1.0
        for c in a.considerations:
            s *= c.curve(c.input(self, squad))   # each 0..1; any 0 = veto
            if s <= 0.0: break
        s = compensate(s, a.considerations.size())
        s *= a.trait_weight(traits)              # personality
        if a == current: s *= 1.25               # stickiness
        if s > best_score:
            best_score = s
            best = a
    if best and best != current and (not best.needs_token or squad.request_token(self, best)):
        switch_to(best)                          # sets commit_until, says a line
```
If the token is refused the unit should take its next-best action that needs none, not simply keep the old one.

- Cost for 20 units x 8 actions x 4 considerations at 2.5 thinks a second is about 1,600 small evaluations a second, which should be modest; line-of-sight rays are the likelier cost, so cache one result per pair and refresh on the think timer. Measure on a phone.
- Tests worth having: action changes per unit per minute (catches dithering); simultaneous attackers never above budget; tokens never leak; ally obeys an order within one think; share of kills by player and allies; every flee has a visible cause in the previous 2 s.

### Gaps
- None of these starting values has been playtested in Starward. Current boarding code was not reviewed for these notes.
