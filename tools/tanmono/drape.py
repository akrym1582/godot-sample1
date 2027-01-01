"""Offline, quasi-static projective fitting. All solver coordinates in mm."""
import json,sys
from pathlib import Path
import numpy as np
from scipy.sparse import csr_matrix,diags
from scipy.sparse.linalg import splu
from scipy.spatial import cKDTree
def unit(x):
    return x/np.maximum(1e-10,np.linalg.norm(x,axis=-1,keepdims=True))
def length(x):return np.linalg.norm(x,axis=-1)
def axes(J):
    z=unit(J['Head']-J['Spine'])
    y=unit(np.cross(z,J['ArmL']-J['ArmR']))
    return np.stack((unit(np.cross(y,z)),y,z))
def start(c,J,fitted=False):
    T=axes(J); p0=J['Spine']
    def body(x,y,z):return np.array([x,y,z-1205])@T+p0
    bind=np.array(c['bind']);N=max(bind)+1
    tgt=np.zeros((N,3)); w=np.zeros(N); sleeve=np.zeros(N,int)
    def add(k,pos,kappa):
        i=bind[k]
        tgt[i]+=kappa*pos;w[i]+=kappa
    outer={}
    for k,((n,i,j),(u,v)) in enumerate(zip(c['grid'],c['mm'])):
        s=1 if n[-1]=='L' else -1
        if n.startswith(('Migoro','Okumi')):
            a=j*42 if n.startswith('Migoro') else v+168
            if n.startswith('Okumi'):u-=108
            t=abs(a);front=1 if a>=0 else -1
            # Wrap the back and overlapping fronts around an elliptical trunk
            b=np.clip((t-30)/225,0,1)
            high=1467+18*max(0,1-u/125)
            z=high-max(0,t-36)-17*min(t/42,1)
            r=106+max(0,(1200-z)*.22)
            ang=np.clip(u/270*1.57,-1.45,1.57)
            x=u*(1-b)+b*r*np.sin(ang)
            y=(-front*(94 if front>0 else 80)*np.cos(ang*b)*min(1,t/95)**.85)
            if front>0:
                x-=24*b*(1-max(0,u)/270)
                if s>0:y-=11*b*(1-max(0,u)/270)
            if t==0 and u<=60:
                y=53*(1-u/60)
            if a<0 and u==0:y=max(y,51)
            if t<84 and u<100 and a>0:y-=17
            if u==270 and t<=210:
                # follow the arm only where the sleeve is actually attached
                A=J['Arm'+n[-1]]; E=J['Elbow'+n[-1]]
                d=unit(E-A);side=unit(np.cross(T[1],d))*s
                away=-side
                q=A+129*d+away*(56-max(0,t-32))
                q-=front*T[1]*min(51,t*.87)
                mix=(1-t/260)**1.5
                target=mix*q+(1-mix)*body(x*s,y,z)
            else:target=body(x*s,y,z)
            add(k,target,.055 if t>=294 or abs(u)<1 else .013)
        if n.startswith('Sode'):
            t=abs(v-588);a=np.sign(j);f=u/380
            A,E,H=(J[x+n[-1]] for x in ('Arm','Elbow','Hand'))
            d=unit(E-A);e=unit(H-E)
            L=120+u*.94
            axis=d if L<length(E-A) else e
            along=A+L*d if L<length(E-A) else E+(L-length(E-A))*e
            up=unit(np.cross(axis,T[1]))*s
            lateral=unit(np.cross(up,axis))*s
            # A rounded crown over the arm and a hanging lower panel.
            h=max(0,t-72)
            z=-h
            # Fit the crown around the upper-arm envelope without altering
            # the measured pattern, the wrist opening or the pocket depth.
            relief = 9 * np.sin(np.pi * np.clip((L-105)/255, 0., 1.)) if fitted else 0.
            q=along+up*((54-relief)*max(0,1-t/76))
            q+=h*unit([s*.09,0,-1])
            gap=np.interp(t,[0,42,84,210,420,588],[0,43,51,42,26,0])
            if i==8 and t>=210:gap=0
            q-=a*lateral*(gap-relief*max(0., 1.-abs(t-60)/130))
            q+=lateral*(7*np.sin(f*10)*min(1,h/250))
            add(k,q,.034 if t<=84 else (.003 if t<=210 else .00022))
            sleeve[bind[k]]=s
    tgt/=np.maximum(w[:,None],1.e-9)
    neck=c['seams'][-1]['b']
    curve=tgt[bind[neck]]
    for j,P in enumerate(curve):
        sign=1 if j<len(curve)//2 else -1
        v=unit(curve[min(j+1,len(curve)-1)]-curve[max(j-1,0)])
        across=unit(np.cross(v,-T[1]))
        if abs(j-len(curve)//2)<3:across=T[2]
        elif across@T[0]*sign>0:across=-across
        for i in (1,2):
            k=bind[neck[j]+i]
            tgt[k]=P+17*i*across-T[1]*4
            w[k]=.025
    assert w.min()>0
    return tgt,w,sleeve

def operators(c):
    uv=np.array(c['mm']);b=np.array(c['bind']);n=max(b)+1
    edges=[];bend=[];signatures=set()
    def edge(i,j,weight):
        key=tuple(sorted([b[i],b[j]]))
        L=length(uv[i]-uv[j])
        if key in signatures:return
        signatures.add(key);edges.append((b[i],b[j],L,weight,i,j))
    for q in c['faces']:
        for a,d in zip(q,q[1:]+q[:1]):edge(a,d,1.)
        if len(q)==4:
            edge(q[0],q[2],.32);edge(q[1],q[3],.32)
    for i,j,k in c['bends']:
        d,e=length(uv[i]-uv[j]),length(uv[j]-uv[k])
        bend.append((b[i],b[j],b[k],e/(d+e)))
    def mat(ids,values):
        return csr_matrix((np.array(values).ravel(),(np.repeat(np.arange(len(ids)),len(ids[0])),np.array(ids).ravel())),shape=(len(ids),n))
    B=mat([p[:3] for p in bend],[[u,-1,1-u] for *_,u in bend])
    A=mat([p[:2] for p in edges],[[1,-1]]*len(edges))
    return A,B,np.array(edges)

def surface(points,tri):
    tree=cKDTree(points);v=points[tri]
    ns=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])
    norm=np.zeros_like(points)
    for j in range(3):np.add.at(norm,tri[:,j],ns)
    norm=unit(norm)
    def depth(x):
        _,idx=tree.query(x)
        return np.sum((x-points[idx])*norm[idx],axis=1),norm[idx]
    return depth

def solve(c,J,points,tri,fitted=False):
    goal,w,ss=start(c,J,fitted);A,B,e=operators(c)
    D=surface(points,tri);x=goal.copy()
    L=e[:,2,None]
    K=A.T@diags(e[:,3]);H=(K@A+.064*B.T@B)
    gravity=np.zeros_like(x)
    gravity[ss!=0,2]=-.022
    for phase in range(5):
        inertia=[.12,.05,.023,.012,.009][phase]
        M=splu((H+diags(w+inertia)).tocsc())
        for _ in range(55):
            target=unit(A@x)*L
            y=M.solve(K@target+w[:,None]*goal+gravity+inertia*x)
            depth,norm=D(y)
            dx=np.clip(4-depth,0,12)
            y+=norm*dx[:,None]*.88
            x=y
    return x,goal,ss,e
if __name__=='__main__':
    out=Path(sys.argv[1]);c=json.loads((out/'pattern.json').read_text())
    d=np.load(out/'form.npz')
    data={}
    for f in ['1081','1','169','1177']:
        J=dict(zip(d['names'],1000*d['bones'+f]))
        v=d['v'+f]*1000
        x,g,s,e=solve(c,J,v,d['tri'],"--fit-crown" in sys.argv)
        data['fit'+f]=x;data['pre'+f]=g
        data['ss']=s;data['edges']=e
        print(f,len(x),flush=True)
        for tag in [0,1,-1]:
            mask=s[e[:,0].astype(int)]==tag
            a,b=e[mask,:2].astype(int).T
            r=length(x[a]-x[b])/e[mask,2]
            print(tag,np.round(np.percentile(r,[0,5,50,95,100]),3),x[s==tag].min(0).round(),x[s==tag].max(0).round())
    np.savez_compressed(out/('fits-crown.npz' if '--fit-crown' in sys.argv else 'fits.npz'),**data)
