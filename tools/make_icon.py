"""Redraws the app icon. Needs Pillow."""
from pathlib import Path
from PIL import Image,ImageDraw
ROOT=Path(__file__).resolve().parent.parent
S=1024; im=Image.new('RGBA',(S,S)); g=ImageDraw.Draw(im); g.rounded_rectangle((100,100,924,924),185,fill='#4b2fa0')
P=lambda x,y:(x*3.9+12,y*3.9+12); top,tr,br,bo,bl,tl,c=map(lambda t:P(*t),[(128,60),(188,94),(188,162),(128,196),(68,162),(68,94),(128,128)])
g.polygon([top,tr,c,tl],fill='#d9ccff'); g.polygon([tl,c,bo,bl],fill='#a98df0'); g.polygon([c,tr,br,bo],fill='#8262d6'); im.save(ROOT/'mac/AppIcon.icns')
