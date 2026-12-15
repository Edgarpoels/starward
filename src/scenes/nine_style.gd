extends StyleBox
## Nine-slice StyleBox drawn from a high-resolution texture at any scale, so painted
## console parts stay sharp at 1280x720 inside the 640x360 canvas.

var tex: Texture2D
var margin := PackedFloat32Array([40, 40, 40, 40])   # left, top, right, bottom in texture pixels
var px_scale := 0.1                                  # canvas units per texture pixel
var modulate := Color.WHITE

static func make(path: String, m: Array, s: float, content: Array = [6, 3, 6, 3], mod: Color = Color.WHITE) -> StyleBox:
	var st = load("res://src/scenes/nine_style.gd").new()
	st.tex = load(path)
	st.margin = PackedFloat32Array(m)
	st.px_scale = s
	st.modulate = mod
	st.content_margin_left = content[0]
	st.content_margin_top = content[1]
	st.content_margin_right = content[2]
	st.content_margin_bottom = content[3]
	return st

func _draw(ci: RID, rect: Rect2) -> void:
	if tex == null:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var l := margin[0]; var t := margin[1]; var r := margin[2]; var b := margin[3]
	# destination border sizes, never more than half the rect
	var dl := minf(l * px_scale, rect.size.x * 0.5)
	var dr := minf(r * px_scale, rect.size.x * 0.5)
	var dt := minf(t * px_scale, rect.size.y * 0.5)
	var db := minf(b * px_scale, rect.size.y * 0.5)
	var sx := [0.0, l, tw - r, tw]
	var sy := [0.0, t, th - b, th]
	var dx := [rect.position.x, rect.position.x + dl, rect.end.x - dr, rect.end.x]
	var dy := [rect.position.y, rect.position.y + dt, rect.end.y - db, rect.end.y]
	for j in 3:
		for i in 3:
			var dst := Rect2(dx[i], dy[j], dx[i + 1] - dx[i], dy[j + 1] - dy[j])
			var src := Rect2(sx[i], sy[j], sx[i + 1] - sx[i], sy[j + 1] - sy[j])
			if dst.size.x > 0.01 and dst.size.y > 0.01:
				RenderingServer.canvas_item_add_texture_rect_region(ci, dst, tex.get_rid(), src, modulate)
