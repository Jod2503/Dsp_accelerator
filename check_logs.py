"""Validate completed simulation summaries against the gold vector counts."""
from pathlib import Path
import json,re,sys
root=Path(__file__).resolve().parents[1]
data=json.loads((root/'results/model_verification.json').read_text())
kind=sys.argv[1] if len(sys.argv)>1 else 'rtl'
if kind not in ('rtl','gate'): raise SystemExit('usage: check_logs.py [rtl|gate]')
n=0
for arch in ('baseline','optimized'):
    suites={'functional':data['functional'],**data['benchmarks']}
    for suite,expected in suites.items():
        tail='' if suite=='functional' else '_'+suite
        path=root/'results'/f'{kind}_{arch}{tail}.log'
        m=re.search(r'^PASS (.*)$',path.read_text(),re.M)
        assert m, f'No PASS in {path}'
        got={k:int(v) for k,v in re.findall(r'(\w+)=(\d+)',m.group(1))}
        for a,b in [('inputs','inputs'),('outputs','outputs'),('saturated','saturated')]:
            assert got[a]==expected[b],(path,a,got[a],expected[b])
        if suite!='functional':
            # All kept samples have a fixed expected MAC latency.
            expect=16 if arch=='optimized' and 'symmetric' in suite else 32
            assert got['latency_min']==got['latency_max']==expect,(path,got,expect)
        print(f'{path.name}: counts and expected latency checked')
        n+=1
print(f'PASS {n} regression summaries')
