"""Cycle-level issue model, not RTL. Independent tagged INT8 products."""
import random
from collections import deque

def shared(x,y,commute):
    a,b=x[1:]; c,d=y[1:]
    return a==c or (commute and (a==d or b==c or b==d))

def pack(x,y):
    for a,b in (x[1:],x[1:][::-1]):
        for c,d in (y[1:],y[1:][::-1]):
            if a==c:
                p=a*(b+(d<<16))
                lo=p&65535
                if lo>=32768: lo-=65536
                return lo,(p-lo)>>16
    raise AssertionError("no common operand")

def run(jobs,policy,window=16):
    pending=deque(jobs)
    q=[]; done={}; lat=[]; cycle=0; pairs=0; peak=0
    while pending or q:
        while pending and pending[0][0]<=cycle:
            q.append(pending.popleft())
        issued=[]
        for _ in range(4):
            if not q: break
            t,x=q.pop(0)
            j=None
            if policy!="fifo":
                j=next((i for i,(_,y) in enumerate(q[:window-1]) if shared(x,y,policy=="commute")),None)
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
            done[x[0]]=p; lat.append(cycle-t+1)
        peak=max(peak,len(issued)); cycle+=1
    assert len(done)==len(jobs)
    return cycle,sum(lat)/len(lat),max(lat),pairs,peak

def main():
    for profile in ("random","shared","mixed","sparse"):
        jobs=[]
        rng=random.Random(42)
        for i in range(4096):
            a,b=rng.randint(-128,127),rng.randint(-128,127)
            if profile=="shared" or (profile=="mixed" and i%3):
                a=i//16%256-128
                if i%2: a,b=b,a
            arrival=i*2 if profile=="sparse" else i//12
            jobs.append((arrival,(i,a,b)))
        for policy in ("fifo","direct","commute"):
            for w in ((1,) if policy=="fifo" else (4,8,16,32)):
                c,l,m,p,k=run(jobs,policy,w)
                print(f"{profile:7} {policy:7} W={w:2} cycles={c:5} avg_latency={l:8.2f} max_latency={m:5} pairs={p:4} peak={k}")
    print("ALL SCHEDULER CHECKS PASS")
if __name__=="__main__": main()
