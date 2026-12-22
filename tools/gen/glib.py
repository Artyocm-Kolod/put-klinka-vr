# Черновик глефы: позы в метрах для роста 1.75, лезвие подбирается по траектории.
import json, math, os
H=1.75; SH=.818*H; ARM=.37*H
def add(a,b): return [a[i]+b[i] for i in range(3)]
def sub(a,b): return [a[i]-b[i] for i in range(3)]
def mul(a,k): return [x*k for x in a]
def dot(a,b): return sum(a[i]*b[i] for i in range(3))
def cross(a,b): return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
def ln(a): return math.sqrt(dot(a,a))
def nrm(a):
    l=ln(a) or 1; return [x/l for x in a]
def direc(az,el):
    a,e=map(math.radians,(az,el)); return [math.cos(e)*math.sin(a),math.sin(e),-math.cos(e)*math.cos(a)]
def frame(d,edge):
    z=mul(nrm(d),-1); e=sub(edge,mul(z,dot(edge,z)))
    if ln(e)<1e-3: e=sub([0,-1,0],mul(z,dot([0,-1,0],z)))
    y=mul(nrm(e),-1); x=nrm(cross(y,z)); y=cross(z,x); return x,y,z   # столбцы
def quat(B):
    x,y,z=B; m=[[x[0],y[0],z[0]],[x[1],y[1],z[1]],[x[2],y[2],z[2]]]; t=m[0][0]+m[1][1]+m[2][2]
    if t>0:
        s=math.sqrt(t+1)*2; return [(m[2][1]-m[1][2])/s,(m[0][2]-m[2][0])/s,(m[1][0]-m[0][1])/s,s/4]
    i=max(range(3),key=lambda k:m[k][k]); j,k=(i+1)%3,(i+2)%3
    s=math.sqrt(1+m[i][i]-m[j][j]-m[k][k])*2; q=[0]*4; q[i]=s/4; q[3]=(m[k][j]-m[j][k])/s; q[j]=(m[j][i]+m[i][j])/s; q[k]=(m[k][i]+m[i][k])/s; return q
def qm(a,b):
    ax,ay,az,aw=a; bx,by,bz,bw=b
    return [aw*bx+ax*bw+ay*bz-az*by,aw*by-ax*bz+ay*bw+az*bx,aw*bz+ax*by-ay*bx+az*bw,aw*bw-ax*bx-ay*by-az*bz]
def qr(q,v): r=qm(qm(q,v+[0]),[-q[0],-q[1],-q[2],q[3]]); return r[:3]
def lg(a,b):
    q=qm([-a[0],-a[1],-a[2],a[3]],b)
    if q[3]<0: q=[-x for x in q]
    l=ln(q[:3]); return [0,0,0] if l<1e-7 else mul(q[:3],2*math.atan2(l,q[3])/l)
def ex(v):
    a=ln(v)
    return [0,0,0,1] if a<1e-7 else mul(v,math.sin(a/2)/a)+[math.cos(a/2)]
def herm(a,b,va,vb,dt,s):
    s2,s3=s*s,s*s*s
    return [a[i]*(2*s3-3*s2+1)+va[i]*dt*(s3-2*s2+s)+b[i]*(3*s2-2*s3)+vb[i]*dt*(s3-s2) for i in range(3)]
STD_FEET={"left":[-.05,-.12,0],"right":[.07,.13,55]}
class Mo:   # та же интерполяция, что в technique.gd
    def __init__(s,ks): s.k=ks; s.build()
    def build(s):
        ks=s.k; n=len(ks)
        for k in ks: k["q"]=quat(frame(k["d"],k["edge"]))
        for i,k in enumerate(ks):
            hp=hn=wp=wn=[0,0,0]; dp=dn=0
            if i: dp=k["t"]-ks[i-1]["t"]; hp=mul(sub(k["P"],ks[i-1]["P"]),1/dp); wp=mul(lg(ks[i-1]["q"],k["q"]),1/dp)
            if i<n-1: dn=ks[i+1]["t"]-k["t"]; hn=mul(sub(ks[i+1]["P"],k["P"]),1/dn); wn=mul(lg(k["q"],ks[i+1]["q"]),1/dn)
            z=[0,0,0]
            if i in(0,n-1) or k["flow"]=="rest": k["T"]=(z,z,z,z)
            elif k["flow"]=="stop": k["T"]=(mul(hp,1.45),z,mul(wp,1.45),z)
            else:
                h=mul(add(mul(hp,dn),mul(hn,dp)),1/(dp+dn)); w=mul(add(mul(wp,dn),mul(wn,dp)),1/(dp+dn)); k["T"]=(h,h,w,w)
    def at(s,t):
        ks=s.k; i=0
        while i<len(ks)-2 and ks[i+1]["t"]<=t+1e-4: i+=1
        a,b=ks[i],ks[i+1]; dt=b["t"]-a["t"]; u=min(max((t-a["t"])/dt,0),1); sm=u*u*(3-2*u)
        P=herm(a["P"],b["P"],a["T"][1],b["T"][0],dt,u)
        q=qm(a["q"],ex(herm([0,0,0],lg(a["q"],b["q"]),a["T"][3],b["T"][2],dt,u)))
        at=a["at"]+(b["at"]-a["at"])*sm; d=qr(q,[0,0,-1]); O=sub(P,mul(d,at))
        bod={x:a["body"][x]+(b["body"][x]-a["body"][x])*sm for x in a["body"]}
        gr={h:(None if a["grip"][h] is None or b["grip"][h] is None else a["grip"][h]+(b["grip"][h]-a["grip"][h])*sm) for h in a["grip"]}
        return O,d,q,bod,gr
    def pt(s,t,u):  # точка оружия в мире (с шагом тела), без поворота корпуса
        O,d,q,b,_=s.at(t); e=qr(q,[0,-1,0]); p=add(O,mul(d,u))
        if u>0: p=add(p,mul(e,.03))
        return [p[0]+b["x"]*H,p[1]-b["drop"]*H,p[2]+b["z"]*H]
warn=[]
def densify(ks,a,b):   # промежуточные кадры внутри удара: лезвие ведётся точнее
    m=Mo(ks); new=[]
    for i,k in enumerate(ks):
        new.append(k)
        if i<len(ks)-1 and k["t"]>=a-1e-3 and ks[i+1]["t"]<=b+1e-3:
            t=round((k["t"]+ks[i+1]["t"])/2,3); O,d,q,bod,gr=m.at(t); n=dict(ks[i+1]); el=math.degrees(math.asin(d[1])); az=math.degrees(math.atan2(d[0],-d[2]))
            n.update(t=t,note="",flow="smooth",d=d,az=round(az,2),el=round(el,2),edge=qr(q,[0,-1,0]),at=k["at"]+(ks[i+1]["at"]-k["at"])*.5,body={x:round(v,3) for x,v in bod.items()},grip=gr,feet=k["feet"],same=False,via=True,stamp=False,q=q,T=None)
            n["P"]=add(O,mul(d,n["at"])); new.append(n)
    return new
def solve(id,ks,strikes):
    m=Mo(ks)
    for _ in range(12):
        for s in strikes:
            if s["kind"]!="cut": continue
            idx=[i for i,k in enumerate(ks) if s["from"]-1e-3<=k["t"]<=s["to"]+1e-3]
            for i in idx:
                t=ks[i]["t"]; w=(s["to"]-s["from"])
                a,b=(t,t+.22*w) if i==idx[0] else ((t-.18*w,t) if i==idx[-1] else (t-.1*w,t+.1*w))
                v=sub(m.pt(b,.325),m.pt(a,.325)); d=nrm(ks[i]["d"]); e=sub(v,mul(d,dot(v,d)))
                if ln(e)>.004:
                    e=nrm(e); ks[i]["edge"]=nrm(add(mul(ks[i]["edge"],.3),mul(e,.7)))
        # после удара лезвие остаётся как в конце удара, если поза та же
        for i in range(1,len(ks)):
            if not ks[i].get("same"): continue
            if any(x["kind"]=="cut" and abs(ks[i]["t"]-x["from"])<2e-3 for x in strikes): ks[i-1]["edge"]=ks[i]["edge"][:]   # стойка перед ударом
            else: ks[i]["edge"]=ks[i-1]["edge"][:]
        m.build()
    check(id,m,strikes); return ks
def segd(a,b,c,d):  # расстояние между отрезками, грубо
    best=9
    for i in range(41):
        p=add(a,mul(sub(b,a),i/40)); ab=sub(d,c); t=min(max(dot(sub(p,c),ab)/max(dot(ab,ab),1e-9),0),1); best=min(best,ln(sub(p,add(c,mul(ab,t)))))
    return best
def check(id,m,strikes):
    T=m.k[-1]["t"]; n=int(T*45); far={}
    seen=set()
    def w(key,msg):
        if key not in seen: seen.add(key); warn.append(f"{id}: {msg}")
    for i in range(n+1):
        t=T*i/n; O,d,q,b,g=m.at(t); a=math.radians(b["twist"]); fl=SH-b["drop"]*H
        for sd,s in(("right",1),("left",-1)):
            if g[sd] is None: continue
            p=add(O,mul(d,g[sd])); sh=[s*.1*H*math.cos(a),0,s*.1*H*math.sin(a)]; r=ln(sub(p,sh))
            if r>ARM+.045: w((sd,round(t*2)),f"t={t:.2f} {sd} далеко {r:.2f}")
            if r<.10: w((sd,"n",round(t*2)),f"t={t:.2f} {sd} близко {r:.2f}")
        tip=add(O,mul(d,.55)); bt=add(O,mul(d,-1.7))
        for nm,p in(("остриё",tip),("пятка",bt)):
            if p[1]+fl<.05: w((nm,round(t*2)),f"t={t:.2f} {nm} у пола {p[1]+fl:.2f}")
        ax=[math.cos(a)*.10,0,math.sin(a)*.10]
        dt=min(segd(bt,tip,add([0,-.1,0],mul(ax,s)),add([0,-.55,0],mul(ax,s))) for s in(1,0,-1))
        if dt<.09: w(("b",round(t*2)),f"t={t:.2f} сквозь корпус {dt:.2f}")
        if segd(bt,tip,[0,.12,-.05],[0,.28,-.05])<.10: w(("h",round(t*2)),f"t={t:.2f} у головы")
    for s in strikes:
        u={"cut":.325,"thrust":.325,"hook":.325,"butt":-1.7,"parry":-.09}[s["kind"]]; pk=0; W=HS=0; e=1e-2; t=s["from"]
        while t<=s["to"]:
            v=mul(sub(m.pt(min(t+e,T),u),m.pt(max(t-e,0),u)),1/(2*e)); sp=ln(v); pk=max(pk,sp); O,d,q,_,_=m.at(t); x=qr(q,[1,0,0])
            if sp>.1: W+=sp; HS+=sp*math.degrees(math.asin(min(1,abs(dot(v,x))/sp)))
            t+=e
        far=f"{s['kind']} пик {pk:.1f} (цель {s['speed']})"
        if s["kind"]=="cut": far+=f" хасудзи {HS/max(W,1e-6):.0f}"
        if pk<s["speed"]*1.05 or HS/max(W,1e-6)>10 and s["kind"]=="cut" or pk>17: warn.append(f"{id}: !! {far}")
