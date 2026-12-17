# Weapon upgrades in the XXVc Gold Box games (research note)

Research only. Starward uses its own names, numbers and art. No weapon lists or stats were copied,
and none should be.

Games: *Buck Rogers: Countdown to Doomsday* (SSI, 1990) and *Buck Rogers: Matrix Cubed* (SSI,
1992). Both run on the Gold Box engine and use TSR's XXVc tabletop rules.

## How sure this is

This session's network could not open any of the detailed sources: walkthroughs, the manual text,
the CRPG Addict posts or the equipment index. Their hosts are blocked here. What follows comes from
search-result summaries of those pages (cited below) and from general knowledge of the Gold Box
games. Each point is marked:

- **[source]**: a search summary of the cited page says so;
- **[recall]**: general knowledge, not checked against a source tonight. Check before relying on it.

## Mechanics

**Where better weapons come from**
- You buy kit at shops ("weapons depots") with credits, and sell the loot you took from enemies.
  A walkthrough notes selling the equipment found at Chicagorg and re-equipping at the depot by
  headquarters. [source: the-spoiler.com walkthrough, via search]
- Progress is mostly *place-gated*. New locations (other planets, stations, enemy bases) have
  better stock in their shops and better gear on the enemies there. There is no upgrade menu:
  you swap a weapon for a better one. [recall]
- Gold Box games grade items with "+N" bonuses (to hit and damage), and in Matrix Cubed and
  Countdown these turn up mainly as loot. I could not confirm the exact naming. [recall,
  uncertain]

**Skills change how well a weapon works, not the weapon itself**
- Characters have careers (warrior, rogue, engineer, medic, rocketjock) with skill points. Combat
  ability comes from the character (career, level, Dexterity), and gear adds a bonus on top.
  [recall]
- There are maintenance skills (*Repair Weapon*, *Jury Rig*, ship-system repair skills). Giant
  Bomb's summary says weapons can break and Repair Weapon fixes them. The CRPG Addict's verdict was
  that he never found a use for Repair Weapon, and that Jury Rig overlapped with it. So upkeep
  existed but hardly mattered. [source: giantbomb.com; crpgaddict.blogspot.com final rating]

**Ammunition**
- Sources disagree. Wikipedia's summary says ammunition is not needed. An RPGGamers walkthrough
  says the "more entertaining" weapons use ammo, so they are often too costly to fire. A Matrix
  Cubed reviewer says ammo is built into each weapon rather than carried as a separate item.
  [source: all three, via search]
- Reading these together: ordinary guns do not track ammunition, but the big weapons (grenades,
  rockets, heavy weapons) cost money per use. That cost is the brake on the best weapons. [inference]

**Weapon families** [recall]
- Melee (knives, swords, some with high-tech edges) against ranged (rocket-propelled slug guns,
  lasers, needle and stun guns), plus thrown grenades with an area effect and a few heavy
  weapons. Different families suit different targets, such as armour types or groups against
  single enemies. This gives a *side-grade* choice, not only a "bigger number" choice.

**Ships** [recall, uncertain]
- Ship-to-ship combat uses the ship's own weapons. Damage to ship systems is fixed with the repair
  skills. I found no evidence of a ship-weapon upgrade tree.

**Matrix Cubed** [source + recall]
- The same rules and engine as Countdown. You can import the party, and its gear comes with it.
  [source: Wikipedia/MobyGames summaries] I could not confirm any crafting or parts-based upgrade
  system. The progression still looks like "find or buy the next weapon". [recall]

## What Starward can take from this (our own design)

The useful idea is that upgrades are a choice made in a place, and are not just a menu. Suggested
tiers:

- **Support**: a few weapon *families* with clear trade-offs (range, spread, power use), so the
  pupil picks by the situation, not only by number. The ship's armoury shows each weapon's reach as
  a drawn arc or cone in the scene.
- **Core**: tiers unlock by *place*. Reaching a new port opens a better grade, as in the Gold Box
  games, but the grade is earned in the scene. For example: a power cell's charge is a ratio, a
  wider beam spreads the same energy over a larger area (an inverse-square fall-off you can see),
  and a better weapon is one whose numbers you can read off the scene. Maths stays inside the
  scene, never as a quiz.
- **Stretch**: upkeep with consequences. Heavy weapons cost credits or charge per shot (the Gold
  Box brake on the best kit), and a crew skill (our own version of repair) restores a damaged
  weapon by a step. Avoid the Gold Box mistake of upkeep skills that never matter. If repair
  exists, a fight must sometimes need it.

All names, numbers and art for Starward's weapons are our own (see `src/data/gear.json` in the
build session's branch).

## Sources (search results only; pages not opened)

- Wikipedia, *Buck Rogers: Countdown to Doomsday*: https://en.wikipedia.org/wiki/Buck_Rogers:_Countdown_to_Doomsday
- Wikipedia, *Buck Rogers: Matrix Cubed*: https://en.wikipedia.org/wiki/Buck_Rogers:_Matrix_Cubed
- The CRPG Addict, Countdown to Doomsday final rating: http://crpgaddict.blogspot.com/2013/12/buck-rogers-countdown-to-doomsday-final.html
- The CRPG Addict, Matrix Cubed: https://crpgaddict.blogspot.com/2020/08/game-374-buck-rogers-matrix-cubed-1992.html
- Giant Bomb: https://giantbomb.com/wiki/Games/Buck_Rogers_Countdown_to_Doomsday
- RPGGamers walkthrough: https://rpggamers.com/walkthrough/buck-rogers-countdown-to-doomsday
- the-spoiler.com walkthrough: https://the-spoiler.com/RPG/Electronic.arts/buck.rogers.1.html
- MobyGames, Matrix Cubed: https://www.mobygames.com/game/483

To firm this up, allow (or read by hand) crpgaddict.blogspot.com, gamefaqs.gamespot.com and
archive.org (the original cluebook PDF).
