import bpy,glob,os
os.makedirs('ph/g',exist_ok=True)
for f in glob.glob('ph/m/*/*.gltf'):
    k=os.path.basename(f)[:-5]
    bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=f)
    for o in bpy.data.objects:
        if o.type=='MESH' and len(o.data.polygons)>14000:
            m=o.modifiers.new('d','DECIMATE');m.ratio=14000/len(o.data.polygons)
    bpy.ops.export_scene.gltf(filepath='ph/g/%s.glb'%k,export_format='GLB',export_apply=True)
