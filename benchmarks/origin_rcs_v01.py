import random
from collections import OrderedDict

def run(jobs, depth, indexed):
    q=OrderedDict(); buckets=[OrderedDict() for _ in range(256)]
    pos=cycles=pairs=checks=updates=0; trace=[]
    def remove(i):
        nonlocal updates
        a,b=q.pop(i)
        if indexed:
            for x in {a,b}: del buckets[x][i]; updates+=1
    while pos<len(jobs) or q:
        for _ in range(min(12,depth-len(q),len(jobs)-pos)):
            a,b=jobs[pos];q[pos]=(a,b)
            if indexed:
                for x in {a,b}: buckets[x][pos]=None;updates+=1
            pos+=1
        batch=[]
        for lane in range(6):
            if not q:break
            h=next(iter(q));a,b=q[h];remove(h);batch.append(h)
            if lane<4:
                p=None
                if indexed:
                    candidates=[next(iter(buckets[x])) for x in {a,b} if buckets[x]];checks+=len({a,b})
                    if candidates:p=min(candidates)
                else:
                    for i,(c,d) in q.items():
                        checks+=1
                        if a==c or a==d or b==c or b==d:p=i;break
                if p is not None:remove(p);batch.append(p);pairs+=1
        trace.append(tuple(batch));cycles+=1
    assert sorted(i for batch in trace for i in batch)==list(range(len(jobs)))
    return cycles,pairs,checks,updates,trace

def main():
    for depth in [8,16,32,64,128,256,512]:
        totals=[0]*5
        for profile in ['random','shared','mixed','disjoint']:
            for seed in range(3):
                r=random.Random(seed);jobs=[]
                for i in range(4096):
                    a=r.randrange(256);b=r.randrange(256)
                    if profile=='shared':a=3
                    if profile=='mixed' and i%2==0:a=3
                    if profile=='disjoint':a=i%128;b=a+128
                    jobs.append((a,b))
                x=run(jobs,depth,False);y=run(jobs,depth,True)
                assert x[:2]==y[:2] and x[4]==y[4]
                for j,v in enumerate([x[0],x[1],x[2],y[2],y[3]]):totals[j]+=v
        print(depth,*totals,flush=True)
if __name__=='__main__':main()
