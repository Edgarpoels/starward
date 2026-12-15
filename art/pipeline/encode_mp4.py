"""Encode a PNG frame folder to MP4 with Blender's FFmpeg.
blender -b -P encode_mp4.py -- <frames_dir> <out.mp4> [fps]"""
import bpy, sys, os, glob
a = sys.argv[sys.argv.index("--") + 1:]
frames = sorted(glob.glob(os.path.join(a[0], "*.png")))
fps = int(a[2]) if len(a) > 2 else 30
sc = bpy.context.scene
sc.sequence_editor_create()
seq = sc.sequence_editor.strips if hasattr(sc.sequence_editor, "strips") else sc.sequence_editor.sequences
s = seq.new_image("f", frames[0], 1, 1)
for f in frames[1:]:
    s.elements.append(os.path.basename(f))
sc.frame_start, sc.frame_end = 1, len(frames)
w, h = s.elements[0].orig_width or 1280, s.elements[0].orig_height or 720
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1280, 720, 100
sc.render.fps = fps
if hasattr(sc.render.image_settings, "media_type"):
    sc.render.image_settings.media_type = "VIDEO"
sc.render.image_settings.file_format = "FFMPEG"
sc.render.ffmpeg.format = "MPEG4"
sc.render.ffmpeg.codec = "H264"
sc.render.ffmpeg.constant_rate_factor = "HIGH"
sc.render.filepath = a[1]
bpy.ops.render.render(animation=True)
print("ENCODED", a[1], len(frames))
