extends RefCounted
## The science behind the creatures on a landing site. Pure functions, no scene,
## so tests can check them.
##
## Energy pyramid (Lindeman, 1942): plants catch the energy; only about 10% of it
## passes up each feeding level (real values 5–20%), so big predators are rare.
## Kleiber's law: an animal's energy use ∝ mass^¾ (a 16× heavier animal needs 8× the food).
## Square–cube law: legs carry weight m × g, and m ∝ length³ while leg strength ∝ width²,
## so leg width ÷ length ∝ √(g × length): high gravity makes squat, thick-legged animals.
## Bergmann's rule: in the cold, animals tend to be bigger (less surface for their volume);
## Allen's rule: in the cold, ears, tails and limbs are shorter. Both are tendencies, with exceptions.

const TRANSFER := 0.10          # the 10% rule
const KJ_PER_G := 18.0          # energy in a gram of dry plant matter
const KLEIBER_W := 3.4          # watts for a 1 kg animal; scales as mass^0.75
const SECONDS_PER_YEAR := 3.156e7

# net primary production: new plant matter each year, g per m² (Whittaker & Likens)
const NPP := {"rainforest": 2200.0, "temperate_rain": 1300.0, "forest": 1200.0, "taiga": 800.0, "savanna": 900.0,
	"grassland": 600.0, "shrubland": 700.0, "tundra": 140.0, "hot_desert": 90.0, "cold_desert": 60.0,
	"wetland": 2000.0, "ice": 3.0, "vent": 30.0}

static func npp(biome: String) -> float:
	return float(NPP.get(biome, 50.0))

static func producer_kj(biome: String, area_m2: float) -> float:
	# energy the plants on the site catch and store each year
	return npp(biome) * area_m2 * KJ_PER_G

static func level_kj(biome: String, area_m2: float, level: int) -> float:
	# level 1 = plants, 2 = plant-eaters, 3 = predators, 4 = top predators
	return producer_kj(biome, area_m2) * pow(TRANSFER, level - 1)

static func need_kj(mass_kg: float) -> float:
	# yearly energy for one animal (Kleiber): 3.4 W × mass^0.75, for a year
	return KLEIBER_W * pow(mass_kg, 0.75) * SECONDS_PER_YEAR / 1000.0

static func carrying(biome: String, area_m2: float, level: int, mass_kg: float) -> float:
	# how many animals of this size the site's food at that level can keep alive
	return level_kj(biome, area_m2, level) / need_kj(mass_kg)

static func size_factor(g_rel: float, temp_c: float) -> float:
	# overall body size: smaller in high gravity (square–cube), bigger in the cold (Bergmann)
	var by_g := clampf(1.0 / maxf(g_rel, 0.05), 0.5, 1.8)
	var by_t := clampf(1.0 + (15.0 - temp_c) / 60.0, 0.8, 1.35)
	return by_g * by_t

static func leg_factor(g_rel: float, len_rel: float = 1.0) -> float:
	# leg width ÷ length, relative to the same animal on Earth: √(g × length)
	return sqrt(maxf(g_rel, 0.01) * maxf(len_rel, 0.01))

static func limb_factor(temp_c: float) -> float:
	# ears, tails and limbs: longer in the heat to shed it, shorter in the cold (Allen)
	return clampf(1.0 + (temp_c - 15.0) / 50.0, 0.7, 1.4)

static func shape_lines(g_rel: float, temp_c: float) -> Array:
	# the plain-English reasons for a creature's build on this world
	var out := []
	var lf := leg_factor(g_rel)
	if g_rel > 1.3:
		out.append("g = %.1f × Earth: short, thick legs. For the same length, leg width ∝ √(g × length) = %.1f× Earth's; so animals here stay smaller (about 1 ÷ g = %.1f× Earth size)" % [g_rel, lf, clampf(1.0 / g_rel, 0.5, 1.8)])
	elif g_rel < 0.6:
		out.append("g = %.1f × Earth: tall and slender. Legs need only %.1f× Earth's width, so animals can grow larger (1 ÷ g = %.1f×)" % [g_rel, lf, clampf(1.0 / maxf(g_rel, 0.05), 0.5, 1.8)])
	else:
		out.append("g = %.1f × Earth: legs much like an Earth animal's" % g_rel)
	if temp_c < 0.0:
		out.append("cold (%d °C): bigger, rounder body, short ears and tail: less surface to lose heat (Bergmann, Allen)" % int(temp_c))
	elif temp_c > 25.0:
		out.append("hot (%d °C): smaller body, long ears and limbs that shed heat (Allen)" % int(temp_c))
	return out

static func pyramid(biome: String, area_m2: float) -> Array:
	# [{level, kj}] for plants up to top predators
	var out := []
	for lv in range(1, 5):
		out.append({"level": lv, "kj": level_kj(biome, area_m2, lv)})
	return out
