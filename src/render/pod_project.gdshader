shader_type spatial;
// The lander pod's body: each of the six painted views on LANDER-TEX (Gemini) is laid
// straight onto the faces that look its way, so the bevels and corner panels wear the
// chamfers painted at the edge of each view. Coordinates are the body mesh's own,
// centred on the body: x to the right, y up, z out of the front (the hatch).

uniform sampler2D front_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D back_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D right_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D left_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D top_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bottom_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float hw = 4.5;     // half width (x and z)
uniform float hh = 3.5;     // half height

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 a = abs(ln);
	float u = (lp.x + hw) / (2.0 * hw);
	float w = (lp.z + hw) / (2.0 * hw);
	float v = (hh - lp.y) / (2.0 * hh);
	vec3 c;
	if (a.y * 0.8 > max(a.x, a.z)) {          // the bevels go to the side views, which paint them
		c = ln.y > 0.0 ? texture(top_tex, vec2(u, w)).rgb : texture(bottom_tex, vec2(u, 1.0 - w)).rgb;
	} else if (a.z >= a.x) {
		c = ln.z > 0.0 ? texture(front_tex, vec2(u, v)).rgb : texture(back_tex, vec2(1.0 - u, v)).rgb;
	} else {
		c = ln.x > 0.0 ? texture(right_tex, vec2(1.0 - w, v)).rgb : texture(left_tex, vec2(w, v)).rgb;
	}
	ALBEDO = c * 0.8;            // painted with its own light: keep the bay lamps from bleaching it
	ROUGHNESS = 0.88;
	METALLIC = 0.05;
	SPECULAR = 0.25;
}
