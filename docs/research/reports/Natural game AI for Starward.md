# Build Claude's judgement in, not online

Starward should give allies and enemies one shared "brain" that runs entirely inside the game. Each unit scores a handful of possible actions, picks the best, sticks with it for a moment, and shows the player why. Claude's part comes before release: it helps write the personalities, the preferences and the short spoken lines, which a person checks and the game then uses offline. Do not connect the fights to a live AI: it would be too slow, cost money to run, and bring child-safety and privacy duties. Natural behaviour comes mostly from simple things: human-like delays, enemies who take turns, and allies who help without stealing the moment. Nothing here has been tried in Starward yet. **Most sources were read only as search extracts, not in full**, because the research session's network blocked them. Every number marked "proposed" is our starting guess, to be tuned by playing.

## Each unit weighs its options, then commits

Give every unit about eight actions: attack, flank, take cover, suppress (keep the enemy's head down), fall back, help the wounded, regroup and follow an order. A few times a second it scores each one on things like danger, distance and health. This is called utility scoring. We chose it because it suits small squads and makes personality easy to add; no source tested the alternatives in a game like this.

The usual fault is dithering, where a unit flips between two equal choices. One published tool fixes this by giving the current action **a 25% bonus** ([Curvature](https://github.com/apoch/curvature/wiki/Utility-Theory-Crash-Course)). We propose that, plus a minimum commitment of about one second. Urgent events such as a hit or a fallen leader can still interrupt, an idea taken from Halo 2 ([Isla](https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai)).

Squads need surprisingly little extra. The makers of F.E.A.R., a shooter known for its clever enemies, said they had **no complex squad behaviours at all**; teamwork emerged from simple choices interacting ([Orkin](https://www.macs.hw.ac.uk/~ruth/ICAPSWorkshop/gdc2006_orkin_jeff_fear/gdc2006_orkin_jeff_fear.doc)). Soldiers talking to each other made it visible ([Game AI Pro 2](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter02_Combat_Dialogue_in_FEAR_The_Illusion_of_Communication.pdf)). Starward needs one shared notepad per side (last place the enemy was seen, who has claimed which spot) and a referee who limits how many attack at once. Half-Life 2's soldiers allow **two attackers at a time** ([game code](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/hl2/npc_combine.cpp)). We propose two on Support and Core and three on Stretch, while the rest flank, cover or reload.

## Natural movement means delay, weight and mistakes

People do not react instantly. A game AI specialist suggests at least **0.2 seconds** for a simple reaction and about **0.4 seconds** to tell friend from foe ([Rabin](https://www.gameaipro.com/GameAIPro3/GameAIPro3_Chapter01_The_Illusion_of_Intelligence.pdf)). Vary each unit slightly, so a squad never moves in step. People turn in order: eyes, head, body, then feet ([Liverpool John Moores University](https://researchonline.ljmu.ac.uk/id/eprint/17597/3/The%20Effects%20of%20Constraining%20Head%20Rotation%20on%20Eye%20and%20Whole-Body%20Coordination%20During%20Standing%20Turns%20at%20Different%20Speeds..pdf)). So when something bangs, show a flinch and a glance at once, and let the decision follow.

Units should speed up and slow down gradually, and queue at doors. Half-Life 2 offers tested settings for followers: they stay about **2.4 to 3 metres** from the leader and ignore small shuffles under 0.9 metres ([game code](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_behavior_follow.cpp)).

Enemies must also be capable of being fooled. They should act only on what they have seen, heard or been told, and search the last place they saw you. Halo's enemies assume you are still where they last saw you, which makes the player feel clever ([Bungie interview](https://www.gamedeveloper.com/game-platforms/in-depth-bungie-on-eight-years-of-i-halo-i-ai)).

For space duels, pilots should attack, break off and come round again on short, uneven timers. In FreeSpace 2, a pilot too long without a hit may break away, and get-aways last **about 2 to 5 seconds** ([game code](https://github.com/scp-fs2open/fs2open.github.com/blob/master/code/ai/aicode.cpp)). Aim should drift and settle, not scatter at random, so that the player's dodging matters. Creatures can notice, freeze, then bolt, passing the alarm along.

## Allies should help without taking over

The makers of The Last of Us held their companion Ellie back. She **does not shoot by default**, avoids standing in front of the player, and gives gifts rarely; in testing, ammo every minute annoyed people ([Dyckhoff](https://www.gameaipro.com/GameAIPro2/GameAIPro2_Chapter35_Ellie_Buddy_AI_in_The_Last_of_Us.pdf)).

Our proposed ally rules follow from that. The player's order comes first, and personality shows in *how* it is obeyed: a cautious ally holds the door from cover, a bold one stands in it. Allies call out threats behind you, keep out of your line of fire and leave you the finishing shot. The player should do about 60 to 70% of the damage, so the pupil's maths still decides the fight.

Fear adds life cheaply. In Halo 2, the small Grunts run when their leader dies ([Microsoft](https://learn.microsoft.com/en-us/halo-master-chief-collection/h2/ai/aibehaviorlist)). Enemies can therefore break and flee; allies should waver, but recover when the captain steps in.

## "A bit of Claude" belongs in the character

A live AI is a poor fit on four counts.

| Issue | What we found |
|---|---|
| Speed | In a 2026 StarCraft II study the fast model took 0.375 seconds per choice and the careful planner about 31 seconds ([study](https://arxiv.org/pdf/2609.27331)). School wi-fi adds more delay. |
| Industry practice | PUBG's AI teammate still leaves movement and combat to conventional AI, and uses the live model for intent and speech ([NVIDIA](https://developer.nvidia.com/blog/how-krafton-built-pubg-ally-a-co-playable-character-powered-by-nvidia-ace/)). |
| Children | Anthropic allows services for under-18s only with safeguards such as age checks, filtering and monitoring ([Anthropic, read in full](https://support.claude.com/en/articles/9307344-responsible-use-of-anthropic-s-models-guidelines-for-organizations-serving-minors)). England's schools department also has safety standards for generative AI products ([DfE](https://www.gov.uk/government/publications/generative-ai-product-safety-standards/generative-ai-product-safety-standards)). |
| Cost | The Claude API has no free tier ([pricing, read in full](https://platform.claude.com/docs/en/about-claude/pricing)). We estimate about $0.03 per pupil for a ten-minute fight, plus a server to keep the access key secret. That breaks the free-tools rule. |

Instead, write 6 to 10 personalities, each with settings for boldness, patience, protectiveness, curiosity and discipline. These change what a unit *prefers*, never what it can see or the laws of physics. One ally can carry Claude's manner: it weighs things up, gives its reason in one plain line ("Two on the left. I'll hold the door while you flank"), admits when it is unsure, and changes its mind when the facts change. Give it its own name, and **do not tell pupils it is a live AI**. It will make real decisions, but it will not learn or hold a conversation.

A live model's one advantage is novelty: it could say things nobody wrote. We found no controlled study showing that players prefer that in a fight, and it would still need this offline brain as a backup.

## "Professional standard" needs a pass mark

We found no published pass marks for combat AI on getting stuck, dithering or win rates. These are our proposals, to adjust after a first test run.

| Check | Proposed pass mark |
|---|---|
| Reaction time | Support 0.5–0.8 s, Core 0.3–0.5 s, Stretch 0.2–0.35 s |
| Warning before a melee hit | At least 0.4 s on every tier |
| Unfair knowledge | None: no acting on unseen, unheard or unreported targets |
| Stuck | Never for more than 3 seconds |
| Ally response to an order | Within 0.5 s |
| Average player's win rate | Support 85–95%, Core 65–80%, Stretch 45–60% |
| Thinking time on the slowest supported phone | About 1 thousandth of a second per frame, on average |

Starward already passes one: by our calculation from its code, the shortest warning is 0.44 seconds, for the Stretch blade. Do not shorten it further. Tiers should differ in reaction time, aim and number of attackers, not in the physics pupils calculate with. Accessibility guidance also favours letting players change difficulty at any time ([Xbox](https://learn.microsoft.com/en-us/xbox/accessibility/xag-version-history)) and slow the game down ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/include-an-option-to-adjust-the-game-speed/)).

We propose about 200 automated, repeatable fights per tier to catch faults. They cannot judge whether the AI feels natural, or measure speed on a real phone.

## Conclusion

Fix what players can see before adding cleverness. In Bungie's own Halo test, the version with tougher enemies was called "very intelligent" by about 43% of testers, against 8% for weaker ones ([slides](https://www.jmeiners.com/shamans/papers/ai/the_illusion_of_intelligence.pdf); the table labels were unclear, so trust the direction more than the figures). We suggest this order: make enemies last long enough to act; add visible reactions and spoken reasons; add turn-taking; then the scoring brain and personalities; then ships and creatures.

Two choices are yours: the win rate for each tier, and the name of the Claude-like ally. The best final test is cheap: hide the names and see whether a few pupils can tell two allies apart by behaviour alone.

## How far to trust the sources

**Read directly:** the Half-Life 2 and FreeSpace 2 game code, the Curvature guide, the two Anthropic pages, and the Starward files behind the melee figure. The boarding code was not fully reviewed.

**Read only as search extracts:** every other source linked above, including the Game AI Pro chapters, the Halo and Microsoft pages, the research papers, and the DfE and accessibility pages. Open the originals before quoting them, and have a person read the DfE page before making any claim about compliance. This is not legal advice.
