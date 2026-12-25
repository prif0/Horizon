import bpy as b, math as m, sys, os
from mathutils import Vector
from pathlib import Path
out=Path.cwd()/'work'/'render'
out.mkdir(parents=True, exist_ok=True)
op=b.ops
op.wm.read_factory_settings(use_empty=True)
s=b.context.scene
s.render.engine='CYCLES'
s.cycles.samples=7
s.cycles.use_denoising=True
s.render.film_transparent=True
s.render.image_settings.file_format='PNG'
s.render.image_settings.color_mode='RGBA'
s.render.image_settings.compression=95
s.render.resolution_percentage=100
s.render.resolution_x=512
s.render.resolution_y=512
s.view_settings.view_transform='AgX'
s.view_settings.look='AgX - Medium High Contrast'
s.world=b.data.worlds.new('Sky')
s.world.color=(.36,.4,.66)
op.object.camera_add(location=(0,0,15))
cam=b.context.object
s.camera=cam;cam.data.type='ORTHO'
def light(x,y,z,power,size,c):
    op.object.light_add(type='AREA',location=(x,y,z))
    o=b.context.object;o.data.energy=power;o.data.shape='DISK';o.data.size=size
    o.data.color=c;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
light(-3,5,5,650,4.5,(1,.92,.80))
light(4,2,1,390,3,(.58,.79,1))
light(1,-5,0,120,4,(.46,.36,1))
light(-4,1,-2,460,3,(1,.69,.36))
def mat(name,col,rough=.31):
    a=b.data.materials.new(name);a.use_nodes=True
    shader=next(n for n in a.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    shader.inputs['Base Color'].default_value=(*col,1)
    shader.inputs['Roughness'].default_value=rough
    shader.inputs['Coat Weight'].default_value=.21
    shader.inputs['Coat Roughness'].default_value=.24
    return a
pearl=mat('Pearl',(.89,.94,1),.26)
cloud=mat('Cirrus',(.79,.86,1),.45)
storm=mat('Raincloud',(.28,.38,.64),.37)
gold=mat('Mango',(1,.43,.009))
yellow=mat('Butter',(1,.68,.045))
ice=mat('Ice',(.17,.73,1))
blue=mat('Water',(.025,.31,1),.19)
def ball(x,y,z,r,a,stretch=(1,1,1)):
    op.mesh.primitive_uv_sphere_add(segments=32,ring_count=20,radius=r,location=(x,y,z))
    o=b.context.object;o.scale=stretch
    o.data.materials.append(a)
    for f in o.data.polygons:f.use_smooth=True
    return o
def merge(objects,v=.039,n=6):
    op.object.select_all(action='DESELECT')
    for o in objects:o.select_set(True)
    o=objects[0];b.context.view_layer.objects.active=o
    op.object.join();op.object.transform_apply(location=True,rotation=True,scale=True)
    o.data.remesh_voxel_size=v
    op.object.voxel_remesh()
    smooth=o.modifiers.new('Round','SMOOTH');smooth.factor=.83;smooth.iterations=n
    for f in o.data.polygons:f.use_smooth=True
    return o
def capsule(x,y,z,angle,length,r,a):
    o=ball(x,y,z,r,a,(1,length/r,1));o.rotation_euler.z=angle
    return o
def stroke(pts,r=.316):
    objects=[]
    for a,c in zip(pts,pts[1:]):
        a=Vector(a);c=Vector(c)
        n=max(1,m.ceil((a-c).length/.105))
        for i in range(n):
            x,y=a.lerp(c,i/n);objects.append(ball(x,y,0,r,pearl,(1,1,1.16)))
    objects.append(ball(*pts[-1],0,r,pearl,(1,1,1.16)))
    return objects
def ring(x,y,w,h,t0=0,t1=360):
    return [(x+w*m.cos(m.radians(t)), y+h*m.sin(m.radians(t))) for t in range(t0,t1+1,5)]
def digit(name):
    paths={
    '0':[ring(0,0,.59,1.04)],
    '1':[[(-.38,.71),(.1,1.02),(.1,-1.02)]],
    '2':[[(-.53,.67),(-.42,.86),(-.2,1),(.08,1.025),(.37,.94),(.55,.72),(.55,.46),(.45,.24),(-.53,-.82),(-.54,-1),(.58,-1)]],
    '3':[[(-.49,.83),(-.28,.99),(.03,1.04),(.36,.96),(.54,.72),(.52,.43),(.31,.17),(-.05,.04),(.31,-.04),(.54,-.23),(.59,-.5),(.49,-.82),(.25,-.98),(-.08,-1.04),(-.35,-.96),(-.56,-.79)]],
    '4':[[(-.02,1.02),(-.68,-.35),(.66,-.35)],[(.36,.5),(.36,-1.02)]],
    '5':[[(.49,1),(-.43,1),(-.5,.09),(-.05,.19),(.27,.13),(.5,-.04),(.59,-.36),(.52,-.73),(.26,-.97),(-.11,-1.04),(-.39,-.96),(-.54,-.83)]],
    '6':[ring(0,-.43,.57,.6),[(-.57,-.4),(-.52,.11),(-.33,.5),(-.04,.84),(.28,1.03)]],
    '7':[[(-.57,1.02),(.59,1.02),(-.23,-1.02)]],
    '8':[ring(0,.51,.51,.53),ring(0,-.49,.58,.55)],
    '9':[ring(0,.43,.57,.6),[(.57,.4),(.52,-.11),(.33,-.5),(.04,-.84),(-.28,-1.03)]],
    'minus':[[(-.43,0),(.43,0)]],
    'degree':[ring(0,0,.42,.42)]}
    o=merge([ob for p in paths[name] for ob in stroke(p,.179 if name=='degree' else .313)],.030,9)
    o.rotation_euler=(.10,-.10,0)
    cam.data.ortho_scale=2.87
    s.render.resolution_x=300 if name=='1' else 354
    s.render.resolution_y=480
def sun(x,y,z,r):
    ball(x,y,z,r,gold)
    for i in range(12):
        a=i*m.pi/6
        capsule(x-m.sin(a)*1.52*r,y+m.cos(a)*1.52*r,z,a,r*.29,r*.125,yellow)
def puff(y,a):
    return merge([ball(x,y+dy,z,r,a) for x,dy,z,r in [(-1.12,-.09,0,.61),(-.47,.24,-.05,.89),(.49,.14,-.04,.76),(1.14,-.15,0,.58),(.04,-.2,.3,.71),(-.7,-.27,.22,.50),(.75,-.28,.22,.51)]],.038,16)
def spark(x,y,z,r,a=yellow):
    for i in range(2):capsule(x,y,z,i*m.pi/2,r*(1-.23*i),r*.24,a)
def moon(x,y,z,r):
    pieces=[]
    for i in range(45):
        t=i/44; ang=m.radians(95+t*245)
        pieces.append(ball(x+m.cos(ang)*r*.85,y+m.sin(ang)*r*.85,z,r*(.066+.405*m.sin(m.pi*t)**.9),yellow))
    merge(pieces,.029,7)
    spark(x+.6*r,y+.48*r,z,.43*r)
    spark(x+.13*r,y-.15*r,z,.18*r,pearl)
def bolt():
    verts=[(-.18,.15),(.57,.15),(.05,-.69),(.60,-.69),(-.32,-1.87),(-.12,-1.02),(-.65,-1.02)]
    mesh=b.data.meshes.new("Bolt")
    mesh.from_pydata([(x,y,.69) for x,y in verts],[],[list(reversed(range(len(verts))))])
    o=b.data.objects.new("Bolt",mesh);s.collection.objects.link(o);o.data.materials.append(yellow)
    mod=o.modifiers.new('depth','SOLIDIFY');mod.thickness=.31
    mod=o.modifiers.new('edge','BEVEL');mod.width=.074;mod.segments=6
    o.modifiers.new('smooth','WEIGHTED_NORMAL')
def weather(name):
    cam.data.ortho_scale=4.02
    if name=='sun':sun(0,0,0,1.04)
    if name=='moon':moon(.12,.11,0,1.31)
    if name=='cloud':puff(-.10,cloud)
    if name=='suncloud':sun(.71,.78,-1.50,.65);puff(-.64,cloud)
    if name=='mooncloud':moon(.68,.83,-1.46,.78);puff(-.64,cloud)
    if name in ('rain','thunder','snow','fog'):
        puff(.57,storm if name in ('rain','thunder') else cloud)
        if name=='rain':
            for i in range(5):
                capsule((i-2)*.53,-.97-(i%2)*.40,.23,-.39,.45,.13,ice if i%2 else blue)
        if name=='thunder':
            bolt()
            for x in [-1,1]:capsule(x,-.91,.23,-.39,.42,.12,ice)
        if name=='snow':
            for x,y in [(-1,-.89),(0,-1.32),(1,-.89)]:
                for i in range(3):capsule(x,y,.23,i*m.pi/3,.43,.095,ice)
        if name=='fog':
            for i in range(3):capsule(-.24+(i%2)*.51,-.7-i*.42,.1,m.pi/2,1.25-i*.15,.14,cloud)
names=sys.argv[sys.argv.index('--')+1:] or ['rain','sun','moon','suncloud','mooncloud','cloud','thunder','fog','snow',*'0123456789','minus','degree']
for name in names:
    for o in list(s.objects):
        if o.type=='MESH':b.data.objects.remove(o,do_unlink=True)
    s.render.resolution_x=s.render.resolution_y=512
    if len(name)==1 or name in ('degree','minus'):digit(name)
    else:weather(name)
    s.render.filepath=str(out/(name+'.png'))
    op.render.render(write_still=True)
    print('Completed '+name,flush=True)
