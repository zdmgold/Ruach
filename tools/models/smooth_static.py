"""Loop-subdivides every mesh of a static glb (UV-aware: seams stay closed).
   python3 smooth_static.py in.glb out.glb LEVELS [CREASE_DEG]"""
import json,struct,sys,numpy as np
from collections import defaultdict
src,dst,levels=sys.argv[1],sys.argv[2],int(sys.argv[3]);crease=float(sys.argv[4]) if len(sys.argv)>4 else 0
d=open(src,'rb').read();n=struct.unpack('<I',d[12:16])[0];j=json.loads(d[20:20+n])
off=20+n;bl=struct.unpack('<I',d[off:off+4])[0];B=d[off+8:off+8+bl]
def acc(i):
    a=j['accessors'][i];bv=j['bufferViews'][a['bufferView']]
    ct={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']];nc={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
    s=bv.get('byteOffset',0)+a.get('byteOffset',0);st=bv.get('byteStride')
    if st and st!=nc*np.dtype(ct).itemsize: raise SystemExit('stride')
    return np.frombuffer(B,dtype=ct,count=a['count']*nc,offset=s).reshape(a['count'],nc).copy()
def loop(P,UV,T):
    # welded ids by position
    key={};wid=np.zeros(len(P),int)
    for i,p in enumerate(P): wid[i]=key.setdefault(tuple(np.round(p,5)),len(key))
    WP=np.zeros((len(key),3))
    for i in range(len(P)): WP[wid[i]]=P[i]
    wt=wid[T];edges=defaultdict(list)
    for t in wt:
        for a,b,c in ((t[0],t[1],t[2]),(t[1],t[2],t[0]),(t[2],t[0],t[1])): edges[(min(a,b),max(a,b))].append(c)
    nb=defaultdict(set)
    for a,b in edges: nb[a].add(b);nb[b].add(a)
    fnorm={}
    def fn(t):
        a,b,c=WP[t];x=np.cross(b-a,c-a);return x/(np.linalg.norm(x)+1e-12)
    sharp=set()
    if crease>0:
        facen=defaultdict(list)
        for t in wt:
            for a,b in ((t[0],t[1]),(t[1],t[2]),(t[2],t[0])): facen[(min(a,b),max(a,b))].append(fn(t))
        cs=np.cos(np.radians(crease))
        for e,l in facen.items():
            if len(l)==2 and np.dot(l[0],l[1])<cs: sharp.add(e)
    newW={}
    for v in range(len(WP)):
        ns=list(nb[v]);k=len(ns)
        bd=[u for u in ns if len(edges[(min(u,v),max(u,v))])==1 or (min(u,v),max(u,v)) in sharp]
        if len(bd)==2: pos=.75*WP[v]+.125*(WP[bd[0]]+WP[bd[1]])
        elif len(bd)>2 or k<3: pos=WP[v]
        else:
            beta=3/16 if k==3 else 3/(8*k);pos=(1-k*beta)*WP[v]+beta*sum(WP[u] for u in ns)
        newW[v]=pos
    NP=[newW[wid[i]] for i in range(len(P))];NU=[UV[i] for i in range(len(P))]
    mid={}
    def m(i,k):
        key=(min(i,k),max(i,k))
        if key in mid: return mid[key]
        a,b=wid[i],wid[k];e=(min(a,b),max(a,b));opp=edges[e]
        if len(opp)==2 and e not in sharp: pos=.375*(WP[a]+WP[b])+.125*(WP[opp[0]]+WP[opp[1]])
        else: pos=.5*(WP[a]+WP[b])
        NP.append(pos);NU.append((UV[i]+UV[k])/2);mid[key]=len(NP)-1;return mid[key]
    nt=[]
    for a,b,c in T:
        ab,bc,ca=m(a,b),m(b,c),m(c,a);nt+=[[a,ab,ca],[ab,b,bc],[ca,bc,c],[ab,bc,ca]]
    return np.array(NP),np.array(NU),np.array(nt)
outbuf=bytearray();bvs=[];accs=[]
def add(arr,comp,typ,target):
    while len(outbuf)%4: outbuf.append(0)
    bvs.append({'buffer':0,'byteOffset':len(outbuf),'byteLength':arr.nbytes,'target':target});outbuf.extend(arr.tobytes())
    a={'bufferView':len(bvs)-1,'componentType':comp,'count':len(arr),'type':typ}
    if typ=='VEC3' and comp==5126: a['min']=arr.min(0).tolist();a['max']=arr.max(0).tolist()
    if typ=='SCALAR': a['min']=[int(arr.min())];a['max']=[int(arr.max())]
    accs.append(a);return len(accs)-1
for me in j['meshes']:
    for p in me['primitives']:
        P=acc(p['attributes']['POSITION']).astype(float);UV=acc(p['attributes']['TEXCOORD_0']).astype(float);T=acc(p['indices']).reshape(-1,3).astype(int)
        for _ in range(levels): P,UV,T=loop(P,UV,T)
        N=np.zeros_like(P);f=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]])
        # smooth normals across position-coincident vertices (UV seams)
        key={};wid=np.array([key.setdefault(tuple(np.round(q,5)),len(key)) for q in P])
        WN=np.zeros((len(key),3))
        for k in range(3): np.add.at(WN,wid[T[:,k]],f)
        N=WN[wid];N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-12)
        p['attributes']={'POSITION':add(P.astype('<f4'),5126,'VEC3',34962),'NORMAL':add(N.astype('<f4'),5126,'VEC3',34962),'TEXCOORD_0':add(UV.astype('<f4'),5126,'VEC2',34962)}
        p['indices']=add(T.reshape(-1).astype('<u4'),5125,'SCALAR',34963)
# images
for im in j.get('images',[]):
    bv=j['bufferViews'][im['bufferView']];raw=B[bv.get('byteOffset',0):bv.get('byteOffset',0)+bv['byteLength']]
    while len(outbuf)%4: outbuf.append(0)
    bvs.append({'buffer':0,'byteOffset':len(outbuf),'byteLength':len(raw)});outbuf.extend(raw);im['bufferView']=len(bvs)-1
j['bufferViews']=bvs;j['accessors']=accs
while len(outbuf)%4: outbuf.append(0)
j['buffers']=[{'byteLength':len(outbuf)}]
js=json.dumps(j,separators=(',',':')).encode()
while len(js)%4: js+=b' '
open(dst,'wb').write(struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(outbuf))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(outbuf),0x004E4942)+bytes(outbuf))
print('ok',len(outbuf))
