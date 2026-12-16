// Planets on the flight map: lit from where the Sun really is (day side, night side and
// terminator), a thin glowing atmosphere on the day edge, and for gas giants cloud bands
// that drift at different speeds by latitude (zonal winds). The band idea follows
// "Cloud bands on a gas giant" (05_cloud_bands_on_a_gas_giant.glsl) from glsl-studies by
// Gökay Aydoğan, MIT licence — see docs/credits.md.
shader_type canvas_item;

uniform vec2 sun_dir = vec2(-1.0, 0.0);      // screen direction from the planet to the Sun
uniform vec4 atmo = vec4(0.4, 0.6, 1.0, 0.0); // rgb colour, a = strength
uniform float bands = 0.0;                    // 0 rocky, 1 gas giant
uniform float spin = 1.0;
uniform bool lit = true;

vec4 corners(vec2 p) {
	vec4 h = fract(dot(floor(p), vec2(0.1031, 0.11369)) + vec4(0.0, 0.1031, 0.11369, 0.21679));
	h = h * (h + 33.33);
	return fract(h * h) * 2.0 - 1.0;
}

float n(vec2 p) {
	vec4 v = corners(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 a = mix(v.xz, v.yw, f.x);
	return mix(a.x, a.y, f.y);
}

float fbm(vec2 p) {
	const mat2 R = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float a = 0.0;
	float w = 0.55;
	for (int i = 0; i < 3; i++) {
		a += w * n(p);
		p = R * p * 2.09 + 1.7;
		w *= 0.58;
	}
	return a;
}

void fragment() {
	vec2 d = (UV - 0.5) * 2.0;
	float r2 = dot(d, d);
	vec2 uv = UV;
	if (bands > 0.0 && r2 < 1.0) {
		float z = sqrt(1.0 - r2);
		float lat = asin(clamp(d.y, -1.0, 1.0));
		float lon = atan(d.x, z);
		// zonal winds: neighbouring bands run at different speeds, some backwards
		float jet = 0.7 * sin(lat * 13.0 + 1.3) + 0.3 * sin(lat * 29.0);
		float drift = TIME * 0.06 * spin * jet;
		vec2 q = vec2(lon * 2.5 - drift, lat * 16.0);
		float wx = fbm(q * 1.6 + vec2(0.0, TIME * 0.01)) - 0.1;
		float wy = fbm(q * 1.6 + vec2(4.7, 2.3));
		uv += vec2(wx * 0.022, wy * 0.004) * bands * z;
	}
	vec4 base = texture(TEXTURE, uv);
	if (lit) {
		float z = sqrt(max(0.0, 1.0 - r2));
		vec3 nrm = vec3(d.x, -d.y, z);
		vec3 L = normalize(vec3(sun_dir.x, -sun_dir.y, 0.6));
		float mu = dot(nrm, L);
		float light = 0.10 + 0.98 * smoothstep(-0.2, 0.55, mu);
		base.rgb *= light;
		float rim = pow(clamp(1.0 - z, 0.0, 1.0), 2.2) * smoothstep(-0.25, 0.5, mu);
		base.rgb += atmo.rgb * atmo.a * rim;
	}
	COLOR = base * COLOR;
}
