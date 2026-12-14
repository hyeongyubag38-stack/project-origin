"""Ideal issue model: adaptive feedback versus fixed windows."""
import random
from collections import deque, Counter
from hca_scheduler_v051 import shared, pack
from hca_scheduler_v052a import run as fixed_reference

def run(jobs, fixed=None):
    pending=deque(jobs); q=[]; done=set()
    cycle=pairs=checks=latency=maxlat=peak=peakchecks=0
    w=fixed or 4; changes=0; hist=Counter()
    attempts=hits=0; epoch=16; cooldown=0
    while pending or q:
        while pending and pending[0][0]<=cycle:
            q.append(pending.popleft())
        hist[w]+=1
        issued=[]; cc=0
        for _ in range(4):
            if not q: break
            t,x=q.pop(0); j=None
            if q: attempts+=1
            for i,(_,y) in enumerate(q[:w-1]):
                cc+=1
                if shared(x,y,True): j=i; break
            if j is None:
                issued.append((t,x,x[1]*x[2]))
            else:
                u,y=q.pop(j); p,r=pack(x,y)
                issued.extend([(t,x,p),(u,y,r)])
                pairs+=1; hits+=1
        for _ in range(2):
            if q:
                t,x=q.pop(0); issued.append((t,x,x[1]*x[2]))
        for t,x,p in issued:
            assert x[0] not in done and p==x[1]*x[2]
            done.add(x[0]); l=cycle-t+1
            latency+=l; maxlat=max(maxlat,l)
        checks+=cc; peakchecks=max(peakchecks,cc)
        peak=max(peak,len(issued)); cycle+=1
        if fixed is None and cycle%epoch==0:
            old=w
            if len(q)<4: w=4
            elif attempts and hits*100<90*attempts and len(q)>=w:
                w=min(256,w*2); cooldown=2
            elif cooldown: cooldown-=1
            elif attempts and hits*100>=98*attempts:
                w=max(4,w//2)
            changes+=old!=w; attempts=hits=0
    assert len(done)==len(jobs)
    return (cycle,latency/len(jobs),maxlat,pairs,peak,checks,peakchecks),changes,hist

def main():
    for profile in ("random","shared","mixed","sparse","phase","burst"):
        for seed in (42,43,44):
            rng=random.Random(seed); jobs=[]
            for i in range(4096):
                a,b=rng.randint(-128,127),rng.randint(-128,127)
                if profile=="shared" or (profile=="mixed" and i%3) or (profile=="phase" and i//512%2==0):
                    a=i//16%256-128
                    if i%2: a,b=b,a
                arrival=i*2 if profile=="sparse" else (i//256)*100 if profile=="burst" else i//12
                jobs.append((arrival,(i,a,b)))
            for w in (4,32,128,256,None):
                stats,changes,hist=run(jobs,w)
                if w is not None: assert stats==fixed_reference(jobs,w)
                c,l,m,p,k,n,h=stats
                print(f"{profile:7} seed={seed} mode={str(w or 'adaptive'):8} cycles={c:5} avg_latency={l:8.2f} max_latency={m:5} pairs={p:4} peak={k:2} comparisons={n:7} peak_checks={h:4} changes={changes:3} windows={dict(sorted(hist.items()))}")
    print("ADAPTIVE WINDOW 90 configurations / 368640 jobs PASS")
if __name__=="__main__": main()
