// HD-2D crew sprite: one cell of an 8-direction pixel sheet on an upright quad that turns
// round the vertical axis to face the camera. Nearest pixels, a 1 px outline, lit by the room.
// Indexed sheets (art/crew_px) keep part*16 + 2 + shade*4 in red and take their colours from `pal`
// (a 4 x 16 palette: x = shade, y = part), so one sheet dresses every crew member.
// Full-colour sheets (the owner's Gemini art in art/crew_sheets) are drawn as they are.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D sheet_idx : filter_nearest, repeat_disable;
uniform sampler2D sheet_col : source_color, filter_nearest, repeat_disable;
uniform sampler2D pal : source_color, filter_nearest, repeat_disable;
uniform bool indexed = true;
uniform ivec2 cell = ivec2(48, 56);
uniform ivec2 frame = ivec2(0, 0);      // column, row
uniform vec4 outline : source_color = vec4(0.04, 0.06, 0.1, 1.0);
uniform float flash = 0.0;              // hit flash 0..1 (white)
uniform float beam = 1.0;               // teleport: shows from the feet up to this share
uniform float feet_v = 0.893;           // feet line in the cell (0 top .. 1 bottom)
uniform float fig_v = 0.75;             // figure height as a share of the cell
uniform float y_stretch = 1.0;          // makes up for the camera looking down on an upright quad
uniform bool hide_gear = false;         // no gun drawn (fists, tools)
uniform float lift = 0.0;               // extra brightness (selected)
uniform vec3 tint : source_color = vec3(1.0);   // the room's light: warm or cool, dim without power, orange in a fire

void vertex() {
	VERTEX.y *= y_stretch;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
		vec4(0.0, 1.0, 0.0, 0.0),
		vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

vec4 texel(ivec2 p) {
	ivec2 lo = frame * cell;
	if (p.x < 0 || p.y < 0 || p.x >= cell.x || p.y >= cell.y) {
		return vec4(0.0);
	}
	if (indexed) {
		vec4 s = texelFetch(sheet_idx, lo + p, 0);
		if (s.a < 0.5) {
			return vec4(0.0);
		}
		int id = int(s.r * 255.0 + 0.5);     // part * 16 + 2 + shade * 4 (the margins absorb small drift)
		int part = id / 16;
		int shade = (id - part * 16) / 4;
		if (hide_gear && (part == 6 || part == 10)) {
			return vec4(0.0);
		}
		vec4 c = texelFetch(pal, ivec2(clamp(shade, 0, 3), part), 0);
		c.a = part == 10 ? 2.0 : 1.0;      // 2 marks the muzzle flash (it glows)
		return c;
	}
	vec4 c = texelFetch(sheet_col, lo + p, 0);
	return c.a < 0.5 ? vec4(0.0) : vec4(c.rgb, 1.0);
}

void fragment() {
	ivec2 p = ivec2(floor(UV * vec2(cell)));
	vec4 c = texel(p);
	bool edge = false;
	if (c.a < 0.5) {
		// outline: an empty pixel next to the figure
		if (texel(p + ivec2(1, 0)).a > 0.5 || texel(p - ivec2(1, 0)).a > 0.5 || texel(p + ivec2(0, 1)).a > 0.5 || texel(p - ivec2(0, 1)).a > 0.5) {
			c = vec4(outline.rgb, 1.0);
			edge = true;
		} else {
			discard;
		}
	}
	// teleport: nothing above the build line yet, and the line itself glows
	float h = (feet_v - UV.y) / fig_v;
	if (beam < 0.999 && h > beam) {
		discard;
	}
	vec3 col = c.rgb;
	if (!edge) {
		col *= tint;
	}
	if (c.a > 1.5) {
		col = c.rgb * 1.6;                 // muzzle flash: bright enough to bloom
	}
	if (beam < 0.999 && h > beam - 0.04) {
		col += vec3(0.5, 0.9, 1.0);
	}
	col = mix(col, vec3(1.0), flash * 0.85);
	col *= 1.0 + lift;
	ALBEDO = col;
}
