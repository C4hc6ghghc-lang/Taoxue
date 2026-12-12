"""blender -b -t 3 -P ArtSource/preview.py -- fdModel /tmp/fd.png 18 24"""
import bpy as B, numpy as np, json,sys,struct,math
from pathlib import Path
from mathutils import Vector
name,out,yaw,pitch=sys.argv[sys.argv.index('--')+1:][:4]
B.ops.wm.read_factory_settings(use_empty=True)
assets=Path(__file__).resolve().parents[1]/'Taoxue/Assets.xcassets'
pet=name=='Orange'
raw=(assets/(name+'.dataset')/(name+'.txm')).read_bytes()
i=8+struct.unpack_from('<I',raw,4)[0]
header=json.loads(raw[8:i])
def section(dtype,count):
    global i
    arr=np.frombuffer(raw,dtype,count,i)
    i+=arr.nbytes
    return arr
def add(obj):
    B.context.scene.collection.objects.link(obj);return obj
def linear(c):
    return np.power(np.clip(c,0,1),2.2)
for batch in header['parts']:
    key=batch['name'];kind=batch['material'];nv=batch['vertices']
    v=section('<f4',nv*12).reshape(-1,12);f=section('<u4',batch['indices']).reshape(-1,3)
    if batch['skin']:i+=nv*24
    if key in ['book','quill','happy','yawn','zzz','lids','heart']:continue
    mesh=B.data.meshes.new(key)
    pts=v[:,[0,2,1]]*[1,-1,1]
    mesh.from_pydata(pts.tolist(),[],f.tolist());mesh.update()
    colors=mesh.color_attributes.new(name='tint',type='FLOAT_COLOR',domain='POINT')
    colors.data.foreach_set('color',np.c_[linear(v[:,8:11]),v[:,11]].astype('f').ravel())
    mesh.polygons.foreach_set('use_smooth',np.ones(len(f),dtype='?'))
    mesh.normals_split_custom_set_from_vertices((v[:,[3,5,4]]*[1,-1,1]).tolist())
    obj=add(B.data.objects.new(key,mesh))
    m=B.data.materials.new(kind);m.use_nodes=True;mesh.materials.append(m)
    nodes=m.node_tree.nodes;link=m.node_tree.links.new
    attr=nodes.new('ShaderNodeAttribute');attr.attribute_name='tint'
    bs=nodes['Principled BSDF'];link(attr.outputs['Color'],bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value=.15 if kind in ['Eye','Ripple'] else .84
    tex=assets/(kind+'.imageset')/(kind+'.png')
    if tex.exists():
        uv=mesh.uv_layers.new()
        uv.data.foreach_set('uv',np.c_[v[:,6],1-v[:,7]][f.ravel()].astype('f').ravel())
        sam=nodes.new('ShaderNodeTexImage');sam.image=B.data.images.load(str(tex));sam.interpolation='Closest'
        if kind.endswith(('Title','Seal')):link(sam.outputs['Alpha'],bs.inputs['Alpha'])
        else:
            mult=nodes.new('ShaderNodeMixRGB');mult.blend_type='MULTIPLY';mult.inputs[0].default_value=1
            link(attr.outputs[0],mult.inputs[1]);link(sam.outputs[0],mult.inputs[2]);link(mult.outputs[0],bs.inputs['Base Color'])
    if kind=='Glow':
        link(attr.outputs['Color'],bs.inputs['Emission Color']);bs.inputs['Emission Strength'].default_value=.68
assert i==len(raw)
scene=B.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=int(__import__('os').getenv('SAMPLES', '10'));scene.cycles.use_denoising=False
scene.cycles.max_bounces=3
world=B.data.worlds.new('Sky');scene.world=world;world.use_nodes=True
bg=world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.71,.86,1,1);bg.inputs['Strength'].default_value=.84
sun=add(B.data.objects.new('Sun',B.data.lights.new('Sun','SUN')))
sun.data.energy=2.65;sun.data.angle=.115;sun.data.color=(1,.897,.735)
sun.rotation_euler=Vector((.5,.51,-1)).to_track_quat('-Z','Y').to_euler()
cam=add(B.data.objects.new('Lens',B.data.cameras.new('Lens')));scene.camera=cam
cam.data.type='ORTHO';cam.data.ortho_scale=3.85 if pet else 32.6
target=Vector((0,0,1.52 if pet else 2.22))
a=math.radians(float(yaw));b=math.radians(float(pitch))
cam.location=target+Vector((math.sin(a)*math.cos(b),-math.cos(a)*math.cos(b),math.sin(b)))*45
cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
scene.render.resolution_x=800 if pet else 1100;scene.render.resolution_y=800;scene.render.resolution_percentage=100
scene.view_settings.view_transform='Khronos PBR Neutral'
scene.render.filepath=out; B.ops.render.render(write_still=True)
