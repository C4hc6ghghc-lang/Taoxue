"""Sculpt, paint and bind Xiaoju. Smooth distance fields weld the coat across joints."""
from mesh import *
from skimage.measure import marching_cubes
from scipy.interpolate import CubicSpline
M=Model()
def joint(key,parent,p):
    M.bones.append(dict(name=key,parent=parent,position=list(p)))
joint('root','',(0,0,0))
joint('hip','root',(0,.58,-.15))
joint('spine','hip',(0,.85,-.04))
joint('neck','spine',(0,1.44,.13))
joint('head','neck',(0,1.88,.17))
for d,s in [(-1,'L'),(1,'R')]:
    joint('ear'+s,'head',(d*.59,2.57,.13))
    joint('arm'+s,'spine',(.35*d,1.15,.28))
    joint('elbow'+s,'arm'+s,(.35*d,.66,.415))
    joint('paw'+s,'elbow'+s,(.33*d,.25,.59))
    joint('thigh'+s,'hip',(.47*d,.6,-.24))
    joint('ankle'+s,'thigh'+s,(.58*d,.22,.004))
tail=np.array([[.12,.46,-.62],[.5,.35,-.86],[.93,.29,-.8],[1.22,.39,-.53],[1.34,.68,-.35],[1.31,.98,-.22],[1.17,1.21,-.15],[1.14,1.43,-.12],[1.23,1.6,-.06]])
for i,pt in enumerate(tail):joint('tail'+str(i),'hip' if not i else 'tail'+str(i-1),pt)
def weld(a,b,k):
    return np.minimum(a,b)-np.maximum(k-abs(a-b),0)**2/(4*k)
def E(x,y,z,a,b,c,rx,ry,rz):
    return (np.sqrt(((x-a)/rx)**2+((y-b)/ry)**2+((z-c)/rz)**2)-1)*min(rx,ry,rz)
def segment(x,y,z,a,b,r1,r2):
    axis=np.array(b)-a
    u=np.clip(((x-a[0])*axis[0]+(y-a[1])*axis[1]+(z-a[2])*axis[2])/np.dot(axis,axis),0,1)
    return np.sqrt((x-a[0]-axis[0]*u)**2+(y-a[1]-axis[1]*u)**2+(z-a[2]-axis[2]*u)**2)-r1-u*(r2-r1)
def fields(x,y,z):
    u=np.abs(x)
    face=E(x,y,z,0,2.11,.18,.915,.79,.763)
    face=weld(face,E(u,y,z,.39,1.885,.355,.55,.45,.54),.158)
    face=weld(face,E(u,y,z,.13,1.856,.838,.196,.149,.153),.076)
    ear=segment(u,y,z*1.63,(.57,2.49,.20),(.817,3.065,.109),.342,.073)
    face=weld(face,ear,.115)
    chest=weld(E(x,y,z,0,.83,-.108,.647,.77,.677),E(x,y,z,0,1.16,.07,.54,.55,.524),.22)
    rear=weld(E(u,y,z,.51,.49,-.26,.295,.431,.471),E(u,y,z,.587,.178,.008,.219,.162,.339),.071)
    arm=segment(u,y,z,(.367,1.121,.322),(.331,.268,.562),.187,.151)
    arm=weld(arm,E(u,y,z,.338,.181,.648,.204,.153,.239),.082)
    return [chest,face,rear,arm]
def surface(sdf,lo,h):
    v,f,n,_=marching_cubes(sdf,0,spacing=(h,h,h))
    # Positive on outside. Outward normals and front winding must agree.
    n=-n
    a,b,c=v[f].transpose(1,0,2)
    if np.mean((np.cross(b-a,c-a)*n[f[:,0]]).sum(axis=1))<0:f=f[:,::-1]
    return (v+lo).astype('f'),f,n
def bind(values):
    weights=np.stack([values.get(b['name'],np.zeros(len(next(iter(values.values()))))) for b in M.bones],axis=1)
    ids=np.argsort(-weights,axis=1)[:,:4];w=np.take_along_axis(weights,ids,axis=1)
    return ids,w/w.sum(axis=1,keepdims=True)
def blend(v):return np.clip(v,0,1)
def paint(c,target,w):
    return c+(np.array(rgb(target))-c)*blend(w)[:,None]
h=.028
lo=np.array([-1.12,-.112,-1.08])
x,y,z=np.ogrid[-1.12:1.135:h,-.112:3.22:h,-1.08:1.14:h]
x,y,z=[a.astype('f') for a in (x,y,z)]
c,b,r,a=fields(x,y,z)
v,f,n=surface(weld(weld(weld(c,r,.127),a,.07),b,.139),lo,h)
x,y,z=v.T;u=np.abs(x)
c,b,r,a=fields(x,y,z)
mix=np.exp(-np.stack([c,b,r,a],axis=1)*34)
chest,head,rear,arm=(mix/mix.sum(axis=1,keepdims=True)).T
ear=blend((y-2.51)*3.45)*blend((u-.339)*4.8)
w={'hip':chest*blend(1.5-y*1.31),'spine':chest*blend(y*1.31-.5),'head':head*(1-ear)*blend((y-1.32)*4.0),'neck':head*blend((1.57-y)*4)}
for d,s in [(-1,'L'),(1,'R')]:
    side=(x*d>=0).astype('f')
    w['ear'+s]=side*head*ear
    w['thigh'+s]=side*rear*blend((y-.19)*4.3)
    w['ankle'+s]=side*rear*blend(1-(y-.19)*4.3)
    w['arm'+s]=arm*side*blend((y-.51)*3.34)
    w['paw'+s]=arm*side*blend((.39-y)*5.4)
    w['elbow'+s]=arm*side-w['arm'+s]-w['paw'+s]
# Tabby stripes follow the forehead and flank, fading at the tips.
coat=np.tile(rgb(0xffa538),(len(v),1))
coat=paint(coat,0xe67b1e,blend(.32-z)*.57)
for j in range(3):
    stop=[2.37,2.46,2.57][j]
    mid=[0,.195,.404][j]*(1+(y-2.45)*.51)
    stripe=np.abs(u-mid+.017*np.sin(y*12)*j)
    coat=paint(coat,0xbe4b19,head*blend((y-stop)*15)*blend((.09-stripe)*37))
for j in range(3):
    path=1.786+j*.205+.14*(u-.65)
    coat=paint(coat,0xc44d1a,head*blend((u-.59)*7)*blend((.077-abs(y-path))*35))
for j in range(3):
    coat=paint(coat,0xc65423,(chest+rear)*blend((u-.29)*6)*blend((.095-abs(y-.46-j*.29+.09*np.sin(z*6)))*30))
pink=blend((y-2.569)*22)*blend((z-.13)*17)*blend((.142-np.abs(u-.556-(y-2.5)*.473)-(y-2.77)*.19)*38)
coat=paint(coat,0xff9282,pink)
cream=0xfff1d1
coat=paint(coat,cream,head*blend((z-.02)*4)*blend((1.98-y-.31*u+.041*np.cos(13*x))*20))
coat=paint(coat,cream,chest*blend((z-.132)*5)*blend((.39-u)*14))
coat=paint(coat,cream,(rear+arm)*blend((.349-y)*19))
coat=paint(coat,0xff9091,head*blend(1-((u-.53)/.16)**2-((y-1.875)/.082)**2)*blend(z*4))
# Soft root occlusion, quantised guard-hair bands, and fine coat grain.
grain=np.random.default_rng(2).uniform(.959,1.033,(len(v),1))
coat=coat*grain*(.86+.14*blend(y*3)-.19*chest*blend((y-1.09)*5))[:,None]
M.group='coat'
M.add(v,f,coat,'Fleece',uv=np.stack([x+z*.28,y*.58],1),n=n,weights=bind(w))
# A curved ring sweep creates a tapered, independently weighted nine-joint tail.
spl=CubicSpline(np.arange(len(tail)),tail)
verts=[];norm=[];faces=[];colors=[];params=[]
for j,t in enumerate(np.linspace(0,8.54,72)):
    axis=unit(spl(t,1));right=unit(np.cross(axis,[0,0,1]));up=np.cross(axis,right)
    radius=(.138+.055*min(1,t/4))*sqrt(max(.0001,1-max(0,(t-7.9)/.64)**2))
    for k in range(16):
        a=k*pi/8;direction=cos(a)*right+sin(a)*up
        verts.append(spl(t)+radius*direction);norm.append(direction);params.append(t)
        colors.append(rgb(cream if t>7.02 else (0xd35618 if cos(t*4)<-.1 else 0xffaa38)))
        l=(k+1)%16
        if j:faces.extend([(j*16-16+k,j*16-16+l,j*16+k),(j*16-16+l,j*16+l,j*16+k)])
M.add(verts,faces,colors,'Fleece',n=norm,weights=bind({'tail'+str(i):np.exp(-((np.array(params)-i)*1.35)**2) for i in range(9)}))
ball=M.ball;tube=M.tube
def curve(points,r,c):
    a=CubicSpline(np.linspace(0,1,len(points)),points)(np.linspace(0,1,15))
    for p,q in zip(a[:-1],a[1:]):tube(p,q,r,c,n=6)
brown=0x522411
for d,s in [(-1,'L'),(1,'R')]:
    M.group='eyes'
    ball(.37*d,2.078,.884,.157,.185,.075,0x401b10,24,'Eye')
    ball(.37*d,2.067,.906,.139,.164,.072,0x9c4e19,24,'Eye')
    ball(.37*d,2.1,.936,.108,.135,.059,0x2a1920,24,'Eye')
    ball(.37*d-.047,2.159,.995,.044,.045,.016,0xfffcf6,12,'Glow')
    ball(.37*d+.05,2.031,.987,.019,.019,.008,0xffe8b6,10,'Glow')
    M.group='face'
    ball(d*.356,2.35,.854,.074,.029,.022,0xffe3a8,12,tilt=d*.15)
    for j in range(3):
        curve([(d*.618,1.878-j*.038,.818),(d*.854,1.872-j*.059,.769),(d*1.05,1.966-j*.124,.68)],.007,0x744128)
        ball(d*(.197+j*.043),1.863+.017*(j%2),.977-j*.016,.012,.011,.014,0xa46a48,7)
    curve([(0,1.915,1.011),(d*.062,1.831,1.002),(d*.136,1.851,1.002)],.014,brown)
    M.group='lids'
    curve([(d*.236,2.049,.916),(d*.37,2.155,.923),(d*.508,2.065,.893)],.023,brown)
    M.group='happy'
    ball(d*.51,1.89,.885,.101,.049,.018,0xff9294)
    M.group='book'
    M.box(.293*d,.389,1.008,.6,.445,.044,0x048784,yaw=-d*.23)
    M.box(.293*d,.423,.981,.58,.407,.04,cream,yaw=-d*.23)
    M.box(.293*d,.427,1.046,.259,.051,.025,0xffc359,yaw=-d*.23)
M.group='face'
ball(0,1.925,1.005,.075,.045,.035,brown,16)
ball(0,1.933,1.019,.065,.035,.031,0xe16c64,14)
M.group='yawn'
ball(0,1.766,.976,.084,.092,.039,brown,14)
ball(0,1.724,1,.055,.031,.019,0xff8987,12)
M.group='quill'
tube((.16,.52,1.1),(.55,1.042,1.1),.037,0xe67920)
tube((.1,.44,1.1),(.16,.52,1.1),.003,brown,.036)
ball(.55,1.042,1.1,.039,.05,.041,0xf1989b)
M.save('Orange')
