shader_type spatial;
// The hangar ship's hull: the painted top-down art (art/gemini/ship/ship-topdown.png) is laid
// straight down onto every upward-facing surface, so the 3D model wears the same paint as the
// ship the player flies. Side walls get plain plating instead.

uniform sampler2D top_tex : source_color, filter_linear_mipmap;
uniform sampler2D panel_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 ship_origin;          // the ship node's world position and scale (set from GDScript after the build)
uniform float ship_scale = 1.0;
uniform vec4 rect;                 // x: ship x at the image's top edge (the nose), y: ship z at its left edge, z: width (m), w: length (m)
uniform sampler2D bot_tex : source_color, filter_linear_mipmap;   // the underside (BP-LANDER poster), on downward faces
uniform vec4 bot_rect;             // as rect, for bot_tex
uniform float has_bot = 0.0;
uniform vec3 side_col = vec3(0.78, 0.79, 0.77);
uniform float panel_scale = 0.16;

varying vec3 sp;
varying vec3 sn;

void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	sp = (w.xyz - ship_origin) / ship_scale;
	sn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = vec2((sp.z - rect.y) / rect.z, (rect.x - sp.x) / rect.w);
	vec4 t = texture(top_tex, uv);
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float up = smoothstep(0.3, 0.7, sn.y) * t.a * inside;
	vec3 b = pow(abs(sn), vec3(4.0));
	b /= (b.x + b.y + b.z);
	vec3 pnl = texture(panel_tex, sp.zy * panel_scale).rgb * b.x
		+ texture(panel_tex, sp.xz * panel_scale).rgb * b.y
		+ texture(panel_tex, sp.xy * panel_scale).rgb * b.z;
	vec3 side = side_col * mix(vec3(1.0), pnl, 0.35);
	vec3 art = t.rgb * 0.82;
	art = mix(vec3(dot(art, vec3(0.3, 0.59, 0.11))), art, 1.6);     // keep the green band green under the bay lights
	vec2 buv = vec2((sp.z - bot_rect.y) / bot_rect.z, (bot_rect.x - sp.x) / bot_rect.w);
	float binside = step(0.0, buv.x) * step(buv.x, 1.0) * step(0.0, buv.y) * step(buv.y, 1.0);
	float down = smoothstep(0.3, 0.7, -sn.y) * binside * has_bot;
	vec3 bart = texture(bot_tex, buv).rgb * 0.8;
	ALBEDO = mix(mix(side, art, up), bart, down);
	ROUGHNESS = 0.62;
	METALLIC = 0.1;
	SPECULAR = 0.3;
}
