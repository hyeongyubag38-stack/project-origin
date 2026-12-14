"""Ideal issue model, finite queue admission; not RTL timing."""
from collections import OrderedDict, deque
import random
from hca_scheduler_v051 import shared, pack
from hca_scheduler_v052c import run as indexed
from hca_scheduler_v052a import run as deep
from hca_scheduler_v052b import run as adaptive

def run(jobs,cap=None,hybrid=True):
    pending=deque(jobs); q=OrderedDict(); buckets=[OrderedDict() for _ in range(256)]
    done=set(); cycle=pairs=latency=maxlat=peak=reads=updates=fast=bypass=checks=blocked=high=0
    def remove(i):
        nonlocal updates
        t,x=q.pop(i)
        for a in set(x[1:]):
            del buckets[a+128][i]; updates+=1
        return t,x
    while pending or q:
        while pending and pending[0][0]<=cycle and (cap is None or len(q)<cap):
            t,x=pending.popleft(); i=x[0]
            q[i]=(t,x)
            for a in set(x[1:]):
                buckets[a+128][i]=None; updates+=1
        blocked+=bool(pending and pending[0][0]<=cycle)
        high=max(high,len(q)); issued=[]
        for _ in range(4):
            if not q: break
            t,x=remove(next(iter(q))); j=None
            if hybrid and not q: bypass+=1
            else:
                if hybrid:
                    first=next(iter(q)); checks+=1
                    if shared(x,q[first][1],True): j=first; fast+=1
                if j is None:
                    candidates=[]
                    for a in set(x[1:]):
                        reads+=1
                        k=next(iter(buckets[a+128]),None)
                        if k is not None: candidates.append(k)
                    j=min(candidates) if candidates else None
            if j is None: issued.append((t,x,x[1]*x[2]))
            else:
                u,y=remove(j); p,r=pack(x,y)
                issued.extend([(t,x,p),(u,y,r)]); pairs+=1
        for _ in range(2):
            if q:
                t,x=remove(next(iter(q))); issued.append((t,x,x[1]*x[2]))
        for t,x,p in issued:
            assert x[0] not in done and p==x[1]*x[2]
            done.add(x[0]); l=cycle-t+1
            latency+=l; maxlat=max(maxlat,l)
        peak=max(peak,len(issued)); cycle+=1
    assert len(done)==len(jobs) and not any(buckets)
    assert cap is None or high<=cap
    return (cycle,latency/len(jobs),maxlat,pairs,peak), (reads,updates,checks,fast,bypass,blocked,high)

def main():
    for profile in ("random","shared","mixed","sparse","phase","burst","equal","disjoint"):
        for seed in (42,43,44):
            rng=random.Random(seed); jobs=[]
            for i in range(4096):
                a,b=rng.randint(-128,127),rng.randint(-128,127)
                if profile=="shared" or (profile=="mixed" and i%3) or (profile=="phase" and i//512%2==0):
                    a=i//16%256-128
                    if i%2: a,b=b,a
                if profile=="equal": b=a
                if profile=="disjoint": a=b=i%256-128
                arrival=i*2 if profile=="sparse" else (i//256)*100 if profile=="burst" else i//12
                jobs.append((arrival,(i,a,b)))
            ref,refreads,refupdates,_=indexed(jobs)
            d=deep(jobs,256); ad=adaptive(jobs)[0]
            print(f"BASE {profile} seed={seed} deep_cycles={d[0]} deep_checks={d[5]} adaptive_cycles={ad[0]} adaptive_checks={ad[5]} indexed_cycles={ref[0]} indexed_reads={refreads} indexed_updates={refupdates}")
            for cap in (None,64,128,256,512):
                s,m=run(jobs,cap)
                plain,pm=run(jobs,cap,False)
                assert s==plain
                if cap is None: assert s==ref
                c,l,ml,p,k=s; r,u,ch,f,b,bl,h=m
                print(f"HYBRID {profile} seed={seed} cap={cap or 'full'} cycles={c} avg_latency={l:.2f} max_latency={ml} pairs={p} peak={k} reads={r} updates={u} fast_checks={ch} fast_hits={f} bypass={b} blocked_cycles={bl} high_water={h} plain_reads={pm[0]}")
    print("HYBRID 120 configurations / 491520 jobs PASS; matched 120 indexed controls")
if __name__=="__main__": main()
