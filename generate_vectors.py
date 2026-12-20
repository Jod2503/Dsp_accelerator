"""Reproducible verification and benchmark vectors (nine decimal ints/line)."""
from pathlib import Path
import sys, random, json
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'model'))
from dsp_model import DSP, quantize, GENERAL, SYMMETRIC, BYPASS
R = random.Random(1302026)

class Vectors:
    def __init__(self):
        self.lines=[]; self.model=DSP()
        self.stats=dict(inputs=0, outputs=0, saturated=0, configs=0,
                        invalid_configs=0, stalls=0, baseline_mac_ops=0, optimized_mac_ops=0)
    def add(self,op,*args):
        values=[op,*args]
        assert len(values)<=9
        self.lines.append(' '.join(map(str,values+[0]*(9-len(values)))))
    def reset(self):
        self.model=DSP(); self.add(0)
    def coeff(self,k,w):
        self.model.write(k,w); self.add(1,k,w)
    def setup(self,n,m,d):
        err=self.model.configure(n,m,d)
        self.stats['configs']+=1; self.stats['invalid_configs']+=err
        self.add(2,n,m,d,err)
    def clear(self):
        self.model.clear(); self.add(3)
    def illegal(self):
        self.add(6)
        self.stats['invalid_configs']+=1
    def sample(self,x,stall=0,interval=0):
        result=self.model.sample(x)
        self.stats['inputs']+=1
        if self.model.mode!=BYPASS:
            self.stats['baseline_mac_ops']+=self.model.taps
            if result is not None:
                self.stats['optimized_mac_ops']+=(self.model.taps+1)//2 if self.model.mode==SYMMETRIC else self.model.taps
        if result is None:
            self.add(4,x,0,0,0,0,0,interval)
        else:
            y,sat,index=result
            self.stats['outputs']+=1; self.stats['saturated']+=sat; self.stats['stalls']+=int(stall>0)
            self.add(4,x,1,y,sat,index,stall,interval)
    def write(self,name):
        (ROOT/'verification'/f'{name}.txt').write_text('\n'.join(self.lines)+'\n')
        return self.stats

def main():
    assert quantize(16384)==(1,0)
    assert quantize(-16384)==(-1,0)
    assert quantize(32768*32768)==(32767,1)
    assert quantize(-32768*32768)==(-32768,0)
    v=Vectors(); v.reset()
    for x in [-32768,-1,0,1,32767]: v.sample(x,stall=3)
    # Invalid config must preserve live mode and history.
    for args in [(0,0,1),(33,0,1),(1,3,1),(1,0,0),(1,0,17)]:
        v.setup(*args); v.sample(1234)
    v.illegal(); v.sample(-1234)
    for c in [16384,-16384,-32768,32767]:
        v.coeff(0,c); v.setup(1,GENERAL,1)
        for x in [-32768,-3,-1,0,1,3,32767]: v.sample(x,stall=R.randrange(4))
    # Exercise all 32 lengths, both FIR modes, all 16 decimation factors,
    # odd/even symmetry, signed extremes, wrap of tap address, stalls.
    for mode in (GENERAL,SYMMETRIC):
        for n in range(1,33):
            for k in range(32): v.coeff(k,R.choice([-32768,32767,0,R.randint(-32768,32767)]))
            d=(n-1)%16+1
            v.setup(n,mode,d)
            for x in [32767]+[0]*(n+1)+[-32768,32767]*n+[R.randint(-32768,32767) for _ in range(52)]:
                v.sample(x,stall=R.randrange(5))
            # Change coefficient without clearing streaming history.
            v.coeff(0,10000); v.sample(-9000)
            v.clear(); v.sample(918,stall=2)
    for sign in [-32768,32767]:
        v.setup(32,SYMMETRIC,1)
        for k in range(16): v.coeff(k,32767)
        for _ in range(40): v.sample(sign)
    for d in range(1,17):
        v.setup(32,BYPASS,d)
        for _ in range(d*2+1): v.sample(R.randint(-32768,32767),stall=2)
    v.reset(); v.sample(-300)
    functional=v.write('functional')
    benchmark={}
    for name,mode,n,d in [('general32',GENERAL,32,1),('symmetric32',SYMMETRIC,32,1),('symmetric32_d4',SYMMETRIC,32,4)]:
        b=Vectors(); b.reset(); b.setup(n,mode,d)
        for k in range(n): b.coeff(k,1024)
        # Warm up history before VCD starts (opcode 5).
        for i in range(64): b.sample(R.randint(-12000,12000),interval=64)
        b.stats={k:0 for k in b.stats}
        b.add(5)
        for i in range(512): b.sample(R.randint(-12000,12000),interval=64)
        benchmark[name]=b.write(name)
    result={'functional':functional,'benchmarks':benchmark,
            'limitations':'Python reference/vector generation only; not RTL simulation, measured power, or timing.'}
    (ROOT/'results'/'model_verification.json').write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(result,indent=2))
if __name__=='__main__': main()
