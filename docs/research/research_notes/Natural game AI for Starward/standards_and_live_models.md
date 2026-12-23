# Unit AI standards, and whether a live language model should make decisions

Researched 23 December 2026. How each source was read:
- **[page]** = the page itself was fetched and read.
- **[excerpt]** = read only as search-result text. This session's network blocks gov.uk, ico.org.uk, learn.microsoft.com, gameaccessibilityguidelines.com, arxiv.org, ai.google.dev and developer.nvidia.com. Treat wording as paraphrase, and open the page before quoting it formally.
- **[repo]** = read in this repository.

## 1. What measurable quality bar should combat AI meet?

### Takeaway
Published sources support a few firm numbers: reactions of about 0.2 to 0.4 s, visible wind-ups, about 10 ms of app work per 60 fps frame, and difficulty that can be changed at any time. No published standard gives pass marks for stuck time, dithering, idle time or win rate, so the figures proposed under Inferences are starting points to tune on this game.

### Cited Findings

**Reaction time and fairness**
- Steve Rabin's "Agent Reaction Time" chapter puts a reasonable reaction of an enemy to seeing the player at roughly 0.2 to 0.4 s, longer depending on context. [excerpt, opening only] — [Game AI Pro](https://www.oreilly.com/library/view/game-ai-pro/9781482254792/K23980_C005.xhtml)
- A fighting-game AI team gave their agent an average 230 ms delay so it had no reflex advantage, matched to professional players' average reaction time. [excerpt] — [arXiv 1904.03821](https://arxiv.org/pdf/1904.03821)
- For Honor: a fully buffered 400 ms attack leaves the defender about 300 ms to react; a well-delayed one about 233 ms. This is an adult competitive game, so it is a floor, not a target for pupils. [excerpt] — [Ubisoft](https://www.ubisoft.com/en-us/game/for-honor/news-updates/9OPowoU28h2YRO8zSvw5z/testing-grounds-how-attacks-are-changing)

**Readability and seeming intelligent**
- Unity's enemy AI guide describes telegraphing as a cue before an attack, and says the short delay is what makes the attack fair. [excerpt] — [Unity](https://unity.com/blog/how-enemy-ai-works-video-games)
- Halo (Butcher and Griesemer, GDC 2002): in playtests of weak against tough enemies, about 8% against 43% of testers called the AI "very intelligent", and about 52% against 92% said difficulty was about right. The slides conclude "Tougher = Smarter". The column labels were unclear in the extracted text, so the direction is sound but the exact figures need checking. [excerpt] — [slides](https://www.jmeiners.com/shamans/papers/ai/the_illusion_of_intelligence.pdf)
- Same talk: testers read one deliberate AI feature as a bug and said it made the AI look dumb. Correct behaviour that players cannot read counts against you. [excerpt] — [talk archive](https://halo.bungie.org/misc/gdc.2002.haloai/talk.html?page=2)

**Difficulty and accessibility**
- Xbox Accessibility Guideline (XAG) 108, per the version history: at least one extra difficulty setting, ideally four or more presets; pausing in single-player (v2.5); players can change difficulty at any time without losing progress (v3.0). [excerpt; page date not shown] — [XAG version history](https://learn.microsoft.com/en-us/xbox/accessibility/xag-version-history)
- XAG 107 suggests letting players slow the game so they can act between enemy attacks, and flags rapid repeated presses as a barrier. [excerpt; page date not shown] — [XAG 107](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/107)
- XAG 116: timed on-screen elements such as tutorial windows and speaker dialogue should be extendable to at least ten times the default, or the limit should be removable. This applies to unit barks and battle messages. [excerpt] — [XAG version history](https://learn.microsoft.com/en-us/xbox/accessibility/xag-version-history)
- Game Accessibility Guidelines: a game speed option relieves precise-timing problems "very effectively" and gives more time to take in what is happening. [excerpt; page date not shown] — [game speed](https://gameaccessibilityguidelines.com/include-an-option-to-adjust-the-game-speed/)
- They also advise exposing as many gameplay variables as possible; one player example asks for slower enemy reactions. [excerpt] — [fine-tuning](https://gameaccessibilityguidelines.com/allow-gameplay-to-be-fine-tuned-by-exposing-as-many-variables-as-possible/)

**Frame time in the browser**
- 60 fps gives about 16 ms a frame; the browser needs about 6 ms, leaving about 10 ms for all app work. web.dev now prefers Core Web Vitals over this RAIL model for page goals, but the frame arithmetic stands. [excerpt] — [web.dev RAIL](https://web.dev/articles/rail)
- A long animation frame is one delayed beyond 50 ms. [excerpt] — [MDN](https://developer.mozilla.org/en-US/docs/Web/API/Performance_API/Long_animation_frame_timing)
- Godot's single-threaded web build cannot use threads and is slower than the threaded build. Web export uses the Compatibility renderer (WebGL 2) only. [excerpt] — [Godot docs](https://docs.godotengine.org/en/4.4/tutorials/export/exporting_for_web.html)
- Dropped frames can also break up audio in the single-threaded build, because audio mixing is tied to frame rate; the Web Audio sample playback added in 4.3 avoids this, with some limits. [excerpt] — [Godot 4.3 web report](https://godotengine.org/article/progress-report-web-export-in-4-3/)
- Starward's web export has `thread_support=false`. [repo: `export_presets.cfg`] AI cost therefore lands on the main thread.

**Determinism**
- Godot is not deterministic by default, and its floating-point physics is unsuitable for strict deterministic simulation. [excerpt] — [GDQuest](https://www.gdquest.com/library/glossary/deterministic_simulation)

**Automated testing**
- One published stuck check is a plain rule over the last 10 actions: the same action three times running, or three results running with no change. Three stuck events fail the run. [excerpt] — [AWS for Games](https://aws.amazon.com/blogs/gametech/building-an-ai-game-testing-agent-with-amazon-bedrock/)
- The Wuji testing framework sorts bugs into crash, stuck, logical and balance. [excerpt] — [arXiv 2509.22170](https://arxiv.org/html/2509.22170v1)
- Ten machines running four copies each give nearly 1,000 hours of play a day, and bots are good at finding places to get stuck (vendor claim). [excerpt] — [Keywords Studios](https://www.gamedeveloper.com/article-library/be-smart-about-automation-the-future-is-ai-driven-game-testing-with-keywords-studios)
- A 2022 survey found developers sceptical about relying on automated agents, so keep some human play. [excerpt] — [arXiv 2202.12777](https://arxiv.org/pdf/2202.12777v1)

**What Starward already has** [repo]
- `src/sim/StrikeClock.gd`: melee attacks run on a fixed 60 Hz clock with a wind-up, a direction lock, a strike and a recovery window. Only the wind-up changes by tier (Support x1.3, Core x1.0, Stretch x0.8).
- `src/sim/FoeFit.gd`: enemy ships' statistics rise by visible fitted upgrades, shifted -1 for Support and +1 for Stretch, still obeying a = F / m.
- `tools/dev/fight_balance.sh` runs practice fights headless at a fixed 30 fps; `--autoplay` plays a whole career.
- `CloseCombat.gd`, `RuinExplore.gd` and `Encounter.gd` each contain unseeded-style random calls (`randf`, `randi`) as well as RNG or seed references. Whether a fight can be replayed exactly today was not tested.

### Inferences

**Existing tells against human reaction time** (calculated from `StrikeClock.gd`; time from direction lock to impact)

| Move | Support | Core | Stretch |
|---|---|---|---|
| blade | 0.65 s | 0.52 s | 0.44 s |
| lunge | 0.77 s | 0.64 s | 0.55 s |
| maul | 0.96 s | 0.78 s | 0.66 s |
| hook | 1.01 s | 0.83 s | 0.71 s |

All exceed the 0.23 to 0.30 s in the For Honor figures. Stretch blade has the least spare time once touch and display lag are added, so do not shorten it further.

**Proposed bar.** These thresholds are my proposals, not published standards. Set them after a baseline run.

| Measure | Proposed pass mark | Basis |
|---|---|---|
| Reaction to a new event | Support 0.5 to 0.8 s, Core 0.3 to 0.5 s, Stretch 0.2 to 0.35 s; never under 0.2 s | Rabin range, slower for pupils |
| Lock to impact | At least 0.4 s on every tier | For Honor plus lag allowance |
| Knowledge | 0 decisions using a target the unit has not seen, heard or been told about | Fairness; test by log |
| AI script time | Average at most 1 ms and 95th percentile at most 2 ms a frame for all units, on the slowest supported phone | 10 to 20% of the 10 ms app budget |
| Thinking rate | 4 to 5 decisions a second per unit, staggered; movement every tick | Spreads cost |
| Stuck | Wants to move but covers under 0.25 m in 2 s: none lasting over 3 s; under 0.5% of unit time | Rule-based checks |
| Dithering | At most 1 A to B to A goal flip in 3 s without a new event; under 1% of decisions | Proposal |
| Idle in combat | No stated reason (hold, reload, wait turn) for over 1.5 s: under 2% of unit time | Proposal |
| Win rate, scripted average player | Support 85 to 95%, Core 65 to 80%, Stretch 45 to 60% | Proposal; an owner choice |
| Script errors, not-a-number positions, units outside the map | 0 | Hard fail |
| Same seed, same build, headless | Same decision log and result | Own logic only, not engine physics |

- **Scale tiers without cheating:** vary reaction delay, wind-up, aim error, how many enemies attack at once, and how often they flank. Keep sight rules, physics and damage formulas the same, because pupils calculate with them. FoeFit's Stretch bonus is a real fitted upgrade, so it is honest as long as the player can see it.
- **Do not hide personality.** Following the Halo lesson, each notable choice needs a visible sign: a glance, a pose, a short bark ("Flanking left").
- **Allies need their own bar:** do not block doorways or the player's line of fire, respond to an order within 0.5 s, and do not win the fight without the player.
- **Soak recipe:** 200 seeded fights per tier and encounter type, plus a personality sweep. With 200 runs the 95% margin on a 50% win rate is about plus or minus 7 points, so treat smaller changes as noise. Save the seed of every failure. Quick set per commit: about 10 fights a tier.
- For repeatability, give each fight one seeded random generator, step it on fixed ticks and sort units by a stable id. Headless runs do not measure phone frame time; that needs a real device.
- Accessibility additions worth most: a game speed setting (for example 50 to 100%), tier change mid-game without losing progress, and tells given by shape and sound as well as colour.

### Gaps
- No published numeric standard for stuck, dithering, idle or win rate was found.
- No measured GDScript AI cost for Godot 4.3 single-threaded web on phones was found. Profile it here.
- XAG 103 (additional channels for visual and audio cues) was seen only by title; its detail was not read.
- The full Game AI Pro reaction chapter and any GDC talk on soak testing were not readable. Attack-turn-taking ("tokens") was not sourced here.

## 2. What do live-model game experiments show (2023 to 2026)?

### Takeaway
Live models are used for slow intent and speech, with conventional AI doing the fighting. Even the best-funded example runs the model on the player's own RTX graphics card and keeps combat in a behaviour tree. Evidence that players enjoy it more is thin.

### Cited Findings

| Project | How it works, and figures | Reception or limits |
|---|---|---|
| **PUBG Ally** (KRAFTON, NVIDIA ACE; beta June 2026) | A behaviour tree handles movement and combat every tick; a small on-device model handles intent, coordination and speech. KRAFTON found cloud models often too slow because of network plus inference delay. Runs on cards with as little as 8 GB. [excerpt] — [NVIDIA blog](https://developer.nvidia.com/blog/how-krafton-built-pubg-ally-a-co-playable-character-powered-by-nvidia-ace/) | Unavailable without a compatible RTX card [excerpt] — [tbreak](https://tbreak.com/pubg-ally-ai-teammate-rtx-requirements/). One writer's headline: "I'm not impressed so far" [excerpt, headline only] — [TechRadar](https://techradar.com/computing/gpu/forget-npcs-now-we-have-cpcs-co-playable-characters-or-ai-teammates-in-pubg-courtesy-of-nvidia-ace-tech-but-im-not-impressed-so-far) |
| **inZOI Smart Zoi** | Experimental feature with high hardware demands. [excerpt] — [GameRant](https://gamerant.com/inzoi-smart-zoi-function-explained/) | Mixed, anecdotal player posts: characters cleaning streets and looking in mirrors too often [excerpt] — [inZOI forum](https://forum.playinzoi.com/t/topic/6838); others doubt it changes much [excerpt] — [Steam](https://steamcommunity.com/app/2456740/discussions/0/836123794066162014/) |
| **Generative Agents** (Stanford, 2023) | 25 characters in a small town. A later paper says the study cost thousands of dollars and that cost rises in line with interactions. [excerpt] — [Affordable Generative Agents](https://arxiv.org/html/2402.02053v1) | Research demo, not a shipped game |
| **Voyager** (Minecraft, 2023) | Needed GPT-4, 15 times the price of GPT-3.5; the cheaper model could not do the code generation. [excerpt] — [Voyager](https://arxiv.org/html/2305.16291) | A later paper puts it at about $25 [excerpt] — [VistaWise](https://arxiv.org/html/2508.18722) |
| **SwarmBrain** (StarCraft II, 2024) | A 2,000-token GPT-4 reply could take over 20 s. [excerpt] — [arXiv 2401.17749](https://arxiv.org/pdf/2401.17749) | Authors call that too slow for the game's pace |
| **JEV-Star** (StarCraft II, 2026) | Planning model: median 31.5 s a plan, against about one large decision a second needed. A fast model answers in 0.375 s and picks each action. [excerpt] — [arXiv 2609.27331](https://arxiv.org/pdf/2609.27331) | A slow planner with a fast actor |
| **RealtimeBench** ("The World Won't Wait", 2026) | 180 tasks, six game types. A strong model at about 19 s a reply beats a fast one in five of six types when paused, but scores 1.51 against 13.51 when the clock runs. The fast model cost about $0.011 a task. [excerpt] — [arXiv 2610.20665](https://arxiv.org/html/2610.20665v1) | Results from paused games do not carry over to live play |

### Inferences
- Even 0.375 s, before school wi-fi delay, uses the whole Core reaction allowance. A live model cannot do dodging, cover or targeting.
- It could only set intent every few seconds ("press the left door"), with built-in AI as a full fallback. The built-in AI must therefore be good on its own anyway, so a live model adds cost without removing work.
- A live model also makes fights hard to repeat, which weakens the seeded soak tests in section 1.
- On-device models are out: they need gaming graphics cards and large downloads, while this project has been trimming megabytes from its web build.

### Gaps
- No measured PUBG Ally latency or player survey was found, only developer statements and launch coverage.
- No controlled study was found showing that players prefer live-model combat units to well-made conventional ones.
- The Generative Agents cost figure is second-hand; the original paper was blocked.

## 3. Privacy, child safety, terms, cost and keys (UK schools)

### Takeaway
A live model would turn a static game with no accounts into a generative AI service for children. That brings DfE product standards, ICO duties, provider conditions, a paid server and a running bill. Google's Gemini API terms bar it outright; Anthropic and OpenAI allow it only with safeguards.

### Cited Findings

**Policy pages and dates**

| Page | Date | What it says |
|---|---|---|
| [DfE Generative AI: product safety standards](https://www.gov.uk/government/publications/generative-ai-product-safety-standards/generative-ai-product-safety-standards) [excerpt] | First published 22 January 2025 (as "expectations"); updated **19 January 2026** | Applies to England. Products must reliably block harmful content and keep robust activity logs. The update added cognitive development, emotional and social development, mental health, and manipulation |
| [ICO Children's code strategy](https://cy.ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/protecting-childrens-privacy-online-our-childrens-code-strategy/) [excerpt] | Code fully in force September 2021; page date not seen | Covers websites, apps and games likely to be accessed by children |
| [ICO Children and the UK GDPR](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/children-and-the-uk-gdpr/) [excerpt] | Updated **15 May 2026** for the Data (Use and Access) Act 2025 | A "children's higher protection matters" duty applies to the same services as the code |
| [Anthropic: organisations serving minors](https://support.claude.com/en/articles/9307344-responsible-use-of-anthropic-s-models-guidelines-for-organizations-serving-minors) [page] | Updated **16 March 2026** | Allowed through the API with safeguards |
| [Anthropic consumer terms](https://www.anthropic.com/legal/consumer-terms) [page] | Effective **8 October 2025** | Claude app users must be at least 18, or the local age of consent if higher |
| [OpenAI under-18 API guidance](https://developers.openai.com/api/docs/guides/safety-checks/under-18-api-guidance) [excerpt] | No date shown | Allowed with extra safeguards |
| [OpenAI usage policies](https://openai.com/policies/usage-policies/) [excerpt] | Latest changes effective **20 November 2026** | Protects under-18s from exploitation and age-inappropriate content |
| [Google Gemini API terms](https://ai.google.dev/gemini-api/terms) [excerpt] | Effective date not found | Bars use in services directed at, or likely to be accessed by, under-18s. UK users may be served through paid services only |

**Detail**
- The DfE update reportedly includes a child-development impact plan and continuing monitoring of effects on learners. [excerpt] — [DERA copy of the standards](https://dera.ioe.ac.uk/id/eprint/41822/1/Generative%20AI%20product%20safety%20standards%20-%20GOV.UK.pdf)
- Education providers read the standards as warning against emotional attachment, dependency and manipulative engagement, and against giving full answers by default. [excerpt, secondary] — [Oak National Academy](https://www.thenational.academy/blog/choosing-ai-for-your-school-how-our-ai-tools-exceed-the-dfe-latest-safety-standards), [Third Space Learning](https://thirdspacelearning.com/blog/dfe-generative-ai-product-safety-standards/)
- A DfE consultation proposes a safety certification scheme for education technology and AI products. Its current status was not confirmed. [excerpt] — [DfE consultation](https://consult.education.gov.uk/edtech-regulation-policy-team/education-technology-safety-assurance-certificatio/supporting_documents/introducing-a-certification-scheme-for-assuring-edtech-and-ai-product-safetypdf-1)
- Children's code: profiling off by default, and no nudging children to give unnecessary data or weaken privacy. [excerpt] — [ICO code standards](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/code-standards/)
- The ICO has said it will widen its children's work to mobile games [excerpt] — [December 2025 update](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/protecting-childrens-privacy-online-our-childrens-code-strategy/children-s-code-strategy-progress-update-december-2025/). It also expects to write a separate education technology code [excerpt] — [wider children's work, August 2026](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/children-s-code-strategy-progress-update-august-2026/our-wider-childrens-work)
- Anthropic's safeguards for minors: measures such as age verification, content filtering, monitoring and reporting, and guidance for minors; compliance with child-safety and privacy law, stated publicly; and telling users they are talking to an AI. Anthropic may audit, and may suspend accounts. [page] — [Anthropic](https://support.claude.com/en/articles/9307344-responsible-use-of-anthropic-s-models-guidelines-for-organizations-serving-minors)
- OpenAI also says not to process data of children under 13 without first enabling zero data retention. [excerpt] — [OpenAI](https://developers.openai.com/api/docs/guides/safety-checks/under-18-api-guidance)

**Keys and cost**
- OpenAI: never deploy a key in a browser or mobile app; anyone can take it and spend on your account. Always go through your own server. [excerpt] — [OpenAI key safety](https://help.openai.com/en/articles/5112595-best-practices-for-api-key-safety)
- The Claude API has **no free tier or self-serve trial**; the minimum purchase is $5. Claude Haiku 5.5 costs $0.10 per million input tokens and $0.50 per million output. Claude Opus 5.6 costs $4 and $20. [page, read 23 December 2026] — [Claude pricing](https://platform.claude.com/docs/en/about-claude/pricing)

### Inferences
- **Keys:** GitHub Pages serves only static files, and everything in the Godot web build is downloaded to the pupil's machine. A key placed there, even disguised, is public. A live model would need a separate server with rate limits, abuse controls and spending caps, which GitHub Pages cannot run.
- **Pupil-supplied keys** are not a way round this: they ask children to hold paid accounts, and consumer accounts are for adults.
- **Cost estimate** (my arithmetic, Haiku 5.5, no caching). Actual output could be higher because model thinking is billed as output.

| Design | Calls in a 10-minute fight | Per pupil | Class of 30 |
|---|---|---|---|
| One squad plan every 5 s (1,500 tokens in, 150 out) | 120 | about $0.03 | about $0.80 |
| Six units each deciding every 5 s (800 in, 60 out) | 720 | about $0.08 | about $2.40 |

  Sums: 120 x 1,500 = 180k in ($0.018) plus 18k out ($0.009). 720 x 800 = 576k in ($0.058) plus 43k out ($0.022). At 1,000 pupils playing an hour of fights a month, the squad design is about $160 a month. Small per pupil, but not free, not capped by default, and it breaks the free-tools rule.
- **Is Starward within the DfE standards today?** With no generative AI running in the game, those generative AI standards should not apply to it. The Children's code question is separate and exists either way, but the less data leaves the browser the simpler the answer. This is not legal advice.
- Sending only game state (no names, no typed text) would cut privacy risk, but the pupil's internet address still reaches the server, and provider conditions on minors still apply.
- "Emotional and social development" matters for design even offline: an ally with personality should not guilt pupils into playing longer or claim to be a real person or a real Claude.

### Gaps
- The exact DfE wording was not readable (gov.uk blocked). A person should check it before any claim of compliance.
- ICO rules on free services and on schools as customers were not confirmed.
- The Gemini terms' effective date was not found.
- Whether school filters would block AI provider or proxy addresses was not researched.

## 4. Alternative: use a large model at design time, then run offline

### Takeaway
Use Claude while building the game to write personalities, weights and short barks as reviewed data files, and let ordinary GDScript use them offline. This gives units "a bit of Claude" without sending anything from a pupil's browser. The parts are well supported; no study was found that tests this exact recipe.

### Cited Findings
- KNUDGE (EMNLP 2024) generated game dialogue trees from quest specifications and lore from The Outer Worlds, judged by automatic and human evaluation. Generating dialogue from set facts ahead of time is an established research task. [excerpt] — [ACL Anthology](https://aclanthology.org/2024.emnlp-main.520.pdf)
- A 2024 study trained language models to generate behaviour trees, using synthetic data. Its game relevance was not checked. [excerpt] — [arXiv 2401.08089](https://arxiv.org/pdf/2401.08089)
- A 2026 mapping study of language-model characters compares against scripted dialogue, behaviour trees, state machines, goal planning and utility AI, the conventional methods that still serve as baselines. [excerpt] — [arXiv 2611.05427](https://arxiv.org/pdf/2611.05427)
- PUBG Ally's split keeps reflexes in a behaviour tree and never makes them wait for the model. [excerpt] — [NVIDIA blog](https://developer.nvidia.com/blog/how-krafton-built-pubg-ally-a-co-playable-character-powered-by-nvidia-ace/)

### Inferences

| Test | Built in, offline, model-authored | Live model |
|---|---|---|
| Decision speed | Within a frame | About 0.4 s at best to 30 s, plus network |
| Works on school wi-fi or offline | Yes, once loaded | No |
| Running cost | None | Every fight, plus a server |
| Pupil data leaving the browser | None added | Game state and internet address |
| Unsafe or odd text | All lines reviewed before release | Needs filters and monitoring |
| Repeatable tests | Yes, with seeds | Not reliably |
| Novelty | Limited to what was written | Higher |

**Recommendation: built in and offline.** Confidence is high, because latency, cost, key safety and child safety all point the same way.

How to do it:
1. **Personality data** in a JSON file: about 6 to 10 profiles with traits from 0 to 1 (boldness, patience, protectiveness, curiosity, discipline) that adjust the scores of possible actions. Personality changes preference, never sight, reaction floor or physics.
2. **Decisions with reasons:** each unit scores its options, keeps its choice for a minimum time and records the top reason. That reason drives the pose, the bark and the test log.
3. **"A bit of Claude":** a steady ally profile that weighs options, says why in one plain line ("Two on the left. I will hold the door while you flank"), admits uncertainty and changes its mind on new evidence. Give it its own name; do not present it as a live AI.
4. **Barks:** several lines for each event and personality, filled with true values from the fight. Check them for reading level, UK English and tone. Keep the maths in the scene, not as questions.
5. **Tune in a loop:** run the seeded soak, let the model read the measurements and suggest new weights, run again, and accept only changes that pass the bar on new seeds. A person approves the final set.

Reconsider a live model only for a teacher-side or adults-only tool, or if a funded server, a data protection impact assessment and DfE-level safeguards are all in place.

### Gaps
- No controlled comparison of model-authored against hand-authored combat weights was found.
- Whether pupils notice or value the personalities needs a small playtest. A simple check: can they tell two allies apart by behaviour alone?
