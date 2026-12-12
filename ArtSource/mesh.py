"""Bake the dioramas into draw batches. Y is up; the viewer starts at +Z."""
from pathlib import Path
from math import *
import struct,json,random
import numpy as np
from PIL import Image
from functools import lru_cache
root=Path(__file__).resolve().parents[1]/'Taoxue/Assets.xcassets'
def catalog(name,kind='dataset'):
    path=root/(name+'.'+kind)
    path.mkdir(exist_ok=True)
    isimage=kind=='imageset'
    entry=dict(idiom='universal',filename=name+('.png' if isimage else '.txm'))
    if isimage:entry['scale']='1x'
    (path/'Contents.json').write_text(json.dumps({'images' if isimage else 'data':[entry],'info':dict(author='xcode',version=1)},indent=2))
    return path/entry['filename']
def tile():
    # Quantised, edge-wrapping noise at three different scales.
    rng=np.random.default_rng(12)
    for name,n in [('Clay',4),('Fleece',1),('Ripple',8),('Brick',2),('Leaves',3)]:
        w=128
        y,x=np.indices((w,w))
        t=np.zeros((w,w))
        for k in [1,2,4,8]:
            a=rng.integers(-1,2,(w//k,w//k))
            t+=a[y//k,x//k]*n
        if name=='Brick':
            t+=rng.integers(-16,13,(16,8))[y//8,((x+8*(y//8%2))%128)//16]
            t[(y%8==0)|((x+8*(y//8%2))%16==0)]=22
            t-=21
        if name=='Leaves':t*=3
        if name=='Ripple':
            t+=12*(np.cos(x*pi/32+np.sin(y*pi/16))+np.sin(y*pi/8))
        a=np.uint8(np.clip(244+t,154,255))
        Image.fromarray(a).convert('RGB').save(catalog(name,'imageset'))
@lru_cache(None)
def rgb(c):
    return tuple((c>>i&255)/255 for i in (16,8,0))
def unit(x):
    return x/np.maximum(1e-9,np.linalg.norm(x,axis=-1,keepdims=True))
def shade(c,v):
    return sum(int(min(255,max(0,k*v*255)))<<i for k,i in zip(rgb(c),(16,8,0)))
class Model:
    def __init__(self):
        self.data={};self.group='world';self.bones=[];self.lamps=[]
    def add(self,p,f,color,mat='Clay',uv=None,n=None,weights=None):
        p=np.array(p,dtype='f');f=np.array(f,dtype='i').reshape((-1,3))
        if n is None:
            a,b,c=p[f[0]]
            n=unit(np.cross(b-a,c-a))
        if uv is None:uv=p[:,[0,1]]*.5+p[:,2:3]*[.41,.1]
        col=rgb(color) if isinstance(color,int) else color
        v=np.ones((len(p),12),dtype='<f4')
        v[:,:3]=p;v[:,3:6]=n;v[:,6:8]=uv;v[:,8:11]=col
        batch=self.data.setdefault((self.group,mat),[0,[],[],[]])
        batch[1].append(v);batch[2].append(f+batch[0]);batch[0]+=len(p)
        if weights:batch[3].append(weights)
    def quad(self,p,c,mat='Clay',uv=None):
        if uv is None:
            u=dist(p[1],p[0])/3.4;v=dist(p[3],p[0])/3.4
            uv=[(0,v),(u,v),(u,0),(0,0)]
        self.add(p,[(0,1,2),(0,2,3)],c,mat,uv)
    def box(self,x,y,z,w,h,d,c,mat='Clay',yaw=0):
        verts=[(x+a*w/2*cos(yaw)+b*d/2*sin(yaw),y+j*h/2,z-a*w/2*sin(yaw)+b*d/2*cos(yaw)) for j in [-1,1] for a,b in [(-1,1),(1,1),(1,-1),(-1,-1)]]
        for face in [(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7),(3,2,1,0)]:
            self.quad([verts[i] for i in face],c,'Clay' if mat=='Brick' and face[0]>=4 else mat)
    def tube(self,a,b,r,c,t=None,n=8,mat='Clay'):
        a=np.array(a);b=np.array(b)
        axis=unit(b-a)
        i=unit(np.cross(axis,[0,1,0] if abs(axis[1])<.95 else [1,0,0]))
        j=np.cross(axis,i)
        u=np.arange(n)*2*pi/n
        rings=i*np.cos(u[:,None])+j*np.sin(u[:,None])
        verts=np.vstack((a+r*rings,b+(r if t is None else t)*rings))
        f=[]
        for k in range(n):
            l=(k+1)%n
            f.extend([(k,l,k+n),(l,l+n,k+n)])
            if 0<k<n-1:f.extend([(0,k+1,k),(n,n+k,n+k+1)])
        self.add(verts,f,c,mat,n=np.vstack((rings,rings)))
    def ball(self,x,y,z,rx,ry,rz,c,n=10,mat='Clay',tilt=0,noise=0):
        q,k=orb(n)
        rot=np.array([[cos(tilt),sin(tilt),0],[-sin(tilt),cos(tilt),0],[0,0,1]])
        rad=np.array([rx,ry,rz])
        p=(q*rad)@rot
        if noise:p*=np.random.uniform(1-noise,1+noise,(len(p),1))
        col=np.array(rgb(c))*(1+q[:,1:2]*noise)
        self.add(p+[x,y,z],k,col,mat,n=unit(q/rad)@rot)
    def save(self,name):
        info=dict(parts=[],bones=self.bones,lamps=self.lamps);buffers=[]
        for (group,mat),(count,v,f,weights) in self.data.items():
            vert=np.concatenate(v);tri=np.concatenate(f).astype('<u4')
            assert np.isfinite(vert).all() and tri.max()<count
            info['parts'].append(dict(name=group,material=mat,vertices=count,indices=tri.size,skin=bool(weights)))
            buffers.extend((vert.tobytes(),tri.tobytes()))
            if weights:
                ids,w=map(np.concatenate,zip(*weights))
                assert len(ids)==count and np.allclose(w.sum(axis=1),1) and ids.max()<len(self.bones)
                buffers.extend((ids.astype('<u2').tobytes(),w.astype('<f4').tobytes()))
        header=json.dumps(info,separators=(',',':')).encode()
        header+=b' '*(-len(header)%4)
        path=catalog(name)
        path.write_bytes(b'TXM1'+struct.pack('<I',len(header))+header+b''.join(buffers))
        print(name,len(info['parts']),'batches',sum(d['indices']//3 for d in info['parts']),'triangles',path.stat().st_size,flush=True)
@lru_cache(None)
def orb(n):
    l=max(4,n//2)
    q=[(0,-1,0)];k=[]
    for j in range(1,l):
        phi=pi*(j/l-.5)
        for a in range(n):
            ang=2*pi*a/n
            q.append((cos(phi)*cos(ang),sin(phi),cos(phi)*sin(ang)))
    q.append((0,1,0));last=len(q)-1
    for i in range(n):
        a=i+1;b=1+(i+1)%n;k.append((0,a,b))
        for j in range(l-2):
            k.extend([(a,a+n,b),(b,a+n,b+n)]);a+=n;b+=n
        k.append((last,b,a))
    return np.array(q),np.array(k)
