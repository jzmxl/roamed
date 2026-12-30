"""Draws the app icon from the app's own map: a gold foil globe, partly scratched away."""
import struct,json,numpy as np,sys
from PIL import Image,ImageDraw,ImageFilter
R='ios/Resources/';b=open(R+'world.bin','rb').read();h=struct.unpack('<10I',b[:40]);nv,ni,lake0=h[1:4];o=40
V=np.frombuffer(b,np.dtype([('x','<i2'),('y','<i2'),('r','<u2')]),nv,o);o+=nv*6;I=np.frombuffer(b,'<u4',ni,o)
W,H=5760,2880;m=Image.new('L',(W,H),0);d=ImageDraw.Draw(m);X=(V['x']/32767+1)*W/2;Y=(1-V['y']/32767)*H/2
for i in range(0,ni,3):
    a,c,e=I[i],I[i+1],I[i+2];d.polygon([(X[a],Y[a]),(X[c],Y[c]),(X[e],Y[e])],fill=0 if i>=lake0 else 255)
land=np.asarray(m)/255.;day=np.asarray(Image.open(R+'day.jpg'))/255.
S=2048;y,x=np.mgrid[0:S,0:S];rad=S*.40;X_=(x-S/2)/rad;Y_=-(y-S/2)/rad;q=X_**2+Y_**2;ins=q<=1;z=np.sqrt(np.clip(1-q,0,1));lo,la=np.radians(14),np.radians(30)
lat=np.arcsin(np.clip(z*np.sin(la)+Y_*np.cos(la),-1,1));lon=lo+np.arctan2(X_,z*np.cos(la)-Y_*np.sin(la));lon=(lon+np.pi)%(2*np.pi)-np.pi
def samp(t):
    hh,ww=t.shape[:2];return t[np.clip(((.5-lat/np.pi)*hh).astype(int),0,hh-1),np.clip(((lon/2/np.pi+.5)*ww).astype(int),0,ww-1)]
L=samp(land)[...,None];D=np.clip(samp(day)**.75*1.35,0,1);n=np.stack([X_,Y_,z],-1);l=np.array([-.45,.55,.75]);l/=np.linalg.norm(l);k=(n@l)[...,None]
gold=np.array([.47,.32,.09])*(1-np.clip(k,0,1))+np.array([.95,.76,.35])*np.clip(k,0,1)+np.clip(k,0,1)**24*.25
sea=np.array([.06,.16,.24])*(1-np.clip(k,0,1))+np.array([.13,.32,.44])*np.clip(k,0,1)
s=Image.new('L',(S,S),0);p=ImageDraw.Draw(s);pts=[(1500,560),(860,800),(1560,860),(840,1130),(1470,1180),(900,1430),(1300,1440)]
p.line([tuple(a) for a in pts],fill=255,width=190,joint='curve')
for a in(pts[0],pts[-1]): p.ellipse([a[0]-95,a[1]-95,a[0]+95,a[1]+95],fill=255)
rs=np.random.RandomState(3);nz=np.asarray(Image.fromarray((rs.rand(S//16,S//16)*255).astype('uint8')).resize((S,S),3))/255.
sc=(np.asarray(s.filter(ImageFilter.GaussianBlur(14)))/255.+(nz-.5)*.5>.5)[...,None]
land_c=np.where(sc,D*(.7+.3*np.clip(k,0,1)),gold);c=sea*(1-L)+land_c*L;bg=np.array([.055,.115,.165])*np.ones((S,S,3));glow=np.exp(-np.clip(np.sqrt(q)-1,0,9)*7)[...,None]*np.array([.12,.17,.19]);c=np.where(ins[...,None],c,bg+glow)
Image.fromarray((np.clip(c,0,1)*255).astype('uint8')).resize((1024,1024),Image.LANCZOS).save('ios/Assets.xcassets/AppIcon.appiconset/icon.png')
