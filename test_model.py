"""Independent software cross-check over every valid N/mode/D combination."""
import sys, random, json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root/'model'))
from dsp_model import DSP, quantize, GENERAL, SYMMETRIC, BYPASS
rng=random.Random(73013)
def oracle_quantize(acc):
    # Independent divmod implementation of nearest/ties-away.
    q,r=divmod(abs(acc),32768)
    q+=int(r>=16384)
    q=-q if acc<0 else q
    if q>32767: return 32767,1
    if q<-32768: return -32768,1
    return q,0
cases=samples=outputs=0
for mode in (GENERAL,SYMMETRIC,BYPASS):
    for n in range(1,33):
        for d in range(1,17):
            m=DSP()
            for k in range(32):m.write(k,rng.choice([-32768,32767,rng.randrange(-32768,32768)]))
            assert m.configure(n,mode,d)==0
            c=m.coefficients[:n]
            if mode==SYMMETRIC:c=[c[min(i,n-1-i)] for i in range(n)]
            stream=[rng.choice([-32768,32767,0,rng.randrange(-32768,32768)]) for _ in range(49)]
            pad=[0]*(n-1)+stream
            for idx,x in enumerate(stream):
                actual=m.sample(x)
                expected=None
                if idx%d==0:
                    if mode==BYPASS: expected=(x,0,idx)
                    else:
                        a=sum(u*v for u,v in zip(c,reversed(pad[idx:idx+n])))
                        y,sat=oracle_quantize(a)
                        expected=(y,sat,idx)
                    outputs+=1
                assert actual==expected,(mode,n,d,idx,actual,expected)
                samples+=1
            cases+=1
# Independent exhaustive near rounding boundaries and random wide accumulators.
rounds=0
for q in [-1048576,-32769,-32768,-32767,-1,0,1,32766,32767,32768,1048576]:
    for off in [-16385,-16384,-16383,-1,0,1,16383,16384,16385]:
        a=q*32768+off
        assert quantize(a)==oracle_quantize(a)
        rounds+=1
for _ in range(20000):
    a=rng.randint(-(1<<35),1<<35)
    assert quantize(a)==oracle_quantize(a)
    rounds+=1
summary={'valid_configurations':cases,'sample_comparisons':samples,'output_comparisons':outputs,
         'rounding_comparisons':rounds,'status':'PASS (software model only; not RTL)'}
(root/'results'/'software_crosscheck.json').write_text(json.dumps(summary,indent=2)+'\n')
print(json.dumps(summary,indent=2))
