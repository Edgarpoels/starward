// HD-2D diorama look for the close-combat ships: a sharp band across the middle, a soft blur
// growing towards the top and bottom edges (tilt-shift), and a gentle vignette.
shader_type canvas_item;

uniform float strength = 2.0;     // blur radius at the edges, in source pixels
uniform float band = 0.3;         // half-height of the sharp band (0..0.5 of the picture)
uniform float vignette = 0.18;
uniform bool hq = true;           // false on phones and the web: one ring of taps instead of two

void fragment() {
	float d = abs(UV.y - 0.5);
	float k = smoothstep(band, 0.5, d);
	vec4 c = texture(TEXTURE, UV);
	if (k > 0.01) {
		vec2 px = TEXTURE_PIXEL_SIZE * strength * k;
		vec4 acc = c * 0.2;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 o = vec2(cos(a), sin(a)) * px;
			if (hq) {
				acc += texture(TEXTURE, UV + o) * 0.06 + texture(TEXTURE, UV + o * 2.0) * 0.04;
			} else {
				acc += texture(TEXTURE, UV + o * 1.5) * 0.1;
			}
		}
		c = acc;
	}
	float v = 1.0 - vignette * smoothstep(0.35, 0.8, length((UV - 0.5) * vec2(1.0, 0.8)));
	COLOR = vec4(c.rgb * v, c.a) * COLOR.a;
}
