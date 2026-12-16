// The Sun on the flight map: boiling convection cells, limb darkening and a slow shimmer.
// The cell and flow method follows "Solar granulation" (01_solar_granulation.glsl) from
// glsl-studies by Gökay Aydoğan, MIT licence — see docs/credits.md. Reworked for a whole
// disc in a Godot canvas shader.
shader_type canvas_item;

uniform float cells = 24.0;      // how many cells across the disc
uniform float speed = 0.22;     // turns of the boiling cycle a second

vec3 rnd(vec2 p) {
	uvec3 v = uvec3(ivec3(ivec2(floor(p)).xyx)) * uvec3(1580030173u, 2747636419u, 3266489917u);
	v += v.yzx + v.zxy * 13u;
	v = (v ^ (v >> 16u)) * 2246822519u;
	return vec3(v ^ (v >> 13u)) * (2.0 / 4294967296.0) - 1.0;
}

vec3 wind(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rnd(i), rnd(i + vec2(1.0, 0.0)), f.x), mix(rnd(i + vec2(0.0, 1.0)), rnd(i + 1.0), f.x), f.y);
}

// overlapping upflows: x = how much one cell wins (cell centre), z = heat
vec3 convection(vec2 p, vec2 t) {
	vec2 i = floor(p);
	vec2 f = p - i;
	float sum = 0.0;
	float sq = 0.0;
	float heat = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 b = vec2(float(x), float(y));
			vec3 s = rnd(i + b);
			vec2 phase = 1.0 - abs(fract(s.zz * 0.5 + vec2(0.0, 0.25)) * 4.0 - 2.0);
			float age = dot(t, phase * (2.0 - abs(phase)));
			vec2 q = f - b - 0.5 - 0.34 * s.xy - 0.062 * age * s.yx;
			float d = dot(q, q) - 0.175 * age - 0.10 * s.x;
			float w = exp2(-12.0 * d) * (1.0 - smoothstep(0.93, 1.2, dot(q, q)));
			sum += w;
			sq += w * w;
			heat += w * (age * 0.42 + s.y * 0.4);
		}
	}
	sum = max(sum, 1e-8);
	return vec3(sq / (sum * sum), -0.1 * log2(sum), heat / sum);
}

vec3 film(vec3 x) {
	return x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec2 d = (UV - 0.5) * 2.0 / 0.9;       // disc fills 90% of the sprite; the rest is corona
	float r2 = dot(d, d);
	if (r2 < 1.0) {
		float z = sqrt(1.0 - r2);
		float a = 6.2831853 * fract(TIME * speed);
		vec2 t = vec2(cos(a), sin(a));
		// cells squeeze towards the edge, as on a ball
		vec2 p = d / (0.3 + 0.7 * z) * cells + vec2(TIME * 0.05, 0.0);
		const mat2 R = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
		vec3 l = wind(0.24 * (R * p) + 0.13 * t);
		vec3 w = wind(0.94 * p + 0.15 * t.yx + 0.48 * l.xy);
		vec3 h = wind(2.55 * (R * p) + 0.5 * w.xy + 0.19 * t);
		vec2 flow = 0.54 * l.xy + 0.245 * w.xy + 0.095 * h.xy;
		vec3 c = convection(R * (p + flow) + 12.0, t);
		float lane = smoothstep(0.425, 1.03, c.x + 0.05 * h.x);
		float temp = 0.38 * l.z + 0.33 * w.z + 0.28 * h.z;
		float up = lane * (0.98 + c.z * 0.4 - 0.43 * c.y) + 0.46 * temp;
		float surface = 0.32 + up + 0.025 + 0.09 * temp;
		float limb = 0.35 + 0.65 * pow(z, 0.55);          // the edge looks darker and redder
		surface = mix(1.0, surface, 0.45);                // fine, soft granules, not big cells
		float power = exp2(2.2 * surface - 2.35) * limb;
		vec3 col = film(max(power, 0.0) * vec3(2.46, 0.86, 0.28));
		col += vec3(0.25, 0.12, 0.02) * (1.0 - z) * (1.0 - z);
		float edge = 1.0 - smoothstep(0.96, 1.0, r2);
		vec4 glow = vec4(1.0, 0.62, 0.22, 0.85);
		COLOR = mix(glow, vec4(min(col, vec3(1.0)), 1.0), edge) * COLOR;
	} else {
		// corona: soft light that flickers a little
		float r = sqrt(r2);
		float a = atan(d.y, d.x);
		float flick = 0.8 + 0.2 * sin(a * 7.0 + TIME * 0.7) * sin(a * 3.0 - TIME * 0.4);
		float k = exp(-(r - 1.0) * 9.0) * flick * (1.0 - smoothstep(1.05, 1.11, r));
		COLOR = vec4(1.0, 0.62, 0.22, 0.85 * k) * COLOR;
	}
}
