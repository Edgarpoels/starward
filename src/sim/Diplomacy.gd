extends RefCounted
## Frontiers, stances and alliances (owner, 20 Dec; plan §5).
##
## The backstory (confirmed by the owner): a Galactic Federation of the old races shared the
## Forebears' knowledge and kept the peace. About 200 years ago it crumbled: members fought over
## Forebear relics (the Vaurak, and the Pyre round the Kindling), trust broke, trade routes went dark,
## and Sol was cut off. The Union is what is left of Sol's Federation government. Now Sol expands
## again, just as the flare wave begins, and everyone is chasing the same mystery.
##
## Each race's stance towards Sol comes from three numbers you can see:
##   attitude = standing (what you have done) + history (old ties and grudges) − worry (Sol's colonies)
## worry = (Sol's influence − 10) × how much that race fears expansion (Colonies.influence_value: 10 is Sol alone)
## Allied: standing 60 or more (StoryState.allied). Otherwise aggressive below −25, defensive below 15, else neutral.

const Colonies = preload("res://src/sim/Colonies.gd")

const RACES := ["krellid", "sylvari", "vaurak", "aethel", "oort", "pyre"]

const HISTORY := {
	"krellid": {"base": 10.0, "worry_k": 0.6, "ethos": "defensive",
		"past": "Federation shipwrights. The Hive still keeps Sol's old trade combs, and the debt Sol never paid when the routes went dark.",
		"agenda": "Wants the Forebear designs to rebuild the hive fleets. Will trade for them, not fight for them.",
		"ally": "Hive yards fit your ship more cheaply, and Krellid escorts fly with you."},
	"sylvari": {"base": 0.0, "worry_k": 1.0, "ethos": "defensive",
		"past": "The Federation's gardeners. They sealed their worlds when it fell, and blame young races' greed for the war.",
		"agenda": "Wants the wave stopped for every living world, and distrusts anyone who wants the Kindling's power.",
		"ally": "They share the green worlds' charts and their seed vaults' secrets."},
	"vaurak": {"base": -20.0, "worry_k": 0.3, "ethos": "aggressive",
		"past": "The Clans fought for the Forebear relics and helped break the Federation. They remember that Sol sided with the Aethel.",
		"agenda": "Wants the gates to the Core, and the Kindling for the Clans.",
		"ally": "The Clan opens its gates and toll lanes, and its warships answer your call."},
	"aethel": {"base": 15.0, "worry_k": 0.4, "ethos": "neutral",
		"past": "Keepers of the Federation archives. They watched it fall, and blame themselves for keeping its secrets too well.",
		"agenda": "Wants to read the Forebear records first, and then decide who may know.",
		"ally": "They open the archive ruins and the lens quests."},
	"oort": {"base": 20.0, "worry_k": 0.1, "ethos": "neutral",
		"past": "The Federation's couriers. Their beacons still carry Sol's old call signs.",
		"agenda": "Wants the comet roads kept open; they trade news of the wave with everyone.",
		"ally": "Their beacons chart the comet roads for you and they sell ice cheaply."},
	"pyre": {"base": -60.0, "worry_k": 0.0, "ethos": "aggressive",
		"past": "Never in the Federation. The Swarm woke as it fell, round the Kindling.",
		"agenda": "Guards the Kindling. Anything that comes near is fuel.",
		"ally": "No one has ever allied with the Swarm."},
}

static func influence(st) -> float:
	return Colonies.influence_value(st.colonies, float(st.day))

static func worry(st, race: String) -> float:
	return maxf(0.0, influence(st) - 10.0) * float(HISTORY.get(race, {}).get("worry_k", 0.0))

static func attitude(st, race: String) -> float:
	return float(st.standing.get(race, 0.0)) + float(HISTORY.get(race, {}).get("base", 0.0)) - worry(st, race)

static func stance(st, race: String) -> String:
	if not HISTORY.has(race):
		return "neutral"
	if race != "pyre" and st.allied(race):
		return "allied"
	var a := attitude(st, race)
	if a < -25.0:
		return "aggressive"
	if a < 15.0:
		return "defensive"
	return "neutral"

## how a stance shifts a meeting's starting trust (Encounter.trust, 0..100)
static func trust_shift(stance_name: String) -> float:
	return {"allied": 35.0, "neutral": 0.0, "defensive": -10.0, "aggressive": -30.0}.get(stance_name, 0.0)

## what their yards, depots and traders charge you (allies give better prices)
static func price_factor(st, race: String) -> float:
	return {"allied": 0.85, "neutral": 1.0, "defensive": 1.05, "aggressive": 1.2}.get(stance(st, race), 1.0)

## the working, at the player's tier: Support in words, Core the sum, Stretch with the worry formula
static func explain(st, race: String, tier: String) -> String:
	var h: Dictionary = HISTORY[race]
	var sd := float(st.standing.get(race, 0.0))
	var w := worry(st, race)
	match tier:
		"support":
			var mood := "worried by Sol's colonies" if w > 1.0 else "not worried by Sol's colonies"
			return "%s: %s. Your deeds count %s; old history counts %s; they are %s." % [race.capitalize(), stance(st, race), "for you" if sd >= 0.0 else "against you", "for you" if float(h["base"]) >= 0.0 else "against you", mood]
		"stretch":
			return "%s: attitude = standing + history − worry = %.0f + %.0f − (%.1f − 10) × %.1f = %.0f → %s" % [race.capitalize(), sd, float(h["base"]), influence(st), float(h["worry_k"]), attitude(st, race), stance(st, race)]
	return "%s: attitude = standing %.0f + history %.0f − worry %.0f = %.0f → %s" % [race.capitalize(), sd, float(h["base"]), w, attitude(st, race), stance(st, race)]

## a gift of a race's own relic back to them: +30 standing, once per artefact
const ARTEFACT_RACE := {"krell_chime": "krellid", "sylvari_seed": "sylvari", "vaurak_blade": "vaurak", "aethel_lens": "aethel", "oort_beacon": "oort"}

static func giftable(st, race: String) -> String:
	for a in st.artefacts:
		if ARTEFACT_RACE.get(String(a), "") == race and not st.flag("gifted_" + String(a)):
			return String(a)
	return ""

static func give_gift(st, race: String) -> String:
	var a := giftable(st, race)
	if a == "":
		return ""
	st.set_flag("gifted_" + a)
	st.stand(race, 30.0)
	return a

## frontiers: a race's wormhole mouths, charted when you first arrive there
static func frontier_stars(chart, race: String) -> Array:
	var out := []
	for id in chart.stars:
		if String(chart.star(id).get("owner", "")) == race and chart.is_frontier(id):
			out.append(id)
	return out

static func charted(st, chart, race: String) -> Array:
	var fs := frontier_stars(chart, race)
	var n := 0
	for id in fs:
		if st.flag("charted_" + String(id)):
			n += 1
	return [n, fs.size()]

## Allies share their charts (plan §5): every one of their frontier stars is marked charted
## (no MU: the cartographers' bounty is for your own flying). Returns the stars newly marked;
## shares once per race (flag charts_<race>).
static func share_charts(st, chart, race: String) -> Array:
	if race == "pyre" or stance(st, race) != "allied" or st.flag("charts_" + race):
		return []
	st.set_flag("charts_" + race)
	var out := []
	for id in frontier_stars(chart, race):
		if not st.flag("charted_" + String(id)):
			st.set_flag("charted_" + String(id))
			out.append(id)
	return out
