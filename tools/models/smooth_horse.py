import json,struct,sys,numpy as np
from collections import defaultdict
src,dst,levels=sys.argv[1],sys.argv[2],int(sys.argv[3])
d=open(src,'rb').read()
n=struct.unpack('<I',d[12:16])[0];j=json.loads(d[20:20+n])
off=20+n; bl=struct.unpack('<I',d[off:off+4])[0]; bin_=d[off+8:off+8+bl]
def acc(i):
    a=j['accessors'][i];bv=j['bufferViews'][a['bufferView']]
    ct={5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']]
    nc={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
    s=bv.get('byteOffset',0)+a.get('byteOffset',0)
    return np.frombuffer(bin_,dtype=ct,count=a['count']*nc,offset=s).reshape(a['count'],nc).copy()
prims=j['meshes'][0]['primitives']
P=acc(0);J=acc(2).astype(int);W=acc(3)
tris=[];grp=[]
for k,p in enumerate(prims):
    t=acc(p['indices']).reshape(-1,3);tris.append(t);grp+= [k]*len(t)
T=np.vstack(tris);G=np.array(grp)
# weld
key={};remap=np.zeros(len(P),int);keep=[]
for i,p in enumerate(P):
    k=tuple(np.round(p,4))
    if k not in key: key[k]=len(keep);keep.append(i)
    remap[i]=key[k]
P=P[keep];J=J[keep];W=W[keep];T=remap[T]
print('welded',len(P),len(T))
def skin_mix(ids,ws):
    acc_={}
    for jj,ww in zip(ids,ws):
        for a,b in zip(jj,ww): acc_[a]=acc_.get(a,0)+b
    top=sorted(acc_.items(),key=lambda x:-x[1])[:4]
    top+= [(0,0)]*(4-len(top)); s=sum(b for a,b in top) or 1
    return [a for a,b in top],[b/s for a,b in top]
for _ in range(levels):
    edges=defaultdict(list)
    for fi,t in enumerate(T):
        for a,b,c in ((t[0],t[1],t[2]),(t[1],t[2],t[0]),(t[2],t[0],t[1])):
            edges[(min(a,b),max(a,b))].append(c)
    nb=defaultdict(set)
    for (a,b) in edges: nb[a].add(b);nb[b].add(a)
    newP=[];newJ=[];newW=[]
    for v in range(len(P)):
        ns=list(nb[v]);k=len(ns)
        bd=[u for u in ns if len(edges[(min(u,v),max(u,v))])==1]
        if len(bd)==2: pos=.75*P[v]+.125*(P[bd[0]]+P[bd[1]])
        elif len(bd)>2 or k<3: pos=P[v]
        else:
            beta=3/16 if k==3 else 3/(8*k)
            pos=(1-k*beta)*P[v]+beta*sum(P[u] for u in ns)
        newP.append(pos);newJ.append(J[v]);newW.append(W[v])
    mid={}
    for (a,b),opp in edges.items():
        if len(opp)==2: pos=.375*(P[a]+P[b])+.125*(P[opp[0]]+P[opp[1]])
        else: pos=.5*(P[a]+P[b])
        jj,ww=skin_mix([J[a],J[b]],[W[a],W[b]])
        mid[(a,b)]=len(newP);newP.append(pos);newJ.append(jj);newW.append(ww)
    nt=[];ng=[]
    for t,g in zip(T,G):
        a,b,c=t
        m=lambda x,y:mid[(min(x,y),max(x,y))]
        ab,bc,ca=m(a,b),m(b,c),m(c,a)
        nt+=[[a,ab,ca],[ab,b,bc],[ca,bc,c],[ab,bc,ca]];ng+=[g]*4
    P=np.array(newP);J=np.array(newJ);W=np.array(newW);T=np.array(nt);G=np.array(ng)
    print('level',len(P),len(T))
# smooth normals
N=np.zeros_like(P)
fn=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]])
for k in range(3): np.add.at(N,T[:,k],fn)
N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9)
C=np.ones((len(P),3),'<f4')
newdata={0:P.astype('<f4'),1:C,2:J.astype('<u2'),3:W.astype('<f4'),4:N.astype('<f4')}
for k,p in enumerate(prims):
    newdata[p['indices']]=T[G==k].reshape(-1).astype('<u4')
# rebuild buffer
repl={}
for ai,arr in newdata.items():
    a=j['accessors'][ai];a['count']=len(arr);a.pop('byteOffset',None)
    if ai in(0,1,2,3,4): pass
    else: a['componentType']=5125
    if ai==0: a['min']=P.min(0).tolist();a['max']=P.max(0).tolist()
    if ai==2: a['componentType']=5123
    if ai==3: a['max']=W.max(0).tolist();a['min']=W.min(0).tolist()
    if ai==4: a['max']=N.max(0).tolist();a['min']=N.min(0).tolist()
    if ai in(5,)or ai>=5:
        a['min']=[int(arr.min())];a['max']=[int(arr.max())]
    repl[a['bufferView']]=arr.tobytes()
out=bytearray();
for i,bv in enumerate(j['bufferViews']):
    b=repl.get(i) or bin_[bv.get('byteOffset',0):bv.get('byteOffset',0)+bv['byteLength']]
    while len(out)%4: out+=b'\0'
    bv['byteOffset']=len(out);bv['byteLength']=len(b);out+=b
while len(out)%4: out+=b'\0'
j['buffers'][0]['byteLength']=len(out)
js=json.dumps(j,separators=(',',':')).encode()
while len(js)%4: js+=b' '
glb=struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(out))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(out),0x004E4942)+bytes(out)
open(dst,'wb').write(glb);print(len(glb))
