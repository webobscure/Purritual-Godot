#!/usr/bin/env python3
"""Original hand-authored UV pigment for Bengal Huntress, no input images.
U wraps shoulder-to-belly cross section (+right, top, -left, underside).
V runs noseward neck to tailbase. All marks use explicit authored locations;
no external art, no gameplay RNG, no generative model dependency.
"""
from pathlib import Path
import numpy as np
from PIL import Image

W,H=768,512
u,v = np.meshgrid((np.arange(W)+.5)/W,(np.arange(H)+.5)/H)
# Golden short coat with a warm back and pale ventral field. Keep the two
# anatomical gradients broad enough to survive a 20px/metre chase camera.
angle=2*np.pi*u
up=np.sin(angle)
back=np.clip((up-.22)/.78,0,1)[...,None]
belly=np.clip((-up-.20)/.8,0,1)[...,None]
side=np.array([183.,140.,91.])
img=(side*(1-back)+np.array([146.,108.,72.])*back)*(1-belly)+np.array([212.,185.,143.])*belly
# A narrow mottled saddle, not a mane or a separate stripe decal.
saddle=(.22*np.exp(-((u-.25)/.032)**2)*(0.55+.45*np.cos(8*v+1)**2))[...,None]
img=img*(1-saddle)+np.array([104.,78.,55.])*saddle
# Asymmetric broken rosettes; (u,v,uRadius,vRadius,rotation,phase).
# Four exposed longitudinal rows and several smaller shoulder/haunch accents.
MARKS=[
 (.035,.18,.050,.076,-.26,0.1),(.178,.20,.052,.072,.16,2.1),(.326,.15,.046,.071,-.18,4.3),(.466,.21,.052,.071,.32,1.4),
 (.105,.36,.055,.077,.32,4.8),(.246,.39,.057,.078,-.25,1.1),(.385,.33,.051,.081,.23,3.2),(.523,.39,.049,.069,-.36,5.5),
 (.008,.53,.057,.085,-.21,3.2),(.167,.58,.055,.088,.24,5.4),(.319,.54,.054,.084,-.12,.8),(.470,.60,.056,.073,.36,2.7),
 (.083,.76,.048,.077,-.35,1.8),(.234,.76,.055,.077,.24,4.1),(.383,.79,.055,.073,-.33,2.4),(.535,.80,.047,.061,.16,.3),
 (.012,.89,.029,.039,.41,1.2),(.158,.91,.035,.038,-.18,3.5),(.314,.90,.034,.044,.18,2.2),(.446,.92,.037,.036,-.32,5.6),
 (.648,.30,.027,.049,.30,4.2),(.815,.42,.032,.048,-.32,2.7),(.668,.70,.033,.049,-.26,1.6),(.905,.70,.029,.053,.19,4.6)]

def paint(mask, col):
    global img
    a=np.clip(mask,0,1)[...,None]
    img=img*(1-a)+np.array(col)*a

# Hand-directed irregular rosettes in staggered tracks rather than enormous
# graphic circles. Rows gradually diminish to isolated belly/haunch spots.
new_marks=[]
for row in range(8):
    for col in range(7):
        a=row*.126+.056*(col%2)+.012*np.sin(2.6*row+1.5*col)
        w=.019+.011*(.5+.5*np.sin(row*1.71+col*.819))
        if .57<a%1<.91:w*=.62
        ph=(row*3.13+col*1.84)%6.28
        new_marks.append((a%1,.102+col*.124+.020*np.sin(row*2.7+col),w,.029+.020*(.5+.5*np.cos(ph)),.43*np.sin(1.8*row+col),ph))
for uc,vc,rx,ry,rot,ph in new_marks:
    x=((u-uc+.5)%1-.5)/rx; y=(v-vc)/ry
    X=x*np.cos(rot)-y*np.sin(rot);Y=x*np.sin(rot)+y*np.cos(rot)
    t=np.arctan2(Y,X); r=np.hypot(X,Y)
    # Natural-looking irregular boundary, never identical circles.
    w=1+.17*np.sin(3*t+ph)+.092*np.sin(5*t-1.2*ph)+.031*np.sin(9*t+2.3*ph)
    d=r/w
    outer=np.clip((1.04-d)/.077,0,1)
    inner=np.clip((.65-d)/.138,0,1)
    # Warm umber center, then a strong near-black incomplete rim. Two small
    # breaks on varying angles preserve the recognizable Bengal rosette.
    paint(outer,[118,82,52]); paint(inner*.72,[154,116,76])
    gap=np.maximum(np.maximum(0,(np.cos(t-ph)-.72)/.18),np.maximum(0,(np.cos(t-ph-2.55)-.83)/.11))
    rim=outer*(1-inner)*(1-np.clip(gap,0,1))
    paint(rim,[52,37,29])

# Solid tear marks near shoulder and restrained ventral spots, smaller than the
# hallmark rosettes. They are pigments on the actual closed mesh, not floating.
for uc,vc,rx,ry in [(0.01,.066,.025,.042),(.135,.065,.022,.042),(.29,.060,.019,.032),(.42,.071,.023,.046),(.527,.079,.026,.038),(.59,.51,.025,.047),(.76,.58,.020,.034),(.93,.26,.024,.044),(.93,.43,.018,.036),(.57,.89,.015,.037)]:
    x=((u-uc+.5)%1-.5)/rx;y=(v-vc)/ry
    r=np.hypot(x,y)*(1+.12*np.sin(np.arctan2(y,x)*3))
    paint(np.clip((1.0-r)/.14,0,1),[66,48,36])

# Fine, restrained short-hair direction along the anatomical V axis;
# deterministic and periodic around the U seam, no gameplay or external RNG.
grain=.018*np.sin(2*np.pi*(93*u+3.1*np.sin(2*np.pi*7*v)))*np.sin(2*np.pi*13*v)+.012*np.sin(2*np.pi*153*u+1.6*np.cos(2*np.pi*19*v))
img*=1+grain[...,None]
out=Path(__file__).resolve().parents[1]/'assets/models/great_one/bengal/bengal_coat.png'
out.parent.mkdir(parents=True,exist_ok=True)
Image.fromarray(np.uint8(np.clip(img+.5,0,255)),mode='RGB').save(out,optimize=True)
print(out)
