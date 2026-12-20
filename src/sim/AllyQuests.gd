extends RefCounted
## Ally artefact quests (plan §5; owner, 19 Dec: "a player who is peaceful can find artefacts
## in far away planets across the galaxy"). An allied race asks you to bring back its own lost
## relic: it names one of its worlds, the relic is planted there (SurfaceLife.force_artefact),
## and you land anywhere on that world and pulse-scan. When story.artefacts gains the relic the
## quest pays, and the planted relic is cleared. Call from a scene: SurfaceLife needs GameState.

const Diplomacy = preload("res://src/sim/Diplomacy.gd")
const SurfaceLife = preload("res://src/scenes/SurfaceLife.gd")

const REWARD_MU := 2000.0
const REWARD_STANDING := 10.0

## the relic each race lost (Diplomacy.ARTEFACT_RACE turned round)
static func relic_of(race: String) -> String:
	for a in Diplomacy.ARTEFACT_RACE:
		if Diplomacy.ARTEFACT_RACE[a] == race:
			return String(a)
	return ""

## the quest running for this race: {body, artefact} or {}
static func active(st, race: String) -> Dictionary:
	var q = st.flags.get("ally_quest_" + race, {})
	return q if q is Dictionary else {}

## one of the race's own worlds with no artefact of its own, the same one every time
static func pick_world(galaxy, race: String) -> String:
	var stars: Array = []
	for id in galaxy.chart.stars:
		if String(galaxy.chart.star(id).get("owner", "")) == race:
			stars.append(String(id))
	stars.sort()
	if stars.is_empty():
		return ""
	var start: int = abs(hash(race + "|relic")) % stars.size()
	for k in stars.size():
		var sid: String = stars[(start + k) % stars.size()]
		for b in galaxy.star_bodies(sid):
			if not bool(b.get("landable", false)):
				continue                           # (gas giants and stars: nowhere to land)
			if SurfaceLife.forced_artefact(String(b["id"])) != "":
				continue
			if SurfaceLife.artefact_sites(b).is_empty():
				return String(b["id"])
	return ""

## An ally with its relic still lost asks you to fetch it. Returns the quest offered, or {}.
static func offer(st, galaxy, race: String) -> Dictionary:
	if Diplomacy.stance(st, race) != "allied" or not active(st, race).is_empty() or st.flag("ally_quest_done_" + race):
		return {}
	var relic := relic_of(race)
	if relic == "" or relic in st.artefacts:
		return {}
	var world := pick_world(galaxy, race)
	if world == "":
		return {}
	SurfaceLife.force_artefact(world, relic)
	var q := {"body": world, "artefact": relic}
	st.flags["ally_quest_" + race] = q
	return q

## the words for a quest: where to go and what to do there
static func text(galaxy, race: String, q: Dictionary) -> String:
	var b: Dictionary = galaxy.body(String(q["body"]))
	var info: Dictionary = SurfaceLife.artefact_info(String(q["artefact"]))
	var star: String = String(galaxy.chart.star(String(b.get("star", ""))).get("name", "")) if b.has("star") else ""
	return "The %s ask a favour of an ally: their %s lies on %s%s. Land anywhere on it and pulse-scan; bring it home for %d MU." % [
		race.capitalize(), String(info.get("name", q["artefact"])), String(b.get("name", q["body"])), (" (%s)" % star) if star != "" else "", int(REWARD_MU)]

## Pays any quest whose relic you now hold, and clears the planted relic. Returns the races paid.
static func complete(st, ship) -> Array:
	var paid := []
	for race in Diplomacy.RACES:
		var q := active(st, race)
		if q.is_empty() or not String(q["artefact"]) in st.artefacts:
			continue
		SurfaceLife.force_artefact(String(q["body"]), "")
		st.flags.erase("ally_quest_" + race)
		st.set_flag("ally_quest_done_" + race)
		ship.credits += REWARD_MU
		st.stand(race, REWARD_STANDING)
		paid.append(race)
	return paid
