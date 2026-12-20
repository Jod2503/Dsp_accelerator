"""Reproducible application demo: 31-tap LPF and high-pass and differentiator.
All generated plots/results are from Python only, not ASIC measurements.
"""
from pathlib import Path
from dsp_model import DSP, GENERAL, SYMMETRIC
import math, csv, json
ROOT=Path(__file__).resolve().parents[1]
FS=8000
def lowpass(n=31,fc=800):
    center=(n-1)//2
    h=[]
    for i in range(n):
        k=i-center
        sinc=2*fc/FS if k==0 else math.sin(2*math.pi*fc*k/FS)/(math.pi*k)
        h.append(sinc*(0.54-0.46*math.cos(2*math.pi*i/(n-1))))
    scale=sum(h)
    return [x/scale for x in h]
def q15(v):
    return max(-32768,min(32767,math.floor(v*32768+0.5) if v>=0 else math.ceil(v*32768-0.5)))
def response(h,f):
    return abs(sum(v*complex(math.cos(-2*math.pi*f*k/FS),math.sin(-2*math.pi*f*k/FS)) for k,v in enumerate(h)))
def main():
    lp=lowpass()
    hp=[-x for x in lp]; hp[len(hp)//2]+=1
    channels=[('lowpass',lp,SYMMETRIC),('highpass',hp,SYMMETRIC),('difference',[0.5,-0.5],GENERAL)]
    t=[i/FS for i in range(640)]
    x=[0.30*math.sin(2*math.pi*400*s)+0.30*math.sin(2*math.pi*2200*s) for s in t]
    xi=[q15(v) for v in x]
    data={'sample_index':list(range(len(x))),'input_q15':xi}
    gains={}
    for name,h,mode in channels:
        c=[q15(v) for v in h]
        assert mode!=SYMMETRIC or c==c[::-1]
        model=DSP(); model.configure(len(c),mode,1)
        for k,v in enumerate(c):model.write(k,v)
        y=[model.sample(v)[0] for v in xi]
        data[name+'_q15']=y
        gains[name]={'coefficients_q15':c,'gain_at_400Hz':response([v/32768 for v in c],400),
                     'gain_at_2200Hz':response([v/32768 for v in c],2200)}
    with (ROOT/'results'/'demo_samples.csv').open('w',newline='') as f:
        w=csv.writer(f); w.writerow(data); w.writerows(zip(*data.values()))
    (ROOT/'results'/'demo_coefficients.json').write_text(json.dumps(gains,indent=2)+'\n')
    try:
        import matplotlib
        matplotlib.use('Agg')
        import matplotlib.pyplot as plt
    except ImportError:
        print("CSV/JSON created; install matplotlib for optional plots")
        return
    fig,ax=plt.subplots(2,1,figsize=(10,7),layout='constrained')
    for name,h,_ in channels:
        q=[q15(v)/32768 for v in h]
        fs=range(0,4001,10)
        ax[0].plot(fs,[20*math.log10(max(1e-6,response(q,f))) for f in fs],label=name)
    ax[0].set(xlabel='Frequency (Hz)',ylabel='Magnitude (dB)',title='Quantized filter frequency responses (Python model)',ylim=(-85,10))
    ax[0].legend(); ax[0].grid(alpha=.25)
    k=range(64,144)
    for name in ['input_q15','lowpass_q15','highpass_q15']:
        ax[1].plot([1000*t[i] for i in k],[data[name][i]/32768 for i in k],label=name.replace('_q15',''))
    ax[1].set(xlabel='Time (ms)',ylabel='Normalized amplitude',title='Mixed-tone DSP application demonstration')
    ax[1].legend(); ax[1].grid(alpha=.25)
    fig.savefig(ROOT/'results'/'dsp_demo.png',dpi=160)
if __name__=='__main__': main()
