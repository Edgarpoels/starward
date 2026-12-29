// (included by ground.gdshader and ground_scan.gdshader: never load this file itself)
// PHONES ALLOW 16 PICTURES IN ONE SHADER, and the engine keeps the top half of them for itself. Past 16 nothing is drawn at all (the
// ground was black on the owner's tablet, 28 to 29 December); past 8 ours land on the engine's and the ground comes out dark. So there
// are two shaders, each with only the pictures it uses, and the ground pictures share one stack. tests/test_shader_limits.gd counts.
// The rover's ground. TEXTURE is the atlas from RoverSurface._build_mesh: the world's
// painted ground on the left half, its liquid on the right. Real ground textures are
// laid over it where the terrain calls for them; their weights live in small maps
// with one texel per grid point (Terrain.ground_layers), so they blend smoothly.

uniform sampler2D w_land : filter_linear;    // r beach, g scree, b volcanic, a salt flat
uniform sampler2D w_life : filter_linear;    // r the site's biome texture, g shallow water, b seabed, a river
uniform sampler2DArray t_ground : repeat_enable, filter_linear_mipmap;   // the stack (RoverSurface.GROUND, in this order):
#define BEACH 0.0
#define SCREE 1.0
#define VOLCANIC 2.0
#define SALT 3.0
#define SEABED 4.0
#define DEEP 5.0
#define SHALLOW 6.0
#define RIVER 7.0
#ifndef SCANNED
uniform sampler2D t_biome : repeat_enable, filter_linear_mipmap;   // one per site: its biome's ground
#endif
uniform float wn = 64.0;                 // grid cells across the site
uniform float reps = 16.0;               // texture tiles across the site
uniform vec4 wash = vec4(0.0);           // the biome's colour wash, kept as a tint (a = strength)
uniform vec4 liq = vec4(1.0, 1.0, 1.0, 0.0);   // the liquid's colour; a = how much it tints the water
uniform float water_on = 0.0;            // 1: textured water (any liquid but lava)
uniform vec2 flow = vec2(1.0, 0.0);      // the way the river runs, in grid directions
uniform vec4 gmod = vec4(1.0);           // the world's ground colour, already in the vertex colours
uniform vec2 cald = vec2(-1.0);          // a lava lake in the caldera: its centre (site fraction)
uniform float cald_r = 0.06;             // and its radius (site fraction)
uniform float whole = 0.0;               // 1: the map joins up east to west, so the painting must too
uniform float site_m = 512.0;            // the site's width in metres
// scanned ground (RoverSurface._scan_look): one picture of three real surfaces, and the site's own light and slopes
#ifdef SCANNED
uniform sampler2D t_scan : repeat_enable, filter_linear_mipmap;    // r stony dirt, g cracked rock, b loose stones; 0.5 = average
uniform sampler2D w_form : filter_linear;    // r sunlight, g in shadow, b slope, a hollow (0) to crest (1)
uniform sampler2D t_noise : repeat_enable, filter_linear_mipmap;
uniform vec2 wind = vec2(1.0, 0.0);          // the way the wind blows, in grid directions
uniform float ripples = 0.4;                 // how much of the open ground is rippled sand
uniform float blow = 0.0;                    // dust running over the ground (0 to 1)
uniform vec3 c_low = vec3(0.92, 0.86, 0.82);     // the look of this kind of world (RoverSurface.LOOKS): what the painting is
uniform vec3 c_high = vec3(1.16, 1.17, 1.15);    // multiplied by in hollows, on crests, on bare rock and among loose stones
uniform vec3 c_rock = vec3(0.76, 0.74, 0.76);
uniform vec3 c_stone = vec3(0.86, 0.80, 0.78);
uniform vec3 c_shade = vec3(0.46, 0.44, 0.50);   // the light in the shade and in the sun
uniform vec3 c_sun = vec3(1.14, 1.10, 1.03);
uniform float form_w = 128.0;                     // w_form's width without its spare columns
uniform float grey = 0.0;                        // how much of the painting's colour is taken out
uniform float rough = 1.0;                       // how strongly the scans show
uniform float bare_from = 0.60;                  // lower: more bare rock on flat ground
uniform vec3 bands[5];                           // canyon walls: a colour for each rock layer, repeating upwards
uniform vec3 strata = vec3(0.0);                 // (number of layers, metres each, the canyon floor's height); 0 = no canyon
uniform float strata_own = 0.0;                  // 1: layers in shades of the world's own ground, not red sandstone
uniform vec2 ash = vec2(0.0);                    // a volcano: dark rock at the foot (height of the foot, 1 = on)
#endif

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 9.1) * 0.15;
}

// molten rock in the caldera: slow churning lava, plates of cooling crust with glowing
// cracks between them, and a dark solid rim. Glowing rock makes its own light.
vec3 lava_lake(vec2 g, vec3 ground, float shade) {
	float d = distance(g, cald) / cald_r;
	if (d > 1.35) {
		return ground;
	}
	vec2 m = g * site_m;                       // metres
	float pulse = 0.85 + 0.15 * sin(TIME * 2.3 + fbm(m * 0.05) * 6.0);
	float n = fbm(m * 0.09 + vec2(TIME * 0.05, -TIME * 0.03));
	vec3 molten = mix(vec3(0.55, 0.06, 0.02), vec3(1.0, 0.42, 0.06), smoothstep(0.3, 0.75, n));
	molten = mix(molten, vec3(1.0, 0.85, 0.45), smoothstep(0.72, 0.9, n) * pulse);
	// crust plates drift slowly; more of them towards the cooler edge
	float pl = fbm(m * 0.06 + vec2(TIME * 0.012, TIME * 0.008));
	float crust = smoothstep(0.64 - 0.3 * d, 0.7 - 0.3 * d, pl);
	float crack = 1.0 - smoothstep(0.0, 0.03, abs(pl - (0.64 - 0.3 * d)));
	vec3 rock = vec3(0.13, 0.11, 0.1) * shade;
	vec3 lake = mix(molten * pulse, rock, crust);
	lake += vec3(1.0, 0.45, 0.1) * crack * pulse * 0.9;
	// the rim: solid dark rock, with hot cracks running out from the lake
	float rim = smoothstep(0.9, 1.05, d);
	float vein = 1.0 - smoothstep(0.0, 0.05, abs(vnoise(m * 0.22) - 0.5) * 0.7);
	vec3 edge = mix(rock, vec3(1.0, 0.35, 0.08) * pulse, vein * (1.0 - smoothstep(1.0, 1.3, d)) * 0.8);
	vec3 c = mix(lake, edge, rim);
	return mix(c, ground, smoothstep(1.15, 1.35, d));
}

#ifdef SCANNED
// soft noise from a small picture (one lookup instead of a dozen sums: phones), about 16 bumps across it
float nz(vec2 p) {
	return texture(t_noise, p / 16.0).r;
}

// the length nearest to `len` metres that goes a whole number of times across the site
float fit(float len) {
	return site_m / max(1.0, floor(site_m / len + 0.5));
}

// Rocky and icy worlds with real materials. `paint` is the world's own picture, blurred: it gives the colour, the scans the detail.
vec3 scan_ground(vec2 g, vec3 paint, vec3 tint, float scree, float edge_px, vec2 face) {
	vec2 m = g * site_m;                                   // metres
	float height = (m.x + m.y) * 0.5 - face.y;             // the drawing is y = (x + y) / 2 - height
	vec4 form = texture(w_form, vec2((g.x * form_w + 1.0) / (form_w + 2.0), g.y));      // one spare column at each side
	// every pattern fits a whole number of times across the site, so a world drawn whole joins up east to west
	float big = nz(m * 16.0 / fit(762.0) + 5.0);
	float mid = nz(m * 16.0 / fit(213.0) + 17.0);
	vec3 s1 = texture(t_scan, m / fit(26.0)).rgb;
	vec3 s2 = texture(t_scan, vec2(-m.y, m.x) / fit(61.0) + 0.37).rgb;      // the same picture, turned and larger: hides the repeat
	float dirt = mix(s1.r, s2.r, 0.35);
	// rock on a cliff is laid on as you see it, not from above: no smears down the face
	float rock = mix(mix(s1.g, s2.g, 0.55), texture(t_scan, face / (fit(68.0) * 0.5)).g, smoothstep(0.35, 0.7, form.b));
	float stones = mix(s1.b, s2.b, 0.3);
	float zoomed = clamp(1.0 - edge_px * 0.9, 0.0, 1.0);   // 1 up close, 0 when a pixel is over a metre
	// where each one lies: rock on steep ground and in bare patches, stones at its foot, drifted sand in between
	float bare = smoothstep(bare_from, bare_from + 0.16, big + (rock - 0.5) * 0.18);
	float w_rock = clamp(max(smoothstep(0.30, 0.62, form.b + (rock - 0.5) * 0.35 + (mid - 0.5) * 0.4), bare), 0.0, 1.0);
	float w_stone = clamp(smoothstep(0.50, 0.68, mid + (stones - 0.5) * 0.3) * (1.0 - w_rock) + scree * 0.5 * (1.0 - w_rock), 0.0, 1.0);
	float drift = (1.0 - w_rock) * (1.0 - w_stone) * smoothstep(0.62, 0.36, big) * smoothstep(0.34, 0.12, form.b);
	float det = mix(mix(dirt, stones, w_stone), rock, w_rock);
	det = mix(det, 0.5 + (dirt - 0.5) * 0.35, drift * ripples);        // blown sand is smooth
	// wind ripples: crests across the wind, the side facing the sun bright, the far side dark
	vec2 wn2 = normalize(wind);
	float sand = drift * ripples * zoomed * smoothstep(0.42, 0.62, mid + 0.1);
	if (sand > 0.02) {
		float ph = dot(m, wn2) * 2.1 + (textureLod(t_noise, m / 160.0, 0.0).r - 0.5) * 9.0 + (textureLod(t_noise, m / 53.0, 0.0).r - 0.5) * 1.6;
		det += (sin(ph) + 0.35 * sin(ph * 2.0 + 0.8)) * 0.085 * sand;
	}
	// colour: the painting, redder in the hollows, paler dust on the crests, dark basalt where the rock shows
	vec3 dust = paint * tint;
	vec3 c = mix(dust * c_low, dust * c_high, smoothstep(0.3, 0.7, form.a * 0.6 + mid * 0.4));
	c = mix(c, dust * c_rock, w_rock * 0.75);
	c = mix(c, dust * c_stone, w_stone * 0.6);
	c = mix(c, vec3(dot(c, vec3(0.4, 0.4, 0.2))) * mix(vec3(1.0), c_sun / c_sun.g, 0.6) * 1.05, w_stone * smoothstep(0.62, 0.85, stones) * 0.45);
	if (strata.x > 0.0 && height > strata.z + 2.0) {
		// the layers in a canyon wall: the lower one is the older one
		float layer = floor((height - strata.z + (mid - 0.5) * 1.5) / strata.y);
		vec3 band = bands[int(mod(layer, strata.x))];
		c = mix(c, mix(band * 1.15, dust * band * 1.5, strata_own), 0.78);
	}
	c = mix(c, vec3(0.24, 0.21, 0.20), ash.y * 0.6 * (1.0 - clamp((height - ash.x) / 70.0, 0.0, 1.0)));
	c *= mix(1.0, det * 2.0, min(1.0, (0.50 + 0.16 * max(w_rock, w_stone)) * rough));
	// one sun: warm where it falls, cooler and darker in the shade
	float sun = form.r * 1.6 * (1.0 - form.g);
	c *= mix(c_shade, c_sun, clamp(sun, 0.0, 1.35));
	if (blow > 0.0) {
		// thin streamers of dust running with the wind
		vec2 a = vec2(dot(m, wn2), dot(m, vec2(-wn2.y, wn2.x)));
		float st = nz(vec2(a.x * 0.045 - TIME * 0.55, a.y * 0.13 + sin(a.x * 0.05) * 0.8));
		st *= 0.35 + 0.5 * mid;
		c = mix(c, dust * vec3(1.25, 1.18, 1.1), smoothstep(0.34, 0.62, st) * 0.32 * blow * clamp(sun, 0.0, 1.0));
	}
	return c;
}

#endif

varying vec4 vcol;
varying vec2 vface;                      // where the ground is on the undrawn screen, in metres

void vertex() {
	vface = VERTEX / 3.4;                // RoverSurface.K
	vcol = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	bool water = UV.x > 0.5;
	vec2 g = water ? vec2((UV.x - 0.5) * 2.0, UV.y) : vec2(UV.x * 2.0, UV.y);
	vec2 wuv = (g * wn + 0.5) / (wn + 1.0);
	vec2 tuv = g * reps;
	if (whole > 0.5 && !water) {
		base = mix(base, texture(TEXTURE, vec2(fract(g.x + 0.5) * 0.496 + 0.002, UV.y)), smoothstep(0.3, 0.48, abs(g.x - 0.5)));
	}
	if (water) {
		if (water_on < 0.5) {
			COLOR = base * vcol;
		} else {
			vec4 ww = texture(w_life, wuv);
			vec3 c = mix(texture(t_ground, vec3(tuv + vec2(TIME * 0.006, TIME * 0.003), DEEP)).rgb,
				texture(t_ground, vec3(tuv - vec2(TIME * 0.004, 0.0), SHALLOW)).rgb, ww.g);
			// the river texture flows left to right: turn it to run along the channel
			vec2 ruv = vec2(dot(tuv, flow), dot(tuv, vec2(-flow.y, flow.x)));
			ruv.x -= TIME * 0.08;
			c = mix(c, texture(t_ground, vec3(ruv, RIVER)).rgb, ww.a);
			c = mix(c, liq.rgb, liq.a);
			COLOR = vec4(c * vcol.rgb, vcol.a);
		}
	} else {
		vec4 a = texture(w_land, wuv);
		// the vertex colour holds light and shade times the world's ground colour; the
		// textures take the light and shade but only a hint of that colour
		vec3 lit = vcol.rgb / max(gmod.rgb, vec3(0.05)) * mix(vec3(1.0), gmod.rgb, 0.25);
		vec3 c = base.rgb * vcol.rgb;
#ifdef SCANNED
		if (vcol.a > 0.998) {           // (the cut edge of the map is marked with a lower alpha)
			vec3 paint = textureLod(TEXTURE, UV, 4.0).rgb;
			if (whole > 0.5) {
				paint = mix(paint, textureLod(TEXTURE, vec2(fract(g.x + 0.5) * 0.496 + 0.002, UV.y), 4.0).rgb, smoothstep(0.3, 0.48, abs(g.x - 0.5)));
			}
			paint = mix(paint, base.rgb, 0.25);
			paint = mix(paint, vec3(dot(paint, vec3(0.3, 0.55, 0.15))), grey);
			c = scan_ground(g, paint, mix(vec3(1.0), gmod.rgb, 0.6), a.g, length(fwidth(g)) * site_m, vface);
			if (water_on > 0.5) {                          // shores keep their sand and the bed of the sea
				c = mix(c, texture(t_ground, vec3(tuv, BEACH)).rgb * lit, a.r * 0.7);
				c = mix(c, texture(t_ground, vec3(tuv, SEABED)).rgb * lit, texture(w_life, wuv).b);
			}
		}
#else
		vec4 l = texture(w_life, wuv);
		c = mix(c, mix(texture(t_biome, tuv).rgb, wash.rgb, wash.a * 0.35) * lit, l.r);
		c = mix(c, texture(t_ground, vec3(tuv, SCREE)).rgb * lit, a.g);
		c = mix(c, texture(t_ground, vec3(tuv, VOLCANIC)).rgb * lit, a.b);
		c = mix(c, texture(t_ground, vec3(tuv, SALT)).rgb * lit, a.a);
		c = mix(c, texture(t_ground, vec3(tuv, BEACH)).rgb * lit, a.r);
		c = mix(c, texture(t_ground, vec3(tuv, SEABED)).rgb * lit, l.b);
#endif
		if (cald.x >= 0.0) {
			c = lava_lake(g, c, dot(lit, vec3(0.333)));
		}
		COLOR = vec4(c, base.a * vcol.a);
	}
}
