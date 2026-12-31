#!/usr/bin/env python3
"""PURRITUAL B2 sample-free bowed/flexing/shattering material Foley and softly voiced cat.
Offline authoring; game loads lossless, fixed-size AudioStreamWAV resources.
All source functions authored here, private deterministic random seed per sound. No recordings/music.
Run: python bake_guardian_foley_b2.py STEM_DIR
"""
from pathlib import Path
import numpy as np
from scipy import signal
from scipy.io import wavfile
import sys, hashlib, json
from scipy.interpolate import PchipInterpolator
S=44100
PACK=22050
NAMES=['armor_iron','armor_crystal','armor_briar','armor_blades','armor_moon','kitten_call']
ROLES=['great_one','veiled_oracle','briar_regent','bengal_huntress','lunar_guardian','freed_kitten']
RMS_GOAL=[-23.55,-27.4,-25.3,-24.3,-24.85,-31.85]
MAX_PEAK=[-4.1,-5.9,-4.8,-5.0,-6.1,-23.0]
def tt(d): return np.arange(round(d*S))/S
def bed():return tt(1.34)*0.
def add(a,t,b):
    start=round(t*S); n=min(len(a)-start,len(b))
    if n>0:a[start:start+n]+=b[:n]
def env(t,atk,dec):return np.minimum(t/atk,1.)*np.exp(-t/dec)
def noise(r,n,lo,hi):
    y=signal.sosfilt(signal.butter(2,[lo,hi],fs=S,btype='bandpass',output='sos'),r.standard_normal(n))
    return y/(y.std()+1.e-12)
def puff(r,d,lo,hi,atk=.002,dec=.035,amp=1.):
    t=tt(d);return amp*noise(r,len(t),lo,hi)*env(t,atk,dec)
def shards(r,d,f,life,g,attack=.001,det=.02):
    # Each partial has independent phase, damping and a decaying tension detune.
    t=tt(d);y=t*0
    for fr,dc,ga in zip(f,life,g):
        t1=t+r.uniform(-det,det)*(.019*(1-np.exp(-t/.019)))
        y+=ga*np.sin(2*np.pi*fr*t1+r.uniform(-1.3,1.3))*np.exp(-t/dc)
    return y*(1-np.exp(-t/attack))
def hit(a,r,t,scale,low,mid,high,dec=.035):
    add(a,t,puff(r,.15,low,high,.0007,dec,scale*.33))
    f=np.array([mid,mid*1.59,mid*2.83,mid*5.12]);add(a,t,shards(r,.30,f,[.055,.046,.032,.018],np.array([.53,.39,.24,.21])*scale,.00065,.12))
def flex(r,d,low,high,g=1):
    """Irregular rubbing/contact events, not pitched siren."""
    t=tt(d);s=t*0;n=noise(r,len(t),low,high)
    inst=np.cumsum(r.uniform(.005,.017,int(d/.005)+2));inst=inst[inst<d]
    for tau in inst:add(s,tau,np.exp(-tt(.055)/r.uniform(.005,.012))*r.uniform(.2,1.2))
    shape=np.sin(np.pi*t/d)**.85;return g*shape*(n*(.23+.72*np.minimum(s,2.4)))
def room(a,kitten=False):
    a=signal.sosfilt(signal.butter(2,63 if kitten else 38,fs=S,btype='highpass',output='sos'),a)
    # A short off-axis, increasingly filtered stone enclosure. Wet kitten even quieter.
    for sec,level,fc in [(0.017,.09,3100),(0.039,-.068,2400),(.067,.041,1900),(.111,.025,1350),(.157,-.012,1100)]:
        k=round(sec*S);v=signal.sosfilt(signal.butter(2,fc,fs=S,output='sos'),a[:-k]);a[k:]+=v*level*(.65 if kitten else 1.)
    # Suppress the final tail very gently: the cat has clear audio space.
    t=np.arange(len(a))/S;a*=np.minimum(t/.0015,1.);a*=np.minimum((len(t)-1-np.arange(len(t)))/(.03*S),1)
    return a
def iron():
    r=np.random.default_rng(591);a=bed()
    add(a,.003,flex(r,.104,220,2200,.15))
    # Great One: heavy body of armour bends at .09, then a second piece strikes at .34.
    for at,g in [(0.091,1.),(.339,.70),(.755,.19),(.908,.08)]:
        hit(a,r,at,g*.8,120,105,4700)
        add(a,at,shards(r,.52,[58,87,146,238,467,721,1173,1970],
             [.11,.13,.15,.13,.08,.04,.025,.025],g*np.array([.70,.57,.53,.44,.28,.13,.12,.08]),.003,.11))
        add(a,at+.013,puff(r,.20,85,1100,.005,.054,g*.23))
    # Stones roll/scatter rather than sustained low sine. Small plates catch the rim.
    for at in np.sort(r.uniform(.123,.80,30)):
        g=r.uniform(.03,.13)*np.exp(-1.4*at); hit(a,r,at,g,200,r.uniform(240,600),2400,.013)
    add(a,.37,flex(r,.32,300,1900,.104));return room(a)
def crystal():
    r=np.random.default_rng(2112);a=bed()
    # Oracle: sharp irregular crack in a thick obsidian shell, preceded by crazing.
    add(a,.004,flex(r,.103,1000,4700,.16))
    for t,g in [(.016,.44),(.052,.19),(.166,1.0),(.181,.47),(.294,.28),(.44,.19),(.554,.12)]:
        hit(a,r,t,g,530,718,7300,.020)
        add(a,t,shards(r,.19,[716,1289,2325,3391,5369],[.014,.018,.023,.012,.007],g*np.array([.26,.27,.39,.30,.15]),.0008,.07))
    for t in np.sort(r.uniform(.182,.78,35)):
        g=.15*np.exp(-3.1*(t-.18))*r.uniform(.25,1.15);f=r.uniform(1300,3600)
        add(a,t,puff(r,.026,1170,7700,.0007,.009,g))
        add(a,t,shards(r,.065,[f,f*1.76,f*2.32],[.021,.009,.006],[g,g*.35,g*.16],.0006,.03))
    add(a,.19,puff(r,.40,310,1350,.045,.112,.075));return room(a)
def briar():
    r=np.random.default_rng(923);a=bed()
    # Twisted bark/roots fail slowly under tension. This initial shape is not a periodic ratchet.
    add(a,.006,flex(r,.278,160,1270,.47))
    t=tt(.284);contact=noise(r,len(t),120,770)
    stress=(t/.284)**1.39*np.minimum(t/.034,1.);add(a,.001,contact*stress*(.11+.10*np.sin(2*np.pi*21*t)))
    for at,g in [(.068,.27),(.224,.57),(.28,1.),(.302,.54),(.426,.74),(.49,.29),(.643,.10)]:
        hit(a,r,at,g,150,r.uniform(210,330),4250,.035)
        add(a,at,puff(r,.144,500,3100,.0014,.029,g*.20))
        add(a,at,shards(r,.19,[178,316,594,911],[.033,.036,.022,.010],g*np.array([.57,.32,.16,.11]),.0015,.18))
    add(a,.55,shards(r,.50,[159,357,611,1037],[.085,.087,.043,.027],[.24,.17,.10,.045],.0025,.10))
    for at in r.uniform(.30,.83,19):add(a,at,puff(r,.044,480,2850,.0013,.012,.10*np.exp(-1.9*at)))
    return room(a)
def blades():
    r=np.random.default_rng(718);a=bed()
    # Two distinct left/right breaks, actual offset .33 seconds in the armour animation.
    for i,base in enumerate([0.,.33]):
        gain=1. if i==0 else .83
        t=tt(.129)
        f=noise(r,len(t),900+i*190,5200-i*450)
        # Repeated friction grains have irregular speed/contact, never a repeated waveform.
        teeth=(.03+.7*np.maximum(0,np.sin(2*np.pi*(37*t+(156-i*22)*t*t+r.uniform(-.05,.05)))))
        add(a,base, f*teeth*np.sin(np.pi*t/.129)**.75*.42*gain)
        hit(a,r,base+.052,gain,400-i*90,442-i*74,6200)
        add(a,base+.052,shards(r,.31,np.array([321,771,1365,2170,3277])*(1.-.18*i),[.047,.062,.047,.03,.021],gain*np.array([.32,.52,.32,.20,.11]),.0014,.12))
        add(a,base+.106,flex(r,.135,1200,4500,.105*gain))
        for at in r.uniform(.074,.21,7):add(a,base+at,puff(r,.028,1500,7100,.0008,.009,.11*gain*r.uniform(.28,1.1)))
    add(a,.525,puff(r,.28,290,1150,.008,.072,.15))
    return room(a)
def moon():
    r=np.random.default_rng(487);a=bed()
    # Cold shell exhales then breaks. Tones only resonant inharmonic chips; no melody.
    add(a,.0,puff(r,.185,700,4000,.016,.044,.22))
    hit(a,r,.048,.8,280,360,5400)
    add(a,.040,shards(r,.62,[389,935,1623,2785,4619],[.088,.111,.084,.049,.021],[.42,.35,.23,.17,.08],.002,.03))
    for at,g in [(.054,.46),(.088,.24),(.140,.28),(.234,.13),(.31,.09)]:
        add(a,at,puff(r,.065,1050,7600,.001,.017,g*.38))
        ff=np.array([1138,2271,3763,4991])*r.uniform(.91,1.09)
        add(a,at,shards(r,.23,ff,[.060,.064,.041,.018],g*np.array([.37,.38,.28,.18]),.0012,.04))
    for at in np.sort(r.uniform(.238,.78,28)):
        add(a,at,puff(r,.048,1000,7400,.0015,.013,.081*r.uniform(.3,1.)*np.exp(-2.2*(at-.24))))
    add(a,.08,puff(r,.60,380,1100,.038,.16,.11));return room(a)
def kitten():
    r=np.random.default_rng(191);t=tt(.61);u=t/.61
    # Short nasal /m/ into an open vowel and lip rounding, single naturally descending utterance.
    # Excitation: a slightly asymmetric glottal-flow derivative with nonperiodic jitter and
    # soft aspiration. Vocal frequencies below describe a synthetic tiny animal (no recording).
    x=[0,.05,.11,.21,.33,.44,.59,.78,.9,1]
    f0=PchipInterpolator(x,[510,557,644,755,702,650,575,437,400,372])(u)
    j=signal.sosfilt(signal.butter(2,105,fs=S,output='sos'),r.standard_normal(len(t)));j/=max(j.std(),.01)
    f0+=5.8*j+14*np.sin(2*np.pi*(6.4*t+.13))*np.sin(np.pi*u)**1.7
    phase=np.cumsum(f0)/S;fr=phase%1.
    # pulse phase with smooth open phase + abrupt closure, variable aspiration at closure.
    close=PchipInterpolator([0,.17,.36,.64,1],[.63,.69,.76,.71,.64])(u)
    shut=.105+.014*np.sin(2*np.pi*4.3*t)
    opened=close-shut
    g=np.where(fr<opened,.5-.5*np.cos(np.pi*fr/opened),np.where(fr<close,.5+.5*np.cos(np.pi*(fr-opened)/shut),0.))
    # Use differentiated flow; soft spectral tilt and breath adds texture, avoiding raw buzz.
    source=signal.sosfilt(signal.butter(1,5400,fs=S,output='sos'),np.diff(g,prepend=0.))*6.0
    flutter=signal.sosfilt(signal.butter(2,29,fs=S,output='sos'),r.standard_normal(len(t)));flutter/=max(flutter.std(),.01)
    source*=np.maximum(.6,1+.065*flutter)
    breath=noise(r,len(t),1100,5700)
    source+=breath*(.032+.021*fr+.046*(1.-u)**2)
    mouth=PchipInterpolator([0,.08,.16,.29,.43,.65,.82,1],[.04,.12,.55,.98,.90,.46,.21,.05])(u)
    # Time-varying parallel resonators: broad formant bands rather than fixed harmonic amplitudes.
    f1=490+1050*mouth
    f2=2550+380*mouth-1120*u
    f3=4190-920*u-235*mouth
    def resonator(freq,bw):
        radius=np.exp(-np.pi*bw/S);a1=2*radius*np.cos(2*np.pi*freq/S);a2=radius*radius
        z1=z2=0.;out=np.empty_like(source)
        for k in range(len(t)):
            z=source[k]*(1-radius)-a2*z2+a1[k]*z1
            out[k]=z;z2=z1;z1=z
        return out
    # Nasal onset is softer and rounder; vowel throat and nasal passages briefly crossfade.
    y=(.10+.43*(1-mouth))*resonator(f0*.98,270)+(.56+1.25*mouth)*resonator(f1,465)+(.69+1.3*mouth)*resonator(f2,520)+.26*resonator(f3,670)
    y+=breath*(.016+.038*u**2)
    e=PchipInterpolator([0,.018,.055,.12,.23,.37,.52,.68,.81,.92,.975,1],[0,.012,.17,.54,.91,1,.75,.47,.23,.085,.014,0])(u)
    # Slightly rough initial voice, one call, no second syllable/repeat.
    y*=e
    return room(y,True)
def finalise(x,idx):
    y=signal.resample_poly(x,1,2)
    # Feedback-free soft peak limiting, no clipping. Maintain previous mix level while avoiding
    # excessively sharp transient dominating a quiet moment. Cap remains below B1.
    target=10**(RMS_GOAL[idx]/20);cap=10**(MAX_PEAK[idx]/20)
    lo,hi=0.,max(2.,2*target/(np.sqrt(np.mean(y*y))+1.e-12))
    peak=cap
    for i in range(30):
        k=.5*(lo+hi);v=cap*np.tanh(y*k/cap)
        if np.sqrt(np.mean(v*v))<target:lo=k
        else:hi=k
    y=cap*np.tanh(y*(lo+hi)*.5/cap)
    # Ensure exact final silence and no click after a polyphase resampler.
    y[0]=y[-1]=0.
    z=np.rint(y*32767).astype('<i2')
    if idx==5:
        # Post-limiter DC removal only. Approved B2 cat's asymmetric pulse had
        # +57.46 PCM16 mean (old stock ceiling <50). Remove only a near-constant
        # zero-frequency offset with 12 ms smooth endpoint taper; no retuning,
        # additional filtering, gain or event/time change. Existing silent edges stay.
        t=np.arange(len(z)); edge=round(.012*PACK)
        w=np.sin(.5*np.pi*np.minimum(1.,t/edge))**2
        w*=np.sin(.5*np.pi*np.minimum(1.,(len(z)-1-t)/edge))**2
        dc=z.astype('f8').sum()/w.sum()
        z=np.rint(z.astype('f8')-dc*w).astype('<i2')
        assert abs(z.astype('f8').mean())<1 and z[0]==z[-1]==0
    assert not np.any(abs(z.astype('i4'))>=32767)
    return z
def summary(y):
    f,x=signal.welch(y.astype(float)/32768.,fs=PACK,nperseg=512);p=x.sum()
    db=lambda val:float(20*np.log10(val))
    return dict(duration=len(y)/PACK,peak_dbfs=db(abs(y.astype(float)).max()/32768.),rms_dbfs=db(np.sqrt(np.mean((y.astype(float)/32768.)**2))),centroid_hz=float(np.dot(f,x)/p),energy_below_500=float(100*x[f<=500].sum()/p),energy_above_5000=float(100*x[f>=5000].sum()/p),sha256_pcm=hashlib.sha256(y.tobytes()).hexdigest())
if __name__=='__main__':
    dest=Path(sys.argv[1]);dest.mkdir(exist_ok=True,parents=True);meta={}
    for i,(name,fn) in enumerate(zip(NAMES,[iron,crystal,briar,blades,moon,kitten])):
        wav=finalise(fn(),i);wavfile.write(dest/(name+'.wav'),PACK,wav);meta[name]=summary(wav)
    print(json.dumps(meta,indent=2))
