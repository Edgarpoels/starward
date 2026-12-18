// Teleport build: hide the figure above the build line (screen V from the top of its little viewport).
shader_type canvas_item;
uniform float cut_v = -1.0;   // pixels with SCREEN_UV.y below this are not drawn yet; -1 = whole figure

void fragment() {
	if (SCREEN_UV.y < cut_v) {
		discard;
	}
}
