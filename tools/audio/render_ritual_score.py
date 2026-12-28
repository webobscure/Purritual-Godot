#!/usr/bin/env python3
"""PURRITUAL: three original cues, written for the ritual cycle.
No samples, impulse files, instruments, MIDI files, or downloaded music.
Run with python3 (NumPy, SciPy), ffmpeg/libvorbis; optional --masters DIR.
The only randomness is seeded bow grain and a synthetic chamber response.
"""
from pathlib import Path
import argparse, subprocess
import numpy as np
from scipy import signal, fft
from scipy.io import wavfile

SR=32000
T=2*np.pi
ROOT=Path(__file__).resolve().parents[2]
FILES=('threshold','ashen_crown','first_breath')
# pitch in fractional semitones, relative to Eb2. Tuning intentionally breathes.
def hz(steps): return 77.78175 * 2**(steps/12)

def render(cue):
    dur,seed={'threshold':(64,29313),'ashen_crown':(48,61597),'first_breath':(26,80471)}[cue]
    rng=np.random.default_rng(seed)
    n=dur*SR
    bed=np.zeros((n,2))
    t=np.arange(n)/SR
    def pan(p): return np.array([np.cos((p+1)*np.pi/4),np.sin((p+1)*np.pi/4)])
    def put(snd,start,p):
        idx=round(start*SR)%n; m=min(n-idx,len(snd))
        bed[idx:idx+m] += snd[:m,None]*pan(p)
        if m<len(snd): bed[:len(snd)-m] += snd[m:,None]*pan(p)
    def drone(steps,amp,p,cycle,color):
        # Integer cycles and periodic modulation -> true circular PCM, not end fades.
        f=round(hz(steps)*dur)/dur; q=T*t/dur
        ph=T*f*t + .52*np.sin(7*q+.6*cycle)+.18*np.sin(13*q+cycle)
        amp=amp*(.67+.25*np.sin(q*cycle+p)+.08*np.sin(5*q+color))
        partial=np.sin(ph+.16*np.sin(2*ph))
        for j,h in enumerate((2,3,4,5,7,9)):
            partial+=np.sin(h*ph+color+j*.2)*(.61/(h**1.26))*(.62+.38*np.cos(q*(j+1)+color))
        put(amp*partial,0,p)
    def bowl(start,steps,gain,p,fall,wood=False):
        length=min(fall*5.4,11); u=np.arange(round(SR*length))/SR
        f=hz(steps); result=np.zeros_like(u)
        for k,r in enumerate((1,1.493,2.41,3.98,5.17) if wood else (1,1.998,2.682,4.087,5.63)):
            tau=fall/(1+.43*k)
            ph=T*(f*r*u+.03*np.sin(T*(.49+k*.11)*u))
            result += np.sin(ph+.15*k)*np.exp(-u/tau)/(1+k*1.35)
        # contact has a felt collar: no SFX-like click
        env=(1-np.exp(-u/(.014 if wood else .075))) * np.minimum(1,(length-u)/.16)
        put(result*env*gain,start,p)
    def bow(start,length,steps,amp,p,veil=0):
        u=np.arange(round(SR*length))/SR; z=u/length
        f=hz(steps)
        phase=T*(f*u + .061*np.sin(T*u*(.55+.04*veil))+.13*np.sin(T*u/length))
        grain=signal.sosfilt(signal.butter(2,[280,1700],btype='bandpass',fs=SR,output='sos'),rng.normal(size=len(u)))
        tone=np.zeros_like(u)
        for k,w in [(1,.84),(2,.34),(3,.22),(4,.08),(5,.12),(6,.045),(8,.022)]:
            tone+=w*np.sin(k*phase+.3*k+.07*np.sin(k*phase))*(.85+.15*np.cos(T*z+k))
        envelope=np.sin(np.pi*z)**1.85*(.84+.16*np.sin(T*z*2+veil))
        put((tone+.09*grain)*envelope*amp,start,p)
    if cue=='threshold':
        drone(0,.15,-.04,1,1);drone(7.014,.078,.28,2,2);drone(12.032,.035,-.44,3,5)
        for args in [(61,16,15,.20,-.26),(8,13,14,.122,.29),(18,16,7,.16,-.38),(29,17,5.07,.15,.18),(39,13,12,.13,-.25),(48,16,10.05,.17,.25),(56,12,7,.10,.41)]:
            bow(*args)
        for s,pt,a,p in [(4.8,24,.135,.26),(13.1,19,.085,-.30),(23,29,.11,-.16),(26.4,26,.046,.53),(38.6,17,.14,.42),(47.2,22,.083,-.28),(60.7,19,.09,-.37)]:
            bowl(s,pt,a,p,1.8)
        for s in (2.1,19.5,35.8,55.25):bowl(s,0,.105,-.2,1.7,True)
    elif cue=='ashen_crown':
        drone(-5,.14,-.07,1,2);drone(.03,.07,-.32,2,3);drone(6.94,.075,.27,3,1)
        for args in [(45,10,7,.13,.3),(2,9,13,.13,-.38),(9,10,12,.13,.28),(17,11,6.1,.19,-.35),(24.5,10,5.94,.17,.36),(30,12,10,.18,.13),(38,10,7.02,.16,-.34)]:
            bow(*args)
        # Uneven dry hide strokes rather than a pounding action ostinato.
        for i in range(6):
            for j,(d,g) in enumerate(((.70,.22),(2.18,.105),(4.86,.19),(5.64,.075))):
                if (i,j) in ((0,3),(3,1),(4,3)):continue
                bowl(i*8+d+(i%2)*.07,-5+[0,7,0,12][j],g*(.90+.10*np.sin(i)),[-.24,.32,.11,-.18][j],.48,True)
        for s,pt,p in [(3.1,19,.27),(15.3,25.05,-.21),(24.1,18.96,.21),(34.5,24,-.26),(43.3,13,.38)]:
            bowl(s,pt,.14,p,1.4)
    else:
        drone(0,.08,-.09,1,2);drone(7,.05,.22,1,5)
        for args in [(-1,11,12,.17,-.27),(1.6,12,15,.14,.32),(7,12,17,.16,-.23),(11.3,12,19,.16,.29),(14.6,10,12,.13,-.31)]:
            bow(*args)
        for s,pt,a,p in [(.20,12,.17,-.08),(3.1,22,.10,.18),(7.7,24,.16,-.29),(12.8,19,.10,.25),(16.4,26,.092,-.30),(19.3,24,.09,.13)]:bowl(s,pt,a,p,1.8)
    # A circular synthetic stone room; no recorded acoustic impulse.
    for ch in range(2):
        m=round(2.4*SR); u=np.arange(m)/SR
        ir=signal.sosfilt(signal.butter(2,2400,fs=SR,output='sos'),rng.normal(size=m))
        ir *= np.exp(-3.7*u)*(1-np.exp(-8*u))
        ir *= .41/np.sqrt(np.sum(ir**2))
        for sec,g in ((.043,.08),(.127,.12),(.243,.07),(.379,.06)):
            ir[int((sec+.008*ch)*SR)]+=g
        src=bed[:,ch]*.6+bed[:,1-ch]*.4
        wet=fft.irfft(fft.rfft(src)*fft.rfft(ir,n=n),n=n)
        bed[:,ch]+=wet*.63
    if cue=='first_breath':
        bed*=((np.minimum(1,t/.36)**2)*(np.minimum(1,(dur-t)/5.5)**2))[:,None]
    # Baked quiet in-game mix: dialogue-free, retains room for attacks/warnings.
    peak={'threshold':.21,'ashen_crown':.265,'first_breath':.22}[cue]
    bed*=peak/np.max(np.abs(bed))
    return np.int16(np.rint(np.clip(bed,-1,1)*32767))

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--masters',type=Path);parser.add_argument('--output',type=Path,default=ROOT/'assets/audio/score')
    parser.add_argument('--cue',choices=FILES,action='append')
    args=parser.parse_args();args.output.mkdir(parents=True,exist_ok=True)
    if args.masters:args.masters.mkdir(parents=True,exist_ok=True)
    for cue in args.cue or FILES:
        pcm=render(cue)
        if args.masters:wavfile.write(args.masters/(cue+'.wav'),SR,pcm)
        subprocess.run(['ffmpeg','-hide_banner','-loglevel','error','-y','-f','s16le','-ar',str(SR),'-ac','2','-i','pipe:0','-map_metadata','-1','-c:a','libvorbis','-q:a','5','-flags:a','+bitexact','-fflags','+bitexact',str(args.output/(cue+'.ogg'))],input=pcm.astype('<i2').tobytes(),check=True)
if __name__=='__main__':main()
