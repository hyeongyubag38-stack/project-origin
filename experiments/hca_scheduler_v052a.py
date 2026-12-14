"""Ideal cycle issue model; comparison counts are algorithmic, not RTL timing."""
import random
from collections import deque
from hca_scheduler_v051 import shared, pack, run as baseline

def run(jobs,w):
    pending=deque(jobs)
    q=[]; done=set(); cycle=0; pairs=0; comparisons=0
    peak_checks=0; latency=0; max_latency=0; peak=0
    while pending or q:
        while pending and pending[0][0]<=cycle:
            q.append(pending.popleft())
        issued=[]; checks=0
        for _ in range(4):
            if not q: break
            t,x=q.pop(0)
            j=None
            for i,(_,y) in enumerate(q[:w-1]):
                checks+=1
                if shared(x,y,True):
                    j=i; break
            if j is None:
                issued.append((t,x,x[1]*x[2]))
            else:
                u,y=q.pop(j)
                p,r=pack(x,y)
                issued.extend([(t,x,p),(u,y,r)])
                pairs+=1
        for _ in range(2):
            if q:
                t,x=q.pop(0); issued.append((t,x,x[1]*x[2]))
        for t,x,p in issued:
            assert x[0] not in done and p==x[1]*x[2]
            done.add(x[0])
            l=cycle-t+1; latency+=l; max_latency=max(max_latency,l)
        comparisons+=checks; peak_checks=max(peak_checks,checks)
        peak=max(peak,len(issued)); cycle+=1
    assert len(done)==len(jobs)
    return cycle,latency/len(jobs),max_latency,pairs,peak,comparisons,peak_checks

def main():
    for profile in ("random","shared","mixed","sparse"):
        for seed in (42,43,44):
            rng=random.Random(seed); jobs=[]
            for i in range(4096):
                a,b=rng.randint(-128,127),rng.randint(-128,127)
                if profile=="shared" or (profile=="mixed" and i%3):
                    a=i//16%256-128
                    if i%2: a,b=b,a
                jobs.append((i*2 if profile=="sparse" else i//12,(i,a,b)))
            for w in (4,8,16,32,64,128,256):
                c,l,m,p,k,n,h=run(jobs,w)
                if w<=32:
                    assert (c,l,m,p,k)==baseline(jobs,"commute",w)
                print(f"{profile:7} seed={seed} W={w:3} cycles={c:5} avg_latency={l:8.2f} max_latency={m:5} pairs={p:4} peak={k:2} comparisons={n:7} checks_per_cycle={n/c:7.2f} peak_checks={h:4}")
    print("DEEP MATCHING 84 configurations / 344064 jobs PASS")
if __name__=="__main__": main()
