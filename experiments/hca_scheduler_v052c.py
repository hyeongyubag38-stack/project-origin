"""Indexed issue model. Dictionary operations are not hardware cycles."""
from collections import OrderedDict, deque
import random
from hca_scheduler_v051 import pack
from hca_scheduler_v052a import run as reference

def run(jobs,window=None):
    pending=deque(jobs); q=OrderedDict()
    buckets=[OrderedDict() for _ in range(256)]
    done=set(); cycle=pairs=latency=maxlat=peak=lookups=updates=peaklook=0
    def remove(i):
        nonlocal updates
        t,x=q.pop(i)
        for a in set(x[1:]):
            del buckets[a+128][i]; updates+=1
        return t,x
    while pending or q:
        while pending and pending[0][0]<=cycle:
            t,x=pending.popleft(); i=x[0]
            assert i not in q and i not in done
            q[i]=(t,x)
            for a in set(x[1:]):
                buckets[a+128][i]=None; updates+=1
        issued=[]; reads=0
        for _ in range(4):
            if not q: break
            t,x=remove(next(iter(q)))
            candidates=[]
            for a in set(x[1:]):
                reads+=1
                j=next(iter(buckets[a+128]),None)
                if j is not None: candidates.append(j)
            j=min(candidates) if candidates else None
            if j is not None and window is not None:
                # Reference-only rank check; not charged as an index lookup.
                from itertools import islice
                if j not in islice(q,window-1): j=None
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
        lookups+=reads; peaklook=max(peaklook,reads)
        peak=max(peak,len(issued)); cycle+=1
    assert len(done)==len(jobs) and not any(buckets)
    return (cycle,latency/len(jobs),maxlat,pairs,peak),lookups,updates,peaklook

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
            ref=reference(jobs,256)
            for w in (32,256,None):
                stats,r,u,h=run(jobs,w)
                if w is not None: assert stats==reference(jobs,w)[:5]
                else: assert stats==reference(jobs,len(jobs)+1)[:5]
                c,l,m,p,k=stats
                print(f"{profile:8} seed={seed} mode={str(w or 'full'):4} cycles={c:5} avg_latency={l:8.2f} max_latency={m:5} pairs={p:4} peak={k:2} lookups={r:5} updates={u:5} peak_lookups={h} ref256_cycles={ref[0]} ref256_checks={ref[5]}")
    print("INDEXED QUEUE 72 configurations / 294912 jobs PASS")
if __name__=="__main__": main()
