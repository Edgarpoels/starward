shader_type canvas_item;
// The rover's ground. TEXTURE is the atlas from RoverSurface._build_mesh: the world's
// painted ground on the left half, its liquid on the right. Real ground textures are
// laid over it where the terrain calls for them; their weights live in small maps
// with one texel per grid point (Terrain.ground_layers), so they blend smoothly.

uniform sampler2D w_land : filter_linear;    // r beach, g scree, b volcanic, a salt flat
uniform sampler2D w_life : filter_linear;    // r the site's biome texture, b seabed
uniform sampler2D w_water : filter_linear;   // r shallow water, g river
uniform sampler2D t_beach : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_scree : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_volcanic : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_salt : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_biome : repeat_enable, filter_linear_mipmap;   // one per site: its biome's ground
uniform sampler2D t_seabed : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_deep : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_shallow : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_river : repeat_enable, filter_linear_mipmap;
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

varying vec4 vcol;

void vertex() {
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
			vec4 ww = texture(w_water, wuv);
			vec3 c = mix(texture(t_deep, tuv + vec2(TIME * 0.006, TIME * 0.003)).rgb,
				texture(t_shallow, tuv - vec2(TIME * 0.004, 0.0)).rgb, ww.r);
			// the river texture flows left to right: turn it to run along the channel
			vec2 ruv = vec2(dot(tuv, flow), dot(tuv, vec2(-flow.y, flow.x)));
			ruv.x -= TIME * 0.08;
			c = mix(c, texture(t_river, ruv).rgb, ww.g);
			c = mix(c, liq.rgb, liq.a);
			COLOR = vec4(c * vcol.rgb, vcol.a);
		}
	} else {
		vec4 a = texture(w_land, wuv);
		vec4 l = texture(w_life, wuv);
		// the vertex colour holds light and shade times the world's ground colour; the
		// textures take the light and shade but only a hint of that colour
		vec3 lit = vcol.rgb / max(gmod.rgb, vec3(0.05)) * mix(vec3(1.0), gmod.rgb, 0.25);
		vec3 c = base.rgb * vcol.rgb;
		c = mix(c, mix(texture(t_biome, tuv).rgb, wash.rgb, wash.a * 0.35) * lit, l.r);
		c = mix(c, texture(t_scree, tuv).rgb * lit, a.g);
		c = mix(c, texture(t_volcanic, tuv).rgb * lit, a.b);
		c = mix(c, texture(t_salt, tuv).rgb * lit, a.a);
		c = mix(c, texture(t_beach, tuv).rgb * lit, a.r);
		c = mix(c, texture(t_seabed, tuv).rgb * lit, l.b);
		if (cald.x >= 0.0) {
			c = lava_lake(g, c, dot(lit, vec3(0.333)));
		}
		COLOR = vec4(c, base.a * vcol.a);
	}
}
