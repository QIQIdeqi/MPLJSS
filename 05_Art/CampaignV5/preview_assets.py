"""Blender 4.x CPU contact-sheet source; ex: blender -b -t 4 -P preview_assets.py -- GLB_DIR PNG_DIR"""
import bpy,sys,math
from pathlib import Path
from mathutils import Vector
src,out=map(Path,sys.argv[sys.argv.index('--')+1:]);out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=8;s.cycles.use_denoising=False
s.render.resolution_x=300;s.render.resolution_y=260;s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG';s.render.film_transparent=True;s.view_settings.view_transform='Standard'
s.world=bpy.data.worlds.new('neutral_sky');s.world.use_nodes=True;s.world.node_tree.nodes['Background'].inputs[0].default_value=(.76,.80,.88,1);s.world.node_tree.nodes['Background'].inputs[1].default_value=.8
bpy.ops.object.light_add(type='AREA',location=(-3,-4,6));l=bpy.context.object;l.data.energy=450;l.data.shape='DISK';l.data.size=3;l.rotation_euler=(-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add();cam=bpy.context.object;cam.data.type='ORTHO';s.camera=cam
for f in sorted(src.glob('*/*.glb')):
    bpy.ops.import_scene.gltf(filepath=str(f));objs=list(bpy.context.selected_objects)
    verts=[o.matrix_world@Vector(c) for o in objs if o.type=='MESH' for c in o.bound_box]
    assert verts
    lo=Vector([min(v[i] for v in verts) for i in range(3)]);hi=Vector([max(v[i] for v in verts) for i in range(3)])
    center=(lo+hi)*.5
    cam.location=center+Vector((3.7,-7,4.2));cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler()
    ex=(hi-lo);cam.data.ortho_scale=max(ex.x*1.25+ex.y*.50,ex.z*1.35+ex.y*.58)
    s.render.filepath=str(out/(f.parent.name+'-'+f.stem+'.png'));bpy.ops.render.render(write_still=True)
    for o in objs:bpy.data.objects.remove(o,do_unlink=True)
print('ALL_GLB_RENDERED',len(list(out.glob('*.png'))))
