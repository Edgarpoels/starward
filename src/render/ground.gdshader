shader_type canvas_item;
// The rover's ground. TEXTURE is the atlas from RoverSurface._build_mesh: the world's
// painted ground on the left half, its liquid on the right. Real ground textures are
// laid over it where the terrain calls for them; their weights live in small maps
// with one texel per grid point (Terrain.ground_layers), so they blend smoothly.

uniform sampler2D w_land : filter_linear;    // r beach, g scree, b volcanic, a salt flat
uniform sampler2D w_life : filter_linear;    // r wetland, g rainforest, b seabed
uniform sampler2D w_water : filter_linear;   // r shallow water, g river
uniform sampler2D t_beach : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_scree : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_volcanic : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_salt : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_wetland : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_rainforest : repeat_enable, filter_linear_mipmap;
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
		c = mix(c, mix(texture(t_wetland, tuv).rgb, wash.rgb, wash.a * 0.5) * lit, l.r);
		c = mix(c, mix(texture(t_rainforest, tuv).rgb, wash.rgb, wash.a * 0.5) * lit, l.g);
		c = mix(c, texture(t_scree, tuv).rgb * lit, a.g);
		c = mix(c, texture(t_volcanic, tuv).rgb * lit, a.b);
		c = mix(c, texture(t_salt, tuv).rgb * lit, a.a);
		c = mix(c, texture(t_beach, tuv).rgb * lit, a.r);
		c = mix(c, texture(t_seabed, tuv).rgb * lit, l.b);
		COLOR = vec4(c, base.a * vcol.a);
	}
}
